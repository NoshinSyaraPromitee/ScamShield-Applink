package detect

import (
	"slices"
	"testing"
)

func TestLinksAreFound(t *testing.T) {
	for msg, want := range map[string]string{
		"Verify now: http://bkash-verify.xyz":        "http://bkash-verify.xyz",
		"jan: bit.ly/nid-bd-update":                  "bit.ly/nid-bd-update",
		"see t.co/AbC123 now":                        "t.co/AbC123",
		"Login: http://103.25.11.4/bkash/login.":     "http://103.25.11.4/bkash/login",
		"WhatsApp: wa.me/8801700000001":              "wa.me/8801700000001",
		"visit www.free-gift-bd.com/claim, quickly":  "www.free-gift-bd.com/claim",
		"(details: https://nagad-offer.top/x)":       "https://nagad-offer.top/x",
		"ei link e click korun rb.gy/ab12 ajkei":     "rb.gy/ab12",
		"Download: https://bkash-update.app/new.apk": "https://bkash-update.app/new.apk",
	} {
		if got := findLinks(msg); !slices.Contains(got, want) {
			t.Errorf("%q: want link %q, got %v", msg, want, got)
		}
	}
}

func TestShortAndIPLinksAreFlagged(t *testing.T) {
	if r := Analyze("Your parcel is waiting, pay here bit.ly/3xYz", ""); !slices.Contains(r.Reasons, "shortened_link") {
		t.Errorf("bit.ly: %v", r.Reasons)
	}
	if r := Analyze("Login now http://103.25.11.4/bkash/login", ""); !slices.Contains(r.Reasons, "ip_link") {
		t.Errorf("IP link: %v", r.Reasons)
	}
}

func TestNotLinks(t *testing.T) {
	for _, msg := range []string{
		"Balance Tk 63.20. Banglalink",           // decimal number
		"Contact karim.ahmed@gmail.com for help", // email address
		"Daraz Co. Ltd. order shipped",           // abbreviation
		"Meet me at 5pm, e.g. near the gate",     // e.g.
		"ABC Company limited, thank you",         // "company" is not ".co"
	} {
		if got := findLinks(msg); len(got) != 0 {
			t.Errorf("%q: found links %v, want none", msg, got)
		}
	}
}

func TestOfficialLinksStayTrusted(t *testing.T) {
	r := Analyze("Recharge now: https://www.banglalink.net/en/personal/offers", "")
	if slices.Contains(r.Reasons, "unofficial_link") {
		t.Fatalf("banglalink.net must stay official: %v", r.Reasons)
	}
}
