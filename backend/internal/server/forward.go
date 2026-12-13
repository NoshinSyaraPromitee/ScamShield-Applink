package server

import (
	"context"
	"strings"
	"sync"
	"time"

	"github.com/scamshield/backend/internal/detect"
)

// Sender sends an SMS. Satisfied by *applink.Client; faked in tests.
type Sender interface {
	SendSMS(ctx context.Context, to, text string) error
}

const (
	partWindow = 3 * time.Second // wait for more parts of a long message
	pendingTTL = 5 * time.Minute
	askSender  = "Who sent it? Reply with the number (e.g. 017XXXXXXXX)."
)

type buffer struct {
	parts []string
	timer *time.Timer
}

type pendingMsg struct {
	text string
	at   time.Time
}

// Forwarder implements: receive forwarded SMS -> join parts -> find sender ->
// analyse -> reply.
type Forwarder struct {
	send    Sender
	fb      detect.Fallback
	window  time.Duration
	mu      sync.Mutex
	buffers map[string]*buffer
	pending map[string]pendingMsg // waiting for the "who sent it" answer

	// OnHighRisk, if set, runs after a HIGH-risk verdict is sent to user
	// (Family Guard uses it to alert guardians). Never gets the message text.
	OnHighRisk func(ctx context.Context, user string)
}

func NewForwarder(s Sender, fb detect.Fallback) *Forwarder {
	return &Forwarder{send: s, fb: fb, window: partWindow,
		buffers: map[string]*buffer{}, pending: map[string]pendingMsg{}}
}

// Receive handles one inbound SMS part from user `from` (local number).
// Multi-part messages are joined: processing starts after `window` of quiet.
func (f *Forwarder) Receive(from, text string) {
	f.mu.Lock()
	defer f.mu.Unlock()
	b := f.buffers[from]
	if b == nil {
		b = &buffer{}
		f.buffers[from] = b
	}
	b.parts = append(b.parts, text)
	if b.timer != nil {
		b.timer.Stop()
	}
	b.timer = time.AfterFunc(f.window, func() { f.flush(from) })
}

func (f *Forwarder) flush(from string) {
	f.mu.Lock()
	b := f.buffers[from]
	delete(f.buffers, from)
	f.mu.Unlock()
	if b == nil {
		return
	}
	f.process(context.Background(), from, strings.Join(b.parts, ""))
}

func (f *Forwarder) process(ctx context.Context, from, text string) {
	text = strings.TrimSpace(text)

	// Answer to "Ke pathiyeche?": a bare phone number with a pending message.
	f.mu.Lock()
	p, ok := f.pending[from]
	delete(f.pending, from)
	f.mu.Unlock()
	if ok && time.Since(p.at) < pendingTTL {
		if n := detect.NormalizeNumber(text); n != "" {
			f.reply(ctx, from, p.text, n)
			return
		}
		// Not a number: check the earlier message with unknown sender,
		// then handle this new message below.
		f.reply(ctx, from, p.text, "")
	}

	// "01XXXXXXXXX <message>" form.
	if fields := strings.Fields(text); len(fields) > 1 {
		if n := detect.NormalizeNumber(fields[0]); n != "" {
			f.reply(ctx, from, strings.TrimSpace(strings.TrimPrefix(text, fields[0])), n)
			return
		}
	}

	f.mu.Lock()
	f.pending[from] = pendingMsg{text: text, at: time.Now()}
	f.mu.Unlock()
	_ = f.send.SendSMS(ctx, from, askSender)
}

func (f *Forwarder) reply(ctx context.Context, to, msg, sender string) {
	res := detect.AnalyzeWithFallback(ctx, f.fb, msg, sender)
	_ = f.send.SendSMS(ctx, to, Verdict(res))
	if res.Risk == detect.RiskHigh && f.OnHighRisk != nil {
		f.OnHighRisk(ctx, to)
	}
}

// Verdict is the user-facing English reply (ASCII: 160 characters per SMS). Never claims "100% safe", and
// for suspicious messages it says WHY (up to two reasons), so the user can
// judge for themselves. Help points to "scam help" and official channels,
// not 999 (that line is for real emergencies). Each reply fits one SMS.
func Verdict(r detect.Result) string {
	switch r.Risk {
	case detect.RiskHigh:
		return "WARNING! This may be a scam." + karon(r.Reasons) +
			" Don't click links or share PIN/OTP. Report: BTRC 100. Help: scam help"
	case detect.RiskMedium:
		return "Looks suspicious." + karon(r.Reasons) +
			" Don't share PIN/OTP; check with the official app/helpline. - ScamShield"
	case detect.RiskLow:
		return "From a known official sender, but never share your PIN/OTP. - ScamShield"
	default:
		return "No scam signs found, but we can't be 100% sure. Never share your PIN/OTP. - ScamShield"
	}
}

// reasonText turns rule codes into short English reasons for the SMS.
var reasonText = map[string]string{
	"asks_secret":        "asks for PIN/OTP/code",
	"unofficial_link":    "unofficial link",
	"lookalike_domain":   "fake website",
	"apk_download":       "asks to install an app",
	"shortened_link":     "short link",
	"ip_link":            "strange link",
	"punycode_link":      "fake link",
	"urgency":            "rushing or threatening",
	"too_good":           "prize/bonus bait",
	"pay_fast":           "asks for money/fee first",
	"wrong_transfer":     "'sent by mistake' story",
	"personal_number":    "brand name, personal number",
	"llm_second_opinion": "AI also suspects it",
}

// reasonOrder puts the reasons that matter most to a victim first.
var reasonOrder = []string{"asks_secret", "lookalike_domain", "apk_download", "unofficial_link",
	"pay_fast", "wrong_transfer", "personal_number", "urgency", "too_good",
	"shortened_link", "ip_link", "punycode_link", "llm_second_opinion"}

// karon returns " Why: a, b." for the top two known reasons, or "".
func karon(reasons []string) string {
	have := map[string]bool{}
	for _, r := range reasons {
		have[r] = true
	}
	var parts []string
	for _, r := range reasonOrder {
		if have[r] && len(parts) < 2 {
			parts = append(parts, reasonText[r])
		}
	}
	if len(parts) == 0 {
		return ""
	}
	return " Why: " + strings.Join(parts, ", ") + "."
}