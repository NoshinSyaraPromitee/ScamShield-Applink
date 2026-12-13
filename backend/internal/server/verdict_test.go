package server

import (
	"strings"
	"testing"

	"github.com/scamshield/backend/internal/detect"
)

func TestHighVerdictSaysWhyAndNot999(t *testing.T) {
	v := Verdict(detect.Analyze("Your bKash account is blocked. Send PIN now http://bkash-verify.xyz", "01712345678"))
	if !strings.HasPrefix(v, "WARNING!") {
		t.Fatalf("want a high-risk reply, got %q", v)
	}
	if !strings.Contains(v, "Why: asks for PIN/OTP/code") {
		t.Errorf("the most important reason should come first: %q", v)
	}
	if strings.Contains(v, "999") {
		t.Errorf("999 is for emergencies, not suspicious SMS: %q", v)
	}
	if !strings.Contains(v, "scam help") {
		t.Errorf("high-risk reply should point to scam help: %q", v)
	}
}

func TestMediumVerdictSaysWhy(t *testing.T) {
	v := Verdict(detect.Result{Risk: detect.RiskMedium, Reasons: []string{"too_good"}})
	if !strings.Contains(v, "Why: prize/bonus bait.") {
		t.Fatalf("got %q", v)
	}
}

func TestSafeVerdictsHaveNoReasonAndNeverSay100Safe(t *testing.T) {
	for _, risk := range []detect.Risk{detect.RiskNone, detect.RiskLow} {
		v := Verdict(detect.Result{Risk: risk, Reasons: []string{"urgency"}})
		if strings.Contains(v, "Why:") || strings.Contains(v, "999") {
			t.Errorf("%s: %q", risk, v)
		}
	}
	if v := Verdict(detect.Result{Risk: detect.RiskNone}); !strings.Contains(v, "can't be 100% sure") {
		t.Errorf("must never claim certainty: %q", v)
	}
}

func TestUnknownReasonsAreIgnored(t *testing.T) {
	if got := karon([]string{"something_new"}); got != "" {
		t.Errorf("unknown reason leaked into the SMS: %q", got)
	}
}

// Every reply must fit in one SMS (160 GSM characters), or the user pays twice.
func TestEveryVerdictFitsOneSMS(t *testing.T) {
	codes := make([]string, 0, len(reasonText))
	for c := range reasonText {
		codes = append(codes, c)
	}
	for _, risk := range []detect.Risk{detect.RiskHigh, detect.RiskMedium, detect.RiskLow, detect.RiskNone} {
		for _, a := range codes {
			for _, b := range codes {
				v := Verdict(detect.Result{Risk: risk, Reasons: []string{a, b}})
				if len(v) > 160 {
					t.Fatalf("%s with %s+%s is %d chars (>160): %q", risk, a, b, len(v), v)
				}
			}
		}
	}
	for code := range reasonText {
		if !inList(reasonOrder, code) {
			t.Errorf("reason %q has text but no place in reasonOrder", code)
		}
	}
}

func inList(list []string, s string) bool {
	for _, x := range list {
		if x == s {
			return true
		}
	}
	return false
}
func TestHighVerdictSaysWhereToReport(t *testing.T) {
v := Verdict(detect.Result{Risk: detect.RiskHigh, Reasons: []string{"asks_pin_otp"}})
if !strings.Contains(v, "Report: BTRC 100") {
t.Errorf("high-risk reply should say where to report: %q", v)
}
}
