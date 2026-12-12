package server

import (
	"context"
	"crypto/rand"
	"fmt"
	"log"
	"math/big"
	"strings"
	"sync"
	"time"
)

// Guard runs Family Guard over SMS.
//
// parent: scam guard          -> gets a 4-digit code (parent opts in = consent)
// child:  scam guard 4821     -> paired (child must have the paid plan)
// either: scam guard stop     -> unpaired
//
// When a parent's forwarded message is HIGH risk, every paired child gets a
// short alert. The alert never contains the message text or any number.
// Users are keyed by the raw sourceAddress (number masking is ON).
// State lives in memory; with Restore(..., Persist) it is also saved to the
// database, so pairings survive a restart.
type Guard struct {
	send         Sender
	isSubscribed func(user string) bool // nil = no plan check (demo mode)

	mu        sync.Mutex
	codes     map[string]guardCode // code -> parent
	guardians map[string][]string  // parent -> children
	persist   Persist              // nil = memory only
	// DemoCode, if set (env GUARD_DEMO_CODE), always pairs the app so a demo
	// works without a real parent phone. Leave empty in production.
	DemoCode string

	now     func() time.Time
	newCode func() string
}

type guardCode struct {
	parent string
	at     time.Time
}

const (
	guardCodeTTL = 15 * time.Minute
	maxGuardians = 3

	msgGuardCode    = "Your Family Guard code: %s. Ask your child to send to 21213: scam guard %s (15 min). - ScamShield"
	msgGuardPaired  = "Family Guard is on. - ScamShield"
	msgGuardNeedSub = "For Family Guard, first send: scam join (Tk 30/month). Then again: scam guard <code>"
	msgGuardBadCode = "Wrong or expired code. Ask your parent to send again: scam guard"
	msgGuardFull    = "This member already has 3 guardians. - ScamShield"
	msgGuardSelf    = "You can't use your own code. Give the code to your child."
	msgGuardStopped = "Family Guard is off. - ScamShield"
	msgGuardNone    = "No Family Guard is on. - ScamShield"
	msgGuardAlert   = "ScamShield: your Family Guard member just checked a high-risk message. Call them now."
)

func NewGuard(send Sender, isSubscribed func(user string) bool) *Guard {
	return &Guard{
		send: send, isSubscribed: isSubscribed,
		codes: map[string]guardCode{}, guardians: map[string][]string{},
		now: time.Now, newCode: randomCode,
	}
}

// Handle runs "scam guard <arg>"; arg is "" , "stop" or a code.
func (g *Guard) Handle(ctx context.Context, user, arg string) {
	switch arg = strings.TrimSpace(arg); {
	case arg == "":
		g.begin(ctx, user)
	case arg == "stop":
		g.stop(ctx, user)
	default:
		g.pair(ctx, user, arg)
	}
}

func (g *Guard) begin(ctx context.Context, parent string) {
	g.mu.Lock()
	var old []string
	for c, v := range g.codes { // one live code per parent
		if v.parent == parent {
			delete(g.codes, c)
			old = append(old, c)
		}
	}
	code := g.newCode()
	for _, taken := g.codes[code]; taken; _, taken = g.codes[code] {
		code = g.newCode()
	}
	at := g.now()
	g.codes[code] = guardCode{parent: parent, at: at}
	p := g.persist
	g.mu.Unlock()
	for _, c := range old {
		write("delete code", p, func(ctx context.Context, p Persist) error { return p.DeleteCode(ctx, c) })
	}
	write("save code", p, func(ctx context.Context, p Persist) error { return p.SaveCode(ctx, code, parent, at) })
	g.reply(ctx, parent, fmt.Sprintf(msgGuardCode, code, code))
}

func (g *Guard) pair(ctx context.Context, child, code string) {
	g.mu.Lock()
	c, ok := g.codes[code]
	expired := ok && g.now().Sub(c.at) > guardCodeTTL
	if expired {
		delete(g.codes, code)
		ok = false
	}
	p := g.persist
	g.mu.Unlock()
	if expired {
		write("delete code", p, func(ctx context.Context, p Persist) error { return p.DeleteCode(ctx, code) })
	}

	switch {
	case !ok:
		g.reply(ctx, child, msgGuardBadCode)
		return
	case c.parent == child:
		g.reply(ctx, child, msgGuardSelf)
		return
	case g.isSubscribed != nil && !g.isSubscribed(child):
		g.reply(ctx, child, msgGuardNeedSub) // code stays valid until it expires
		return
	}

	g.mu.Lock()
	list := g.guardians[c.parent]
	already := contains(list, child)
	full := !already && len(list) >= maxGuardians
	if !already && !full {
		g.guardians[c.parent] = append(list, child)
	}
	if !full {
		delete(g.codes, code)
	}
	g.mu.Unlock()

	if full {
		g.reply(ctx, child, msgGuardFull)
		return
	}
	if !already {
		write("save pair", p, func(ctx context.Context, p Persist) error { return p.AddPair(ctx, c.parent, child) })
	}
	write("delete code", p, func(ctx context.Context, p Persist) error { return p.DeleteCode(ctx, code) })
	g.reply(ctx, child, msgGuardPaired)
	g.reply(ctx, c.parent, msgGuardPaired)
}

func (g *Guard) stop(ctx context.Context, user string) {
	g.mu.Lock()
	_, wasParent := g.guardians[user]
	delete(g.guardians, user)
	wasChild := false
	for p, list := range g.guardians {
		if i := indexOf(list, user); i >= 0 {
			wasChild = true
			list = append(list[:i], list[i+1:]...)
			if len(list) == 0 {
				delete(g.guardians, p)
			} else {
				g.guardians[p] = list
			}
		}
	}
	p := g.persist
	g.mu.Unlock()
	if wasParent || wasChild {
		write("remove pairs", p, func(ctx context.Context, p Persist) error { return p.RemoveUser(ctx, user) })
		g.reply(ctx, user, msgGuardStopped)
	} else {
		g.reply(ctx, user, msgGuardNone)
	}
}

// Alert tells every guardian of parent that a high-risk message was checked.
func (g *Guard) Alert(ctx context.Context, parent string) {
	g.mu.Lock()
	children := append([]string(nil), g.guardians[parent]...)
	g.mu.Unlock()
	for _, c := range children {
		// App guardians ("app:<device>") have no phone number: an SMS to them
		// only fails and is retried. In-app alerts are on the roadmap.
		if strings.HasPrefix(c, "app:") {
			continue
		}
		g.reply(ctx, c, msgGuardAlert)
	}
}

// Guardians returns how many guardians parent has (for tests and logs).
func (g *Guard) Guardians(parent string) int {
	g.mu.Lock()
	defer g.mu.Unlock()
	return len(g.guardians[parent])
}

func (g *Guard) reply(ctx context.Context, to, text string) {
	if err := g.send.SendSMS(ctx, to, text); err != nil {
		log.Printf("guard: send failed: %v", err)
	}
}

func randomCode() string {
	n, err := rand.Int(rand.Reader, big.NewInt(9000))
	if err != nil {
		return fmt.Sprintf("%04d", time.Now().UnixNano()%9000+1000)
	}
	return fmt.Sprintf("%04d", n.Int64()+1000)
}

func contains(list []string, s string) bool { return indexOf(list, s) >= 0 }

func indexOf(list []string, s string) int {
	for i, v := range list {
		if v == s {
			return i
		}
	}
	return -1
}

// Subscribers remembers who has the paid plan (memory, plus the database
// when Restore was called).
// Filled when OTP sign-up succeeds; /subscription/notify should update it later.
type Subscribers struct {
	mu      sync.Mutex
	m       map[string]bool
	persist Persist // nil = memory only
}

func NewSubscribers() *Subscribers { return &Subscribers{m: map[string]bool{}} }

func (s *Subscribers) Add(user string) {
	s.mu.Lock()
	s.m[user] = true
	p := s.persist
	s.mu.Unlock()
	write("save subscriber", p, func(ctx context.Context, p Persist) error { return p.SetSubscriber(ctx, user, true) })
}

func (s *Subscribers) Remove(user string) {
	s.mu.Lock()
	delete(s.m, user)
	p := s.persist
	s.mu.Unlock()
	write("save subscriber", p, func(ctx context.Context, p Persist) error { return p.SetSubscriber(ctx, user, false) })
}

func (s *Subscribers) Has(user string) bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.m[user]
}