package server

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"
)

func TestNormalizeNumber(t *testing.T) {
	for in, want := range map[string]string{
		"01712345678":      "01712345678",
		"+880 1712-345678": "01712345678",
		"1712345678":       "01712345678",
		"\u09E6\u09E7\u09ED\u09E7\u09E8\u09E9\u09EA\u09EB\u09EC\u09ED\u09EE": "01712345678",
		"16247":      "",
		"0121234567": "",
		"abc":        "",
	} {
		if got := NormalizeNumber(in); got != want {
			t.Errorf("%q: got %q want %q", in, got, want)
		}
	}
}

func TestReportsNeedThreeDifferentPeople(t *testing.T) {
	r := NewReports("test")
	for i := 0; i < 5; i++ { // the same person five times still counts once
		r.Report("01712345678", "sms:A")
	}
	if c := r.Lookup("01712345678"); c != 0 {
		t.Fatalf("one reporter must not be shown, got %d", c)
	}
	r.Report("+8801712345678", "sms:B")
	if c := r.Lookup("01712345678"); c != 0 {
		t.Fatalf("two reporters must not be shown, got %d", c)
	}
	if c, _ := r.Report("1712345678", "app:C"); c != 3 {
		t.Fatalf("third reporter: got %d", c)
	}
	if c := r.Lookup("01712345678"); c != 3 {
		t.Fatalf("lookup after 3: got %d", c)
	}
}

func TestReportsExpire(t *testing.T) {
	r := NewReports("test")
	now := time.Date(2026, 12, 1, 10, 0, 0, 0, time.UTC)
	r.now = func() time.Time { return now }
	for _, who := range []string{"a", "b", "c"} {
		r.Report("01712345678", who)
	}
	now = now.Add(ReportWindow + time.Hour)
	if c := r.Lookup("01712345678"); c != 0 {
		t.Fatalf("old reports must expire, got %d", c)
	}
}

func TestReportsRateLimit(t *testing.T) {
	r := NewReports("test")
	for i := 0; i < MaxPerDay; i++ {
		if _, err := r.Report("0171234567"+string(rune('0'+i)), "spammer"); err != nil {
			t.Fatalf("report %d: %v", i, err)
		}
	}
	if _, err := r.Report("01812345678", "spammer"); err != ErrTooMany {
		t.Fatalf("6th report in a day: got %v", err)
	}
	if _, err := r.Report("12345", "someone"); err != ErrBadNumber {
		t.Fatalf("bad number: got %v", err)
	}
}

func TestRouterReportAndNumber(t *testing.T) {
	router, sender, _ := newRouter(t)
	rep := NewReports("test")
	router.WithReports(rep)

	router.Route(masked, "scam report 01712345678")
	if len(sender.sent) != 1 || !strings.Contains(sender.sent[0], "Thank you") {
		t.Fatalf("report reply: %v", sender.sent)
	}
	rep.Report("01712345678", "b")
	rep.Report("01712345678", "c")
	router.Route(masked, "scam number 01712345678")
	if last := sender.sent[len(sender.sent)-1]; !strings.Contains(last, "by 3 people") {
		t.Fatalf("lookup reply: %q", last)
	}
	for _, m := range sender.sent {
		if len(m) > 160+len(masked)+1 {
			t.Errorf("reply too long for one SMS: %q", m)
		}
	}
}

func TestForwardedMessageStartingWithNumberIsStillChecked(t *testing.T) {
	if isNumberCommand("number 01712345678 e 5000 taka pathan, apnar account block") {
		t.Fatal("a scam message starting with 'number' must not become a lookup")
	}
	if !isNumberCommand("report") || !isNumberCommand("number 017 1234 5678") {
		t.Fatal("commands not recognised")
	}
}

func TestReportHTTP(t *testing.T) {
	srv := New(nil, nil).WithReports(NewReports("test"))
	h := srv.Handler()
	for _, dev := range []string{"d1", "d2", "d3"} {
		req := httptest.NewRequest("POST", "/api/v1/report", strings.NewReader(`{"number":"01712345678"}`))
		req.Header.Set("X-Device-Id", dev)
		w := httptest.NewRecorder()
		h.ServeHTTP(w, req)
		if w.Code != http.StatusOK {
			t.Fatalf("report %s: %d %s", dev, w.Code, w.Body)
		}
	}
	w := httptest.NewRecorder()
	h.ServeHTTP(w, httptest.NewRequest("GET", "/api/v1/lookup?number=01712345678", nil))
	var out struct {
		Reports int `json:"reports"`
	}
	json.NewDecoder(w.Body).Decode(&out)
	if out.Reports != 3 {
		t.Fatalf("lookup: %s", w.Body)
	}
	req := httptest.NewRequest("POST", "/api/v1/report", strings.NewReader(`{"number":"01712345678"}`))
	w = httptest.NewRecorder()
	h.ServeHTTP(w, req)
	if w.Code != http.StatusBadRequest {
		t.Fatalf("report without device id should fail, got %d", w.Code)
	}
}