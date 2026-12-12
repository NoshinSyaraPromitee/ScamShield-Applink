package server

import (
	"context"
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"math/big"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

const testClientID = "123-test.apps.googleusercontent.com"

var testNow = time.Date(2026, 12, 12, 12, 0, 0, 0, time.UTC)

// fakeGoogle serves a JWKS like https://www.googleapis.com/oauth2/v3/certs.
type fakeGoogle struct {
	key     *rsa.PrivateKey
	kid     string
	srv     *httptest.Server
	fetches atomic.Int32
}

func newFakeGoogle(t *testing.T) *fakeGoogle {
	t.Helper()
	key, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatal(err)
	}
	g := &fakeGoogle{key: key, kid: "kid-1"}
	g.srv = httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		g.fetches.Add(1)
		w.Header().Set("Cache-Control", "public, max-age=3600")
		json.NewEncoder(w).Encode(map[string]any{"keys": []map[string]string{{
			"kid": g.kid, "kty": "RSA", "alg": "RS256", "use": "sig",
			"n": base64.RawURLEncoding.EncodeToString(key.N.Bytes()),
			"e": base64.RawURLEncoding.EncodeToString(big.NewInt(int64(key.E)).Bytes()),
		}}})
	}))
	t.Cleanup(g.srv.Close)
	return g
}

func (g *fakeGoogle) verifier() *GoogleVerifier {
	v := NewGoogleVerifier(testClientID)
	v.JWKSURL = g.srv.URL
	v.now = func() time.Time { return testNow }
	return v
}

func validClaims() map[string]any {
	return map[string]any{
		"iss": "https://accounts.google.com", "aud": testClientID, "sub": "1098765432109876543210",
		"email": "rahima.test@gmail.com", "email_verified": true, "name": "Rahima Test",
		"iat": testNow.Add(-time.Minute).Unix(), "exp": testNow.Add(59 * time.Minute).Unix(),
	}
}

func (g *fakeGoogle) sign(t *testing.T, header, claims map[string]any) string {
	t.Helper()
	enc := func(v any) string {
		b, _ := json.Marshal(v)
		return base64.RawURLEncoding.EncodeToString(b)
	}
	if header == nil {
		header = map[string]any{"alg": "RS256", "kid": g.kid, "typ": "JWT"}
	}
	signing := enc(header) + "." + enc(claims)
	sum := sha256.Sum256([]byte(signing))
	sig, err := rsa.SignPKCS1v15(rand.Reader, g.key, crypto.SHA256, sum[:])
	if err != nil {
		t.Fatal(err)
	}
	return signing + "." + base64.RawURLEncoding.EncodeToString(sig)
}

func TestVerifyAcceptsAValidGoogleToken(t *testing.T) {
	g := newFakeGoogle(t)
	c, err := g.verifier().Verify(context.Background(), g.sign(t, nil, validClaims()))
	if err != nil {
		t.Fatal(err)
	}
	if c.Sub != "1098765432109876543210" || c.Email != "rahima.test@gmail.com" || c.Name != "Rahima Test" {
		t.Fatalf("claims: %+v", c)
	}
}

func TestVerifyRejects(t *testing.T) {
	g := newFakeGoogle(t)
	other, _ := rsa.GenerateKey(rand.Reader, 2048)
	forged := &fakeGoogle{key: other, kid: g.kid}

	with := func(k string, v any) map[string]any { c := validClaims(); c[k] = v; return c }
	cases := map[string]struct {
		token string
		want  error
	}{
		"other app (audience)":    {g.sign(t, nil, with("aud", "999-other.apps.googleusercontent.com")), errTokenAudience},
		"not Google (issuer)":     {g.sign(t, nil, with("iss", "https://evil.example")), errTokenIssuer},
		"expired":                 {g.sign(t, nil, with("exp", testNow.Add(-10*time.Minute).Unix())), errTokenExpired},
		"issued in the future":    {g.sign(t, nil, with("iat", testNow.Add(time.Hour).Unix())), errTokenExpired},
		"email not verified":      {g.sign(t, nil, with("email_verified", false)), errTokenEmail},
		"signed by someone else":  {forged.sign(t, nil, validClaims()), errTokenSig},
		"alg none":                {g.sign(t, map[string]any{"alg": "none", "kid": g.kid}, validClaims()), errTokenAlg},
		"HS256 (key confusion)":   {g.sign(t, map[string]any{"alg": "HS256", "kid": g.kid}, validClaims()), errTokenAlg},
		"unknown key id":          {g.sign(t, map[string]any{"alg": "RS256", "kid": "nope"}, validClaims()), errTokenKey},
		"not a JWT":               {"hello", errTokenFormat},
		"claims edited after sig": {tamper(g.sign(t, nil, validClaims())), errTokenSig},
	}
	for name, tc := range cases {
		if _, err := g.verifier().Verify(context.Background(), tc.token); err != tc.want {
			t.Errorf("%s: got %v, want %v", name, err, tc.want)
		}
	}
}

// tamper swaps the payload for one with another sub, keeping the signature.
func tamper(tok string) string {
	p := strings.Split(tok, ".")
	c := validClaims()
	c["sub"] = "attacker"
	b, _ := json.Marshal(c)
	return p[0] + "." + base64.RawURLEncoding.EncodeToString(b) + "." + p[2]
}

func TestKeysAreCachedNotFetchedEveryTime(t *testing.T) {
	g := newFakeGoogle(t)
	v := g.verifier()
	for i := 0; i < 5; i++ {
		if _, err := v.Verify(context.Background(), g.sign(t, nil, validClaims())); err != nil {
			t.Fatal(err)
		}
	}
	// junk kids must not make us fetch again within a minute
	for i := 0; i < 5; i++ {
		v.Verify(context.Background(), g.sign(t, map[string]any{"alg": "RS256", "kid": "junk"}, validClaims()))
	}
	if n := g.fetches.Load(); n != 1 {
		t.Fatalf("fetched Google keys %d times, want 1", n)
	}
}

func TestMaxAge(t *testing.T) {
	for in, want := range map[string]time.Duration{
		"public, max-age=19995, must-revalidate": 19995 * time.Second,
		"":                                       time.Hour,
		"max-age=999999":                         24 * time.Hour,
	} {
		if got := maxAge(in); got != want {
			t.Errorf("%q: %v, want %v", in, got, want)
		}
	}
}
