package detect

import "testing"

// Real operator and bKash messages link to these domains; before this fix,
// Banglalink's own offers were rated HIGH risk.
func TestOperatorDomainsAreOfficial(t *testing.T) {
	for _, u := range []string{
		"https://banglalink.net/cms/connect/plans/INTERNET_PACKS",
		"https://mybl.digital/mybloffer",
		"https://bka.sh/CMmfjacQ",
		"https://myrobi.go.link/Bundle",
		"https://www.robi.com.bd/offers",
		"https://www.grameenphone.com/personal",
	} {
		if v := CheckLink(u); !v.Official {
			t.Errorf("%s should be official, got %+v", u, v)
		}
	}
}

// Trust is exact-or-subdomain only: lookalikes must still be caught.
func TestOperatorLookalikesStayUnofficial(t *testing.T) {
	for _, u := range []string{
		"https://banglalink.net.bonus-claim.top/x",
		"https://mybl-digital.xyz/offer",
		"https://other.go.link/x", // only myrobi.go.link is trusted, not all of go.link
		"https://bka.sh.verify-pin.click",
	} {
		if v := CheckLink(u); v.Official {
			t.Errorf("%s must not be trusted", u)
		}
	}
}

func TestRealBanglalinkOfferIsNotHighRisk(t *testing.T) {
	msg := "৫০% বোনাসের চমক, শুধুমাত্র Mukto App-এ! ৳৬৯৮: ৭৫জিবি (বোনাস সহ) - ৩০দিন; ক্লিক: https://banglalink.net/cms/connect/plans/INTERNET_PACKS"
	if r := Analyze(msg, "Mukto_Extra"); r.Risk == RiskHigh {
		t.Fatalf("Banglalink's own offer rated high: %+v", r)
	}
}
