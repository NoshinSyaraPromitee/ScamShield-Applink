package server

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"log"
	"net/http"
	"strings"
	"sync"
	"time"
)

// App accounts made with "Sign in with Google" (task row 78).
//
// The server keeps only what a new phone needs to restore the account:
//   - a SHA-256 hash of the Google user ID (not the ID itself),
//   - the date of birth (sets the app's look for the user's age),
//   - when the account was made and last used.
//
// Name and email are read from Google's verified token at every sign-in and
// sent back to the app, but never stored on the server. Phone-number
// accounts are unchanged: they stay on the phone only.

// AccountRecord is one stored Google account.
type AccountRecord struct {
	UserHash  string    // sha256(Google sub), hex
	BirthDate time.Time // date only
	CreatedAt time.Time
	LastSeen  time.Time
}

// AccountStore saves Google accounts (Supabase table app_users).
type AccountStore interface {
	GetAccount(ctx context.Context, userHash string) (AccountRecord, bool, error)
	SaveAccount(ctx context.Context, rec AccountRecord) error
	DeleteAccount(ctx context.Context, userHash string) error
}

// MemAccounts keeps accounts in memory (no DATABASE_URL, and tests).
type MemAccounts struct {
	mu sync.Mutex
	m  map[string]AccountRecord
}

func NewMemAccounts() *MemAccounts { return &MemAccounts{m: map[string]AccountRecord{}} }

func (s *MemAccounts) GetAccount(_ context.Context, h string) (AccountRecord, bool, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	r, ok := s.m[h]
	return r, ok, nil
}

func (s *MemAccounts) SaveAccount(_ context.Context, r AccountRecord) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if old, ok := s.m[r.UserHash]; ok && !old.CreatedAt.IsZero() {
		r.CreatedAt = old.CreatedAt
	}
	s.m[r.UserHash] = r
	return nil
}

func (s *MemAccounts) DeleteAccount(_ context.Context, h string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	delete(s.m, h)
	return nil
}

// tokenVerifier is what the handlers need from GoogleVerifier (faked in tests).
type tokenVerifier interface {
	Verify(ctx context.Context, token string) (GoogleClaims, error)
}

// WithGoogleAccounts enables POST /auth/google and POST /auth/google/delete.
func (s *Server) WithGoogleAccounts(v tokenVerifier, store AccountStore) *Server {
	s.googleAuth, s.accounts = v, store
	return s
}

func googleUserHash(sub string) string {
	sum := sha256.Sum256([]byte("google:" + sub))
	return hex.EncodeToString(sum[:])
}

// accountReply is what the app gets back. Name and email come from the
// token, not from our database.
type accountReply struct {
	NeedsBirthDate bool   `json:"needs_birth_date"`
	GoogleID       string `json:"google_id"`
	Name           string `json:"name"`
	Email          string `json:"email"`
	BirthDate      string `json:"birth_date,omitempty"` // YYYY-MM-DD
}

const dateLayout = "2006-01-02"

// authGoogle signs a Google user in.
//
//	{"id_token": "..."}                            -> saved profile, or needs_birth_date
//	{"id_token": "...", "birth_date": "1960-03-09"} -> saves the birth date (sign up)
func (s *Server) authGoogle(w http.ResponseWriter, r *http.Request) {
	if s.googleAuth == nil || s.accounts == nil {
		http.Error(w, "google sign-in not enabled", http.StatusServiceUnavailable)
		return
	}
	var in struct {
		IDToken   string `json:"id_token"`
		BirthDate string `json:"birth_date"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 1<<13)).Decode(&in); err != nil || in.IDToken == "" {
		http.Error(w, "id_token required", http.StatusBadRequest)
		return
	}
	claims, ok := s.verifyGoogle(w, r, in.IDToken)
	if !ok {
		return
	}
	reply := accountReply{GoogleID: claims.Sub, Name: displayName(claims), Email: claims.Email}
	h := googleUserHash(claims.Sub)
	now := time.Now().UTC()

	if in.BirthDate != "" {
		dob, err := time.Parse(dateLayout, in.BirthDate)
		if err != nil || !plausibleBirthDate(dob, now) {
			http.Error(w, "birth_date must be YYYY-MM-DD, age 5 to 120", http.StatusBadRequest)
			return
		}
		if err := s.accounts.SaveAccount(r.Context(), AccountRecord{UserHash: h, BirthDate: dob, CreatedAt: now, LastSeen: now}); err != nil {
			log.Printf("auth/google: save failed: %v", err)
			http.Error(w, "could not save account", http.StatusServiceUnavailable)
			return
		}
		reply.BirthDate = dob.Format(dateLayout)
		writeJSON(w, reply)
		return
	}

	rec, found, err := s.accounts.GetAccount(r.Context(), h)
	if err != nil {
		log.Printf("auth/google: load failed: %v", err)
		http.Error(w, "could not load account", http.StatusServiceUnavailable)
		return
	}
	if !found {
		reply.NeedsBirthDate = true
		writeJSON(w, reply)
		return
	}
	rec.LastSeen = now
	if err := s.accounts.SaveAccount(r.Context(), rec); err != nil {
		log.Printf("auth/google: last-seen update failed: %v", err) // not fatal
	}
	reply.BirthDate = rec.BirthDate.Format(dateLayout)
	writeJSON(w, reply)
}

// authGoogleDelete removes the Google account from our server. The Google
// token proves it is the owner asking.
func (s *Server) authGoogleDelete(w http.ResponseWriter, r *http.Request) {
	if s.googleAuth == nil || s.accounts == nil {
		http.Error(w, "google sign-in not enabled", http.StatusServiceUnavailable)
		return
	}
	var in struct {
		IDToken string `json:"id_token"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 1<<13)).Decode(&in); err != nil || in.IDToken == "" {
		http.Error(w, "id_token required", http.StatusBadRequest)
		return
	}
	claims, ok := s.verifyGoogle(w, r, in.IDToken)
	if !ok {
		return
	}
	if err := s.accounts.DeleteAccount(r.Context(), googleUserHash(claims.Sub)); err != nil {
		log.Printf("auth/google/delete: %v", err)
		http.Error(w, "could not delete account", http.StatusServiceUnavailable)
		return
	}
	writeJSON(w, map[string]bool{"deleted": true})
}

// verifyGoogle answers 401 for a bad token (logged without the token).
func (s *Server) verifyGoogle(w http.ResponseWriter, r *http.Request, token string) (GoogleClaims, bool) {
	c, err := s.googleAuth.Verify(r.Context(), token)
	if err == nil {
		return c, true
	}
	if strings.HasPrefix(err.Error(), "google keys:") {
		log.Printf("auth/google: %v", err)
		http.Error(w, "could not reach Google, try again", http.StatusServiceUnavailable)
		return c, false
	}
	log.Printf("auth/google: rejected token from %s: %v", clientIP(r), err)
	http.Error(w, "invalid Google sign-in", http.StatusUnauthorized)
	return c, false
}

func displayName(c GoogleClaims) string {
	if n := strings.TrimSpace(c.Name); n != "" {
		return n
	}
	if at := strings.IndexByte(c.Email, '@'); at > 0 {
		return c.Email[:at]
	}
	return c.Email
}

func plausibleBirthDate(dob, now time.Time) bool {
	age := now.Year() - dob.Year()
	if now.Month() < dob.Month() || (now.Month() == dob.Month() && now.Day() < dob.Day()) {
		age--
	}
	return age >= 5 && age <= 120
}
