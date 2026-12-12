package server

import (
	"context"
	"crypto"
	"crypto/rsa"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"math/big"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"time"
)

// GoogleJWKSURL is where Google publishes the keys that sign its ID tokens.
const GoogleJWKSURL = "https://www.googleapis.com/oauth2/v3/certs"

// GoogleClaims are the parts of a verified Google ID token we use.
type GoogleClaims struct {
	Sub           string `json:"sub"` // stable Google user ID
	Email         string `json:"email"`
	EmailVerified bool   `json:"email_verified"`
	Name          string `json:"name"`
	Iss           string `json:"iss"`
	Aud           string `json:"aud"`
	Exp           int64  `json:"exp"`
	Iat           int64  `json:"iat"`
}

var (
	errTokenFormat   = errors.New("not a JWT")
	errTokenAlg      = errors.New("unexpected signing algorithm")
	errTokenKey      = errors.New("unknown signing key")
	errTokenSig      = errors.New("bad signature")
	errTokenIssuer   = errors.New("not issued by Google")
	errTokenAudience = errors.New("token is for another app")
	errTokenExpired  = errors.New("token expired")
	errTokenEmail    = errors.New("email not verified")
)

// GoogleVerifier checks Google ID tokens ourselves (no extra library):
// RS256 signature against Google's published keys, issuer, audience = our
// web client ID, expiry, and a verified email. The app's word is never
// trusted for who the user is.
type GoogleVerifier struct {
	ClientID string
	JWKSURL  string
	HTTP     *http.Client

	mu        sync.Mutex
	keys      map[string]*rsa.PublicKey
	expires   time.Time // when the cached keys must be fetched again
	lastFetch time.Time
	now       func() time.Time
}

func NewGoogleVerifier(clientID string) *GoogleVerifier {
	return &GoogleVerifier{ClientID: clientID, JWKSURL: GoogleJWKSURL,
		HTTP: &http.Client{Timeout: 10 * time.Second}, now: time.Now}
}

const clockSkew = 2 * time.Minute

// Verify returns the claims of a valid token, or an error saying why not.
func (v *GoogleVerifier) Verify(ctx context.Context, token string) (GoogleClaims, error) {
	var c GoogleClaims
	parts := strings.Split(token, ".")
	if len(parts) != 3 {
		return c, errTokenFormat
	}
	var hdr struct {
		Alg string `json:"alg"`
		Kid string `json:"kid"`
	}
	if err := decodeSegment(parts[0], &hdr); err != nil {
		return c, errTokenFormat
	}
	if hdr.Alg != "RS256" {
		return c, errTokenAlg
	}
	sig, err := base64.RawURLEncoding.DecodeString(parts[2])
	if err != nil {
		return c, errTokenFormat
	}
	key, err := v.key(ctx, hdr.Kid)
	if err != nil {
		return c, err
	}
	sum := sha256.Sum256([]byte(parts[0] + "." + parts[1]))
	if rsa.VerifyPKCS1v15(key, crypto.SHA256, sum[:], sig) != nil {
		return c, errTokenSig
	}
	if err := decodeSegment(parts[1], &c); err != nil {
		return c, errTokenFormat
	}
	now := v.now()
	switch {
	case c.Iss != "accounts.google.com" && c.Iss != "https://accounts.google.com":
		return c, errTokenIssuer
	case v.ClientID == "" || c.Aud != v.ClientID:
		return c, errTokenAudience
	case now.After(time.Unix(c.Exp, 0).Add(clockSkew)), time.Unix(c.Iat, 0).After(now.Add(clockSkew)):
		return c, errTokenExpired
	case !c.EmailVerified || c.Sub == "":
		return c, errTokenEmail
	}
	return c, nil
}

func decodeSegment(seg string, v any) error {
	b, err := base64.RawURLEncoding.DecodeString(seg)
	if err != nil {
		return err
	}
	return json.Unmarshal(b, v)
}

// key returns Google's public key kid, fetching the key set when the cache
// has expired or the kid is new (Google rotates keys). A new kid triggers at
// most one fetch per minute, so junk tokens can't make us hammer Google.
func (v *GoogleVerifier) key(ctx context.Context, kid string) (*rsa.PublicKey, error) {
	v.mu.Lock()
	defer v.mu.Unlock()
	now := v.now()
	k, ok := v.keys[kid]
	if ok && now.Before(v.expires) {
		return k, nil
	}
	if !ok && now.Sub(v.lastFetch) < time.Minute && now.Before(v.expires) {
		return nil, errTokenKey
	}
	keys, maxAge, err := v.fetch(ctx)
	v.lastFetch = now
	if err != nil {
		if ok { // keep using a cached key if Google is briefly unreachable
			return k, nil
		}
		return nil, fmt.Errorf("google keys: %w", err)
	}
	v.keys, v.expires = keys, now.Add(maxAge)
	if k, ok = keys[kid]; !ok {
		return nil, errTokenKey
	}
	return k, nil
}

func (v *GoogleVerifier) fetch(ctx context.Context) (map[string]*rsa.PublicKey, time.Duration, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, v.JWKSURL, nil)
	if err != nil {
		return nil, 0, err
	}
	resp, err := v.HTTP.Do(req)
	if err != nil {
		return nil, 0, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return nil, 0, fmt.Errorf("status %d", resp.StatusCode)
	}
	var set struct {
		Keys []struct {
			Kid string `json:"kid"`
			Kty string `json:"kty"`
			N   string `json:"n"`
			E   string `json:"e"`
		} `json:"keys"`
	}
	if err := json.NewDecoder(io.LimitReader(resp.Body, 1<<16)).Decode(&set); err != nil {
		return nil, 0, err
	}
	keys := map[string]*rsa.PublicKey{}
	for _, k := range set.Keys {
		if k.Kty != "RSA" {
			continue
		}
		n, err1 := base64.RawURLEncoding.DecodeString(k.N)
		e, err2 := base64.RawURLEncoding.DecodeString(k.E)
		if err1 != nil || err2 != nil || len(e) == 0 || len(e) > 4 {
			continue
		}
		keys[k.Kid] = &rsa.PublicKey{N: new(big.Int).SetBytes(n), E: int(new(big.Int).SetBytes(e).Int64())}
	}
	if len(keys) == 0 {
		return nil, 0, errors.New("no RSA keys")
	}
	return keys, maxAge(resp.Header.Get("Cache-Control")), nil
}

// maxAge reads "max-age=N" from Cache-Control; 1 hour if missing, capped at
// 24 hours.
func maxAge(cc string) time.Duration {
	for _, part := range strings.Split(cc, ",") {
		if v, ok := strings.CutPrefix(strings.TrimSpace(part), "max-age="); ok {
			if s, err := strconv.Atoi(v); err == nil && s > 0 {
				return min(time.Duration(s)*time.Second, 24*time.Hour)
			}
		}
	}
	return time.Hour
}
