package server

import (
	"strings"
	"testing"

	"github.com/scamshield/backend/internal/detect"
)

func TestHighVerdictPointsToHelpNot999(t *testing.T) {
	v := Verdict(detect.Analyze("Your bKash account is blocked. Send PIN now http://bkash-verify.xyz", "01712345678"))
	if !strings.HasPrefix(v, "SABDHAN!") {
		t.Fatalf("want a high-risk reply, got %q", v)
	}
	if strings.Contains(v, "999") {
		t.Errorf("999 is for emergencies, not suspicious SMS: %q", v)
	}
	if !strings.Contains(v, "scam help") {
		t.Errorf("high-risk reply should point to scam help: %q", v)
	}
}

func TestSafeVerdictsNeverSay100Safe(t *testing.T) {
	if v := Verdict(detect.Result{Risk: detect.RiskNone}); !strings.Contains(v, "100% nishchit bola jay na") {
		t.Errorf("must never claim certainty: %q", v)
	}
}

// Every reply must fit in one SMS (160 GSM characters), or the user pays twice.
func TestEveryVerdictFitsOneSMS(t *testing.T) {
	for _, risk := range []detect.Risk{detect.RiskHigh, detect.RiskMedium, detect.RiskLow, detect.RiskNone} {
		if v := Verdict(detect.Result{Risk: risk}); len(v) > 160 {
			t.Errorf("%s is %d chars (>160): %q", risk, len(v), v)
		}
	}
}
