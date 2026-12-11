package server

import (
	"crypto/subtle"
	"log"
	"net"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"time"
)

// Basic abuse protection. The backend is reachable on a public ngrok URL, so:
//   - every app endpoint is rate limited per client IP (bots, paid LLM calls,
//     guessing Family Guard codes, mass reports);
//   - AppLink webhooks can be locked to our Vercel relay with RELAY_SECRET.
// Mobile users in Bangladesh often share an IP (carrier NAT), so the limits
// are generous; they stop floods, not normal use.

type limiter struct {
	mu     sync.Mutex
	max    int
	window time.Duration
	hits   map[string][]time.Time
	now    func() time.Time
}

func newLimiter(max int, window time.Duration) *limiter {
	return &limiter{max: max, window: window, hits: map[string][]time.Time{}, now: time.Now}
}

// allow records one request for key and says whether it is within the limit.
func (l *limiter) allow(key string) bool {
	l.mu.Lock()
	defer l.mu.Unlock()
	now := l.now()
	cutoff := now.Add(-l.window)
	kept := l.hits[key][:0]
	for _, t := range l.hits[key] {
		if t.After(cutoff) {
			kept = append(kept, t)
		}
	}
	if len(kept) >= l.max {
		l.hits[key] = kept
		return false
	}
	l.hits[key] = append(kept, now)
	if len(l.hits) > 20000 { // keep memory bounded
		for k, v := range l.hits {
			if len(v) == 0 || !v[len(v)-1].After(cutoff) {
				delete(l.hits, k)
			}
		}
	}
	return true
}

// clientIP is the caller's address. Behind ngrok the real client is the last
// X-Forwarded-For entry (added by ngrok; anything before it can be forged).
func clientIP(r *http.Request) string {
	if xff := r.Header.Get("X-Forwarded-For"); xff != "" {
		parts := strings.Split(xff, ",")
		if ip := strings.TrimSpace(parts[len(parts)-1]); ip != "" {
			return ip
		}
	}
	if host, _, err := net.SplitHostPort(r.RemoteAddr); err == nil {
		return host
	}
	return r.RemoteAddr
}

// limited wraps h with a per-IP limit and answers 429 when it is exceeded.
func limited(l *limiter, name string, h http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		ip := clientIP(r)
		if !l.allow(ip) {
			log.Printf("rate limit: %s from %s", name, ip)
			w.Header().Set("Content-Type", "application/json")
			w.Header().Set("Retry-After", strconv.Itoa(int(l.window.Seconds())))
			w.WriteHeader(http.StatusTooManyRequests)
			w.Write([]byte(`{"error":"too_many_requests"}`))
			return
		}
		h(w, r)
	}
}

// WithRelaySecret locks the AppLink webhooks to our Vercel relay, which sends
// the same secret in X-Relay-Secret. Empty secret = not enforced.
func (s *Server) WithRelaySecret(secret string) *Server {
	s.relaySecret = strings.TrimSpace(secret)
	return s
}

func (s *Server) relayOnly(h http.HandlerFunc) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		if s.relaySecret != "" &&
			subtle.ConstantTimeCompare([]byte(r.Header.Get("X-Relay-Secret")), []byte(s.relaySecret)) != 1 {
			log.Printf("webhook %s: rejected (missing or wrong relay secret) from %s", r.URL.Path, clientIP(r))
			w.Header().Set("Content-Type", "application/json")
			w.WriteHeader(http.StatusForbidden)
			w.Write([]byte(`{"statusCode":"E1312","statusDetail":"unauthorized"}`))
			return
		}
		h(w, r)
	}
}