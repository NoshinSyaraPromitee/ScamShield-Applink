package detect

import (
	"slices"
	"testing"
)

// Bangla words must start a word, and very short ones must be whole words:
// "ফি" (fee) is not inside "ফিরব" (will return).
func TestBanglaShortWordIsNotFoundInsideAnotherWord(t *testing.T) {
	r := Analyze("আম্মা, আমি আজ রাতে বাসায় ফিরব। চিন্তা করো না।", "")
	if slices.Contains(r.Reasons, "pay_fast") || r.Risk != RiskNone {
		t.Fatalf("a note to mom must not be flagged: %+v", r)
	}
	for _, msg := range []string{"ভর্তি ফি ৫০০ টাকা বিকাশে পাঠান", "ফি: ৫০০ টাকা", "রেজিস্ট্রেশন ফি দিন"} {
		if !slices.Contains(Analyze(msg, "").Reasons, "pay_fast") {
			t.Errorf("%q: the word ফি must still be found", msg)
		}
	}
}

func TestBanglaWordsStillMatchWithEndings(t *testing.T) {
	// longer Bangla words may carry endings (-র, -টি, -কে)
	for msg, code := range map[string]string{
		"আপনার জরিমানার টাকা আজই দিন": "pay_fast",
		"আপনি পুরস্কারটি জিতেছেন":     "too_good",
	} {
		if !slices.Contains(Analyze(msg, "").Reasons, code) {
			t.Errorf("%q: want %s", msg, code)
		}
	}
}
