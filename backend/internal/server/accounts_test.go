package server

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func authServer(t *testing.T) (http.Handler, *fakeGoogle, *MemAccounts) {
	t.Helper()
	g := newFakeGoogle(t)
	r, _, _ := newRouter(t)
	store := NewMemAccounts()
	return New(r, nil).WithGoogleAccounts(g.verifier(), store).Handler(), g, store
}

func post(t *testing.T, h http.Handler, path string, body map[string]any) (int, accountReply) {
	t.Helper()
	b, _ := json.Marshal(body)
	w := httptest.NewRecorder()
	h.ServeHTTP(w, httptest.NewRequest(http.MethodPost, path, bytes.NewReader(b)))
	var out accountReply
	json.Unmarshal(w.Body.Bytes(), &out)
	return w.Code, out
}

func TestGoogleSignUpThenSignInOnANewPhone(t *testing.T) {
	h, g, store := authServer(t)
	tok := g.sign(t, nil, validClaims())

	code, out := post(t, h, "/api/v1/auth/google", map[string]any{"id_token": tok})
	if code != 200 || !out.NeedsBirthDate || out.Email != "rahima.test@gmail.com" {
		t.Fatalf("first sign-in: %d %+v", code, out)
	}
	code, out = post(t, h, "/api/v1/auth/google", map[string]any{"id_token": tok, "birth_date": "1960-03-09"})
	if code != 200 || out.NeedsBirthDate || out.BirthDate != "1960-03-09" {
		t.Fatalf("sign up: %d %+v", code, out)
	}
	// "new phone": same Google account, no birth date sent
	code, out = post(t, h, "/auth/google", map[string]any{"id_token": tok})
	if code != 200 || out.NeedsBirthDate || out.BirthDate != "1960-03-09" || out.Name != "Rahima Test" {
		t.Fatalf("sign in again: %d %+v", code, out)
	}
	// stored: hash + birth date only, never the email or Google ID
	for k, rec := range store.m {
		if strings.Contains(k, "1098765432109876543210") || len(k) != 64 {
			t.Fatalf("store key must be a hash: %q", k)
		}
		if rec.BirthDate.Format(dateLayout) != "1960-03-09" {
			t.Fatalf("record: %+v", rec)
		}
	}
}

func TestGoogleSignInRejectsBadTokensAndDates(t *testing.T) {
	h, g, store := authServer(t)
	c := validClaims()
	c["aud"] = "999-other.apps.googleusercontent.com"
	if code, _ := post(t, h, "/auth/google", map[string]any{"id_token": g.sign(t, nil, c)}); code != 401 {
		t.Errorf("token for another app: got %d, want 401", code)
	}
	if code, _ := post(t, h, "/auth/google", map[string]any{}); code != 400 {
		t.Errorf("missing token: got %d, want 400", code)
	}
	tok := g.sign(t, nil, validClaims())
	for _, d := range []string{"09/03/1960", "2025-01-01", "1890-01-01", "1960-02-30"} {
		if code, _ := post(t, h, "/auth/google", map[string]any{"id_token": tok, "birth_date": d}); code != 400 {
			t.Errorf("birth_date %q: got %d, want 400", d, code)
		}
	}
	if len(store.m) != 0 {
		t.Fatal("nothing should be saved")
	}
}

func TestGoogleAccountDelete(t *testing.T) {
	h, g, store := authServer(t)
	tok := g.sign(t, nil, validClaims())
	post(t, h, "/auth/google", map[string]any{"id_token": tok, "birth_date": "1960-03-09"})
	if code, _ := post(t, h, "/auth/google/delete", map[string]any{"id_token": tok}); code != 200 {
		t.Fatalf("delete: %d", code)
	}
	if len(store.m) != 0 {
		t.Fatal("account not deleted")
	}
	if _, out := post(t, h, "/auth/google", map[string]any{"id_token": tok}); !out.NeedsBirthDate {
		t.Fatal("after delete, the next sign-in must start over")
	}
}

func TestGoogleSignInDisabledWithoutSetup(t *testing.T) {
	r, _, _ := newRouter(t)
	h := New(r, nil).Handler()
	if code, _ := post(t, h, "/auth/google", map[string]any{"id_token": "x"}); code != http.StatusServiceUnavailable {
		t.Fatalf("got %d, want 503", code)
	}
}
