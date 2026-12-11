package server

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

func TestLimiterBlocksAfterMaxAndRecovers(t *testing.T) {
	now := time.Unix(1_000_000, 0)
	l := newLimiter(3, time.Minute)
	l.now = func() time.Time { return now }
	for i := 0; i < 3; i++ {
		if !l.allow("1.2.3.4") {
			t.Fatalf("request %d should pass", i+1)
		}
	}
	if l.allow("1.2.3.4") {
		t.Fatal("4th request in the window must be blocked")
	}
	if !l.allow("5.6.7.8") {
		t.Fatal("another IP has its own limit")
	}
	now = now.Add(61 * time.Second)
	if !l.allow("1.2.3.4") {
		t.Fatal("limit must reset after the window")
	}
}

func TestClientIPUsesLastForwardedFor(t *testing.T) {
	r := httptest.NewRequest("GET", "/", nil)
	r.Header.Set("X-Forwarded-For", "6.6.6.6, 203.0.113.9")
	if got := clientIP(r); got != "203.0.113.9" {
		t.Fatalf("got %q", got)
	}
}

func TestPairingIsRateLimited(t *testing.T) {
	h := New(nil, nil).Handler()
	var last int
	for i := 0; i < 11; i++ {
		w := httptest.NewRecorder()
		r := httptest.NewRequest("POST", "/api/v1/family/pair", strings.NewReader(`{"code":"0000"}`))
		r.RemoteAddr = "198.51.100.7:1234"
		h.ServeHTTP(w, r)
		last = w.Code
	}
	if last != http.StatusTooManyRequests {
		t.Fatalf("11th pairing attempt should be 429, got %d", last)
	}
}

func TestWebhookNeedsRelaySecret(t *testing.T) {
	h := New(nil, nil).WithRelaySecret("s3cret").Handler()
	body := `{"sourceAddress":"tel:x","message":"scam help"}`

	w := httptest.NewRecorder()
	h.ServeHTTP(w, httptest.NewRequest("POST", "/sms/receive", strings.NewReader(body)))
	if w.Code != http.StatusForbidden {
		t.Fatalf("without the secret: got %d, want 403", w.Code)
	}

	w = httptest.NewRecorder()
	r := httptest.NewRequest("POST", "/subscription/notify", strings.NewReader(`{}`))
	r.Header.Set("X-Relay-Secret", "wrong")
	h.ServeHTTP(w, r)
	if w.Code != http.StatusForbidden {
		t.Fatalf("wrong secret: got %d, want 403", w.Code)
	}

	w = httptest.NewRecorder()
	r = httptest.NewRequest("POST", "/sms/report", strings.NewReader(`{}`))
	r.Header.Set("X-Relay-Secret", "s3cret")
	h.ServeHTTP(w, r)
	if w.Code != http.StatusOK || !strings.Contains(w.Body.String(), "S1000") {
		t.Fatalf("right secret: got %d %s", w.Code, w.Body.String())
	}
}