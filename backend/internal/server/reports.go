package server

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"log"
	"regexp"
	"strings"
	"sync"
	"time"
)

// Reports is the crowd list of numbers people reported as scams.
//
// Safeguards (agreed in the sheet, rows 66-67):
//   - only DIFFERENT reporters count: one SMS sender (masked AppLink ID) or one
//     app install counts once per number, however often they report;
//   - a number is shown as reported only from WarnAt (3) reporters, and only
//     reports from the last ReportWindow (30 days) count; older ones expire;
//   - a reporter can file at most MaxPerDay (5) new reports in 24 hours;
//   - numbers and reporters are stored only as salted hashes, and there is no
//     list endpoint: a number is only looked up when someone asks about it;
//   - the wording is "reported by N people", never "this is a scammer".
type Reports struct {
	mu       sync.Mutex
	byNumber map[string]map[string]time.Time // number hash -> reporter hash -> when
	byUser   map[string][]time.Time          // reporter hash -> report times (rate limit)
	salt     string
	persist  ReportStore
	now      func() time.Time
}

const (
	WarnAt       = 3
	ReportWindow = 30 * 24 * time.Hour
	MaxPerDay    = 5
)

var (
	ErrBadNumber = errors.New("bad_number")
	ErrTooMany   = errors.New("too_many_reports")
)

// ReportStore saves reports (e.g. in Supabase). Only hashes, never raw numbers.
type ReportStore interface {
	LoadReports(ctx context.Context, since time.Time) ([]ReportRecord, error)
	SaveReport(ctx context.Context, rec ReportRecord) error
}

type ReportRecord struct {
	Number   string // hash
	Reporter string // hash
	At       time.Time
}

// NewReports keeps reports in memory; salt makes the stored hashes useless
// without it (set REPORT_SALT in backend/.env).
func NewReports(salt string) *Reports {
	return &Reports{
		byNumber: map[string]map[string]time.Time{},
		byUser:   map[string][]time.Time{},
		salt:     salt,
		now:      time.Now,
	}
}

var bdMobile = regexp.MustCompile(`^01[3-9][0-9]{8}$`)

// NormalizeNumber returns 01XXXXXXXXX, or "" if it is not a BD mobile number.
// Accepts +880 / 880, a missing leading 0, spaces, dashes and Bangla digits.
func NormalizeNumber(raw string) string {
	var b strings.Builder
	for _, r := range raw {
		switch {
		case r >= '0' && r <= '9':
			b.WriteRune(r)
		case r >= '\u09E6' && r <= '\u09EF':
			b.WriteRune('0' + (r - '\u09E6'))
		}
	}
	d := b.String()
	if strings.HasPrefix(d, "880") && len(d) == 13 {
		d = "0" + d[3:]
	}
	if len(d) == 10 && d[0] == '1' {
		d = "0" + d
	}
	if !bdMobile.MatchString(d) {
		return ""
	}
	return d
}

func (r *Reports) hash(kind, v string) string {
	h := sha256.Sum256([]byte(r.salt + "|" + kind + "|" + v))
	return hex.EncodeToString(h[:])
}

// Report records that reporter thinks number is a scam. It returns the number
// of different people who reported it in the window (after this report).
// Reporting the same number twice is fine and changes nothing.
func (r *Reports) Report(number, reporter string) (int, error) {
	n := NormalizeNumber(number)
	if n == "" {
		return 0, ErrBadNumber
	}
	nh, rh := r.hash("n", n), r.hash("r", reporter)
	now := r.now()

	r.mu.Lock()
	r.pruneLocked(now)
	if _, done := r.byNumber[nh][rh]; done {
		c := len(r.byNumber[nh])
		r.mu.Unlock()
		return c, nil
	}
	var recent []time.Time
	for _, t := range r.byUser[rh] {
		if now.Sub(t) < 24*time.Hour {
			recent = append(recent, t)
		}
	}
	if len(recent) >= MaxPerDay {
		r.byUser[rh] = recent
		r.mu.Unlock()
		return 0, ErrTooMany
	}
	r.byUser[rh] = append(recent, now)
	if r.byNumber[nh] == nil {
		r.byNumber[nh] = map[string]time.Time{}
	}
	r.byNumber[nh][rh] = now
	c := len(r.byNumber[nh])
	p := r.persist
	r.mu.Unlock()

	if p != nil {
		rec := ReportRecord{Number: nh, Reporter: rh, At: now}
		ctx, cancel := context.WithTimeout(context.Background(), persistTimeout)
		defer cancel()
		if err := p.SaveReport(ctx, rec); err != nil {
			log.Printf("db: save report failed: %v", err)
		}
	}
	return c, nil
}

// Lookup returns how many different people reported number in the window,
// but only once it reaches WarnAt; below that it returns 0, so a single
// angry person cannot label anyone.
func (r *Reports) Lookup(number string) int {
	n := NormalizeNumber(number)
	if n == "" {
		return 0
	}
	nh := r.hash("n", n)
	r.mu.Lock()
	defer r.mu.Unlock()
	r.pruneLocked(r.now())
	if c := len(r.byNumber[nh]); c >= WarnAt {
		return c
	}
	return 0
}

func (r *Reports) pruneLocked(now time.Time) {
	for nh, m := range r.byNumber {
		for rh, t := range m {
			if now.Sub(t) >= ReportWindow {
				delete(m, rh)
			}
		}
		if len(m) == 0 {
			delete(r.byNumber, nh)
		}
	}
}

// Restore loads reports from the window and keeps saving new ones to p.
func (r *Reports) Restore(ctx context.Context, p ReportStore) error {
	recs, err := p.LoadReports(ctx, r.now().Add(-ReportWindow))
	if err != nil {
		return err
	}
	r.mu.Lock()
	defer r.mu.Unlock()
	for _, rec := range recs {
		if r.byNumber[rec.Number] == nil {
			r.byNumber[rec.Number] = map[string]time.Time{}
		}
		r.byNumber[rec.Number][rec.Reporter] = rec.At
		r.byUser[rec.Reporter] = append(r.byUser[rec.Reporter], rec.At)
	}
	r.persist = p
	return nil
}

// SMS replies (short Banglish, ASCII, one SMS each).
const (
	msgReportUsage   = "Likhun: scam report 01XXXXXXXXX (je number theke protarona korte cheyeche). - ScamShield"
	msgReportTooMany = "Aj onek report korechen. Kal abar chesta korun. - ScamShield"
	msgNumberUsage   = "Likhun: scam number 01XXXXXXXXX, dekhabo koto jon report koreche. - ScamShield"
)

func msgReported(n string, count int) string {
	if count >= WarnAt {
		return fmt.Sprintf("Dhonnobad. %s number ti ekhon %d jon report koreche; onnora sotorko barta pabe. - ScamShield", n, count)
	}
	return fmt.Sprintf("Dhonnobad, report neya hoyeche. %d jon alada manush report korle onnoder sotorko kora hobe. - ScamShield", WarnAt)
}

func msgLookup(n string, count int) string {
	if count >= WarnAt {
		return fmt.Sprintf("SABDHAN: %s number ti %d jon protarona hishebe report koreche (gato 30 din). PIN/OTP/taka diben na. - ScamShield", n, count)
	}
	return fmt.Sprintf("%s er biruddhe jothesto report nei. Tobu PIN/OTP kauke diben na. - ScamShield", n)
}

// HandleSMS answers "scam report <number>" (kind "report") and
// "scam number <number>" (kind "number"). user is the raw masked sourceAddress.
func (r *Reports) HandleSMS(ctx context.Context, send Sender, user, kind, arg string) {
	n := NormalizeNumber(arg)
	var msg string
	switch {
	case kind == "report" && n == "":
		msg = msgReportUsage
	case kind == "report":
		c, err := r.Report(n, "sms:"+user)
		switch {
		case errors.Is(err, ErrTooMany):
			msg = msgReportTooMany
		case err != nil:
			msg = msgReportUsage
		default:
			msg = msgReported(n, c)
		}
	case n == "":
		msg = msgNumberUsage
	default:
		msg = msgLookup(n, r.Lookup(n))
	}
	if err := send.SendSMS(ctx, user, msg); err != nil {
		log.Printf("reports: send failed: %v", err)
	}
}