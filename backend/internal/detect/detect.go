// Package detect is the ScamShield rules engine. It mirrors the Flutter
// offline analyzer (app/lib/core/network/mock/mock_scan_analyzer.dart) and adds
// Banglish keywords. Rules are deterministic; an optional LLM fallback only
// runs on borderline results and only ever sees redacted text.
package detect

import (
	"context"
	"regexp"
	"strings"
	"unicode"
)

type Risk string

const (
	RiskNone   Risk = "none"
	RiskLow    Risk = "low"
	RiskMedium Risk = "medium"
	RiskHigh   Risk = "high"
)

type Result struct {
	Risk       Risk     `json:"risk"`
	Score      float64  `json:"score"`
	Reasons    []string `json:"reasons"`
	Highlights []string `json:"highlights"`
}

// Fallback is an optional second opinion for borderline (medium) messages.
// Implementations MUST receive redacted text only (see Redact).
type Fallback interface {
	Classify(ctx context.Context, redacted string) (Risk, error)
}

var (
	// Operator and bKash domains below were seen in real operator SMS
	// (see testdata/test_set.csv).
	officialDomains = []string{"gov.bd", "bkash.com", "bka.sh", "nagad.com.bd", "dutchbanglabank.com",
		"banglalink.net", "mybl.digital", "robi.com.bd", "myrobi.go.link", "grameenphone.com", "teletalk.com.bd"}
	// DMP traffic-case SMS come only from these numbers.
	trustedSenders = map[string]bool{"01320042207": true, "01320042227": true}

	// linkRe finds links in a message: anything after http(s):// or www.,
	// and bare domains with a known ending. The ending must be a whole word,
	// so "something.company" is not read as "something.co". Shortener and
	// raw-IP links (bit.ly, t.co, http://103.x.x.x/) are included, so the
	// checks in links.go can see them.
	linkRe = regexp.MustCompile(`(?i)\b(?:https?://|www\.)[^\s<>"']+` +
		`|\b(?:[a-z0-9-]+\.)+(?:` + linkEndings + `)\b(?:/[^\s<>"']*)?`)
	linkEndings = "com|net|org|info|bd|xyz|top|click|link|site|online|live|" +
		"ly|me|co|io|sh|gl|gd|gy|at|cc|tk|ml|ga|cf|gq|pw|ws|" +
		"app|dev|digital|store|shop|vip|buzz|icu|cyou|win|bid"
	brandRe = regexp.MustCompile(`(?i)bkash|nagad|rocket|bank|dmp|traffic|police|বিকাশ|নগদ|ব্যাংক|পুলিশ`)

	rules = []struct {
		code  string
		words []string
	}{
		{"urgency", []string{"urgent", "immediately", "within 24", "blocked", "suspend", "deactivate", "legal action", "joruri", "ajkei", "block hoye",
			"bondho hobe", "bondho hoye", "bondho kore deya hobe", "জরুরি", "ব্লক", "আজই", "২৪ ঘণ্টা", "বন্ধ হয়ে", "বন্ধ হবে", "বন্ধ করে দেওয়া হবে"}},
		{"asks_secret", []string{"pin", "otp", "password", "code den", "code pathan", "share the code", "send the code", "পিন", "ওটিপি", "পাসওয়ার্ড"}},
		{"too_good", []string{"won", "cashback", "prize", "lottery", "bonus", "gift", "puroskar", "ক্যাশব্যাক", "পুরস্কার", "লটারি", "উপহার"}},
		{"pay_fast", []string{"% off", "discount", "pay now", "fine", "fee", "refund", "jorimana", "ছাড়", "জরিমানা", "ফি", "ফেরত"}},
		{"wrong_transfer", []string{"wrong transaction", "by mistake", "vul kore", "ভুল করে"}},
	}

	// Phrases that mean the message WARNS about secrets rather than asks for them.
	warnRe = regexp.MustCompile(`(?i)do not share|don.t share|never share|শেয়ার করবেন না|কাউকে দেবেন না|dibena|dien na`)

	phoneRe = regexp.MustCompile(`(?:\+?88)?01[3-9]\d{8}`)
	asciiRe = regexp.MustCompile(`^[\x00-\x7F]+$`)
)

// NormalizeNumber returns a local 01XXXXXXXXX number, or "" if s isn't one.
func NormalizeNumber(s string) string {
	var b strings.Builder
	for _, r := range s {
		if r >= '0' && r <= '9' {
			b.WriteRune(r)
		}
	}
	d := strings.TrimPrefix(b.String(), "88")
	if len(d) == 11 && strings.HasPrefix(d, "01") {
		return d
	}
	return ""
}

func find(text, word string) string {
	lower := strings.ToLower(text)
	w := strings.ToLower(word)
	if asciiRe.MatchString(word) {
		re := regexp.MustCompile(`(?i)(^|[^A-Za-z])` + regexp.QuoteMeta(w) + `($|[^A-Za-z])`)
		if re.MatchString(lower) {
			return word
		}
		return ""
	}
	if findBangla(text, word) {
		return word
	}
	return ""
}

// findBangla finds a Bangla word at the start of a word, so "ফি" (fee) is
// not found inside "ফিরব" (will return). Bangla adds endings to words
// ("জরিমানার", "পুরস্কারটি"), so the end only has to be a word boundary for
// very short words (2 letters or less), where a match inside a longer word
// is almost always a different word.
func findBangla(text, word string) bool {
	short := len([]rune(word)) <= 2
	for from := 0; ; {
		i := strings.Index(text[from:], word)
		if i < 0 {
			return false
		}
		i += from
		end := i + len(word)
		if !inWordBefore(text, i) && (!short || !inWordAfter(text, end)) {
			return true
		}
		from = i + 1
		for from < len(text) && !utf8RuneStart(text[from]) {
			from++
		}
	}
}

// inWord reports whether r is part of a word: a letter, a digit, or a Bangla
// vowel sign / mark (which belongs to the letter before it).
func inWord(r rune) bool {
	return unicode.IsLetter(r) || unicode.IsDigit(r) || unicode.IsMark(r)
}

func inWordBefore(text string, i int) bool {
	if i == 0 {
		return false
	}
	r := []rune(text[:i])
	return inWord(r[len(r)-1])
}

func inWordAfter(text string, end int) bool {
	for _, r := range text[end:] {
		return inWord(r)
	}
	return false
}

func utf8RuneStart(b byte) bool { return b&0xC0 != 0x80 }

// Analyze scores a message. sender may be empty/unknown.
func Analyze(message, sender string) Result {
	var reasons, highlights []string
	seenR, seenH := map[string]bool{}, map[string]bool{}
	flag := func(code, text string) {
		if !seenR[code] {
			seenR[code] = true
			reasons = append(reasons, code)
		}
		if text != "" && !seenH[text] {
			seenH[text] = true
			highlights = append(highlights, text)
		}
	}

	for _, u := range findLinks(message) {
		for _, code := range CheckLink(u).Reasons {
			flag(code, u)
		}
	}
	warns := warnRe.MatchString(message)
	for _, r := range rules {
		if warns && r.code == "asks_secret" {
			continue
		}
		for _, w := range r.words {
			if f := find(message, w); f != "" {
				flag(r.code, f)
			}
		}
	}

	local := NormalizeNumber(sender)
	trusted := trustedSenders[local]
	if !trusted && local != "" && brandRe.MatchString(message) {
		flag("personal_number", "")
	}

	var score float64
	for _, r := range reasons {
		if r == "asks_secret" || r == "unofficial_link" || r == "lookalike_domain" || r == "apk_download" {
			score += 0.35
		} else {
			score += 0.2
		}
	}
	if score > 1 {
		score = 1
	}

	var risk Risk
	switch {
	case trusted && !seenR["unofficial_link"]:
		risk = RiskLow // never "100% safe"
	case score >= 0.55:
		risk = RiskHigh
	case score >= 0.2:
		risk = RiskMedium
	default:
		risk = RiskNone
	}
	if reasons == nil {
		reasons = []string{}
	}
	if highlights == nil {
		highlights = []string{}
	}
	return Result{Risk: risk, Score: score, Reasons: reasons, Highlights: highlights}
}

// findLinks returns the links in message, without trailing punctuation and
// without email addresses ("karim@gmail.com" is not a link).
func findLinks(message string) []string {
	var out []string
	for _, m := range linkRe.FindAllStringIndex(message, -1) {
		if m[0] > 0 && message[m[0]-1] == '@' {
			continue
		}
		u := strings.TrimRight(message[m[0]:m[1]], ".,;:!?)'\"।")
		if u != "" {
			out = append(out, u)
		}
	}
	return out
}

// Redact strips phone numbers and URLs so no personal data reaches an LLM.
func Redact(message string) string {
	m := phoneRe.ReplaceAllString(message, "[NUMBER]")
	return linkRe.ReplaceAllString(m, "[LINK]")
}

// AnalyzeWithFallback runs the rules, then asks fb (if set) only about
// medium-risk results. Any fallback error keeps the rules result.
func AnalyzeWithFallback(ctx context.Context, fb Fallback, message, sender string) Result {
	res := Analyze(message, sender)
	if fb == nil || res.Risk != RiskMedium {
		return res
	}
	if r, err := fb.Classify(ctx, Redact(message)); err == nil && (r == RiskHigh || r == RiskLow) {
		res.Risk = r
		res.Reasons = append(res.Reasons, "llm_second_opinion")
	}
	return res
}
