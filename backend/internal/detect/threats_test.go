package detect

import (
	"slices"
	"testing"
)

func TestBanglishThreats(t *testing.T) {
	r := Analyze("Apnar NID update na korle SIM bondho hobe. Ekhoni ei link e jan: bit.ly/nid-bd-update", "")
	for _, code := range []string{"urgency", "unofficial_link", "shortened_link"} {
		if !slices.Contains(r.Reasons, code) {
			t.Errorf("want %s, got %v", code, r.Reasons)
		}
	}
	if r.Risk != RiskHigh {
		t.Errorf("NID/SIM threat with a short link: want high, got %s (%v)", r.Risk, r.Reasons)
	}
}

func TestBanglaThreats(t *testing.T) {
	for _, msg := range []string{"আপনার সিম বন্ধ হবে, এখনই কল করুন", "আপনার অ্যাকাউন্ট বন্ধ করে দেওয়া হবে"} {
		if !slices.Contains(Analyze(msg, "").Reasons, "urgency") {
			t.Errorf("%q: want urgency", msg)
		}
	}
	// "bondho" alone is everyday Banglish ("dokan bondho") and must not count
	if slices.Contains(Analyze("Aj dokan bondho, kal kheye ashbo", "").Reasons, "urgency") {
		t.Error(`"dokan bondho" must not be urgency`)
	}
}
