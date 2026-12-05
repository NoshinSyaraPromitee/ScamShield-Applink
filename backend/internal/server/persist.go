package server

import (
	"context"
	"log"
	"time"
)

// Persist saves subscription and Family Guard state (e.g. in Supabase/Postgres)
// so a restart loses nothing. It never receives message text.
// Memory stays the source of truth while running; Persist is written through
// after every change and read back once at start-up.
type Persist interface {
	LoadSubscribers(ctx context.Context) ([]string, error)
	SetSubscriber(ctx context.Context, user string, active bool) error

	LoadPairs(ctx context.Context) (map[string][]string, error) // parent -> children
	AddPair(ctx context.Context, parent, child string) error
	RemoveUser(ctx context.Context, user string) error // every pair where user is parent or child

	LoadCodes(ctx context.Context) (map[string]CodeRecord, error) // unexpired codes only
	SaveCode(ctx context.Context, code, parent string, at time.Time) error
	DeleteCode(ctx context.Context, code string) error
}

// CodeRecord is a pending Family Guard pairing code.
type CodeRecord struct {
	Parent string
	At     time.Time
}

const persistTimeout = 5 * time.Second

// write runs one persistence call with a timeout. A failed write is logged,
// never fatal: the in-memory state keeps the service working.
func write(what string, p Persist, f func(ctx context.Context, p Persist) error) {
	if p == nil {
		return
	}
	ctx, cancel := context.WithTimeout(context.Background(), persistTimeout)
	defer cancel()
	if err := f(ctx, p); err != nil {
		log.Printf("db: %s failed: %v", what, err)
	}
}

// Restore loads saved subscribers and keeps saving future changes to p.
func (s *Subscribers) Restore(ctx context.Context, p Persist) error {
	users, err := p.LoadSubscribers(ctx)
	if err != nil {
		return err
	}
	s.mu.Lock()
	for _, u := range users {
		s.m[u] = true
	}
	s.persist = p
	s.mu.Unlock()
	return nil
}

// Restore loads saved pairings and pending codes and keeps saving future
// changes to p.
func (g *Guard) Restore(ctx context.Context, p Persist) error {
	pairs, err := p.LoadPairs(ctx)
	if err != nil {
		return err
	}
	codes, err := p.LoadCodes(ctx)
	if err != nil {
		return err
	}
	g.mu.Lock()
	for parent, children := range pairs {
		for _, c := range children {
			if !contains(g.guardians[parent], c) {
				g.guardians[parent] = append(g.guardians[parent], c)
			}
		}
	}
	for code, rec := range codes {
		g.codes[code] = guardCode{parent: rec.Parent, at: rec.At}
	}
	g.persist = p
	g.mu.Unlock()
	return nil
}
