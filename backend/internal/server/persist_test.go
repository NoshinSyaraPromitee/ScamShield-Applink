package server

import (
	"context"
	"sync"
	"testing"
	"time"
)

// memPersist is a fake database used to simulate a restart.
type memPersist struct {
	mu    sync.Mutex
	subs  map[string]bool
	pairs map[string][]string
	codes map[string]CodeRecord
}

func newMemPersist() *memPersist {
	return &memPersist{subs: map[string]bool{}, pairs: map[string][]string{}, codes: map[string]CodeRecord{}}
}

func (m *memPersist) LoadSubscribers(context.Context) ([]string, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	var out []string
	for u, on := range m.subs {
		if on {
			out = append(out, u)
		}
	}
	return out, nil
}
func (m *memPersist) SetSubscriber(_ context.Context, u string, on bool) error {
	m.mu.Lock()
	m.subs[u] = on
	m.mu.Unlock()
	return nil
}
func (m *memPersist) LoadPairs(context.Context) (map[string][]string, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	out := map[string][]string{}
	for p, c := range m.pairs {
		out[p] = append([]string(nil), c...)
	}
	return out, nil
}
func (m *memPersist) AddPair(_ context.Context, p, c string) error {
	m.mu.Lock()
	if !contains(m.pairs[p], c) {
		m.pairs[p] = append(m.pairs[p], c)
	}
	m.mu.Unlock()
	return nil
}
func (m *memPersist) RemoveUser(_ context.Context, u string) error {
	m.mu.Lock()
	delete(m.pairs, u)
	for p, list := range m.pairs {
		if i := indexOf(list, u); i >= 0 {
			m.pairs[p] = append(list[:i], list[i+1:]...)
		}
	}
	m.mu.Unlock()
	return nil
}
func (m *memPersist) LoadCodes(context.Context) (map[string]CodeRecord, error) {
	m.mu.Lock()
	defer m.mu.Unlock()
	out := map[string]CodeRecord{}
	for k, v := range m.codes {
		out[k] = v
	}
	return out, nil
}
func (m *memPersist) SaveCode(_ context.Context, code, parent string, at time.Time) error {
	m.mu.Lock()
	m.codes[code] = CodeRecord{Parent: parent, At: at}
	m.mu.Unlock()
	return nil
}
func (m *memPersist) DeleteCode(_ context.Context, code string) error {
	m.mu.Lock()
	delete(m.codes, code)
	m.mu.Unlock()
	return nil
}

func TestPairingSurvivesRestart(t *testing.T) {
	db := newMemPersist()
	ctx := context.Background()

	r, s, _ := newRouter(t)
	g := NewGuard(s, nil)
	g.newCode = func() string { return "4821" }
	if err := g.Restore(ctx, db); err != nil {
		t.Fatal(err)
	}
	r.WithGuard(g)
	r.Route(parentAddr, "scam guard")
	r.Route(childAddr, "scam guard 4821")
	if len(db.codes) != 0 || len(db.pairs[parentAddr]) != 1 {
		t.Fatalf("db should hold the pair and no code: pairs=%v codes=%v", db.pairs, db.codes)
	}

	r2, s2, _ := newRouter(t)
	g2 := NewGuard(s2, nil)
	if err := g2.Restore(ctx, db); err != nil {
		t.Fatal(err)
	}
	r2.fwd.OnHighRisk = g2.Alert
	r2.WithGuard(g2)
	if g2.Guardians(parentAddr) != 1 {
		t.Fatal("pairing must survive a restart")
	}

	r2.Route(childAddr, "scam guard stop")
	if len(db.pairs[parentAddr]) != 0 {
		t.Fatalf("stop must remove the pair in the db: %v", db.pairs)
	}
}

func TestPendingCodeSurvivesRestart(t *testing.T) {
	db := newMemPersist()
	ctx := context.Background()
	r, s, _ := newRouter(t)
	g := NewGuard(s, nil)
	g.newCode = func() string { return "5555" }
	g.Restore(ctx, db)
	r.WithGuard(g)
	r.Route(parentAddr, "scam guard")

	r2, s2, _ := newRouter(t)
	g2 := NewGuard(s2, nil)
	g2.Restore(ctx, db)
	r2.WithGuard(g2)
	r2.Route(childAddr, "scam guard 5555")
	if g2.Guardians(parentAddr) != 1 {
		t.Fatal("a code sent before the restart must still pair after it")
	}
}

func TestSubscribersSurviveRestart(t *testing.T) {
	db := newMemPersist()
	ctx := context.Background()
	s1 := NewSubscribers()
	s1.Restore(ctx, db)
	s1.Add(childAddr)
	s1.Add("tel:other")
	s1.Remove("tel:other")

	s2 := NewSubscribers()
	if err := s2.Restore(ctx, db); err != nil {
		t.Fatal(err)
	}
	if !s2.Has(childAddr) || s2.Has("tel:other") {
		t.Fatal("subscribers must survive a restart, removals too")
	}
}

func TestAppPairingIsSaved(t *testing.T) {
	db := newMemPersist()
	ctx := context.Background()
	_, s, _ := newRouter(t)
	g := NewGuard(s, nil)
	g.DemoCode = "0000"
	g.Restore(ctx, db)
	if errKey := g.PairApp(ctx, "app:dev1", "0000"); errKey != "" {
		t.Fatal(errKey)
	}
	if !contains(db.pairs["demo:parent"], "app:dev1") {
		t.Fatalf("app pairing must be saved: %v", db.pairs)
	}
}
