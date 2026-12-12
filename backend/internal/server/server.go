package server

import (
	"crypto/subtle"
	"encoding/json"
	"log"
	"net/http"
	"strings"
	"time"

	"github.com/scamshield/backend/internal/applink"
	"github.com/scamshield/backend/internal/detect"
)

type Server struct {
	router *Router
	fb     detect.Fallback

	// Subscription notifications (optional; see WithSubscriptions).
	guard    *Guard
	subs     *Subscribers
	appID    string
	password string

	lessons []Lesson // Scam Simulator (optional; see WithLessons)

	reports *Reports // scam-number reports (optional; see WithReports)

	// Sign in with Google (optional; see WithGoogleAccounts)
	googleAuth tokenVerifier
	accounts   AccountStore

	relaySecret string // see WithRelaySecret (security.go)
}

func New(router *Router, fb detect.Fallback) *Server { return &Server{router: router, fb: fb} }

// WithSubscriptions lets /subscription/notify keep subs in sync. AppLink sends
// our applicationId and password in the body; if appID/password are set, a
// notification that doesn't match them is ignored.
func (s *Server) WithSubscriptions(subs *Subscribers, appID, password string) *Server {
	s.subs, s.appID, s.password = subs, appID, password
	return s
}

// WithGuard enables the app-facing /family endpoints.
func (s *Server) WithGuard(g *Guard) *Server { s.guard = g; return s }

// WithReports enables POST /report and GET /lookup for the app.
func (s *Server) WithReports(r *Reports) *Server { s.reports = r; return s }

func (s *Server) Handler() http.Handler {
	// Per-IP limits (security.go). Checks can call a paid LLM; Family Guard
	// codes must not be guessable by brute force.
	checks := newLimiter(60, time.Minute)
	reads := newLimiter(120, time.Minute)
	pairing := newLimiter(10, 15*time.Minute)
	reporting := newLimiter(30, time.Hour)
	signIn := newLimiter(30, 15*time.Minute)

	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, r *http.Request) { w.Write([]byte("ok")) })
	mux.HandleFunc("POST /scan/check", limited(checks, "scan/check", s.scanCheck))
	mux.HandleFunc("POST /link/check", limited(checks, "link/check", s.linkCheck))
	mux.HandleFunc("GET /lessons", limited(reads, "lessons", s.lessonsList))
	mux.HandleFunc("GET /family/status", limited(reads, "family/status", s.familyStatus))
	mux.HandleFunc("POST /family/pair", limited(pairing, "family/pair", s.familyPair))
	mux.HandleFunc("POST /report", limited(reporting, "report", s.reportNumber))
	mux.HandleFunc("GET /lookup", limited(reads, "lookup", s.lookupNumber))
	mux.HandleFunc("POST /auth/google", limited(signIn, "auth/google", s.authGoogle))
	mux.HandleFunc("POST /auth/google/delete", limited(signIn, "auth/google/delete", s.authGoogleDelete))
	// AppLink webhooks: only through our Vercel relay when RELAY_SECRET is set.
	mux.HandleFunc("POST /sms/receive", s.relayOnly(s.smsReceive))
	mux.HandleFunc("POST /ussd/receive", s.relayOnly(s.ussdReceive))
	mux.HandleFunc("POST /subscription/notify", s.relayOnly(s.subscriptionNotify))
	mux.HandleFunc("POST /sms/report", s.relayOnly(s.ack))
	mux.HandleFunc("POST /caas/notify", s.relayOnly(s.ack))
	mux.HandleFunc("GET /{$}", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, map[string]any{"service": "ScamShield backend", "status": "ok",
			"endpoints": []string{"GET /healthz", "POST /scan/check", "POST /link/check", "GET /lessons", "POST /sms/receive"}})
	})
	// The Flutter app prefixes calls with /api/v1.
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		// CORS so the Flutter web build (another port) can call us.
		w.Header().Set("Access-Control-Allow-Origin", "*")
		if h := r.Header.Get("Access-Control-Request-Headers"); h != "" {
			w.Header().Set("Access-Control-Allow-Headers", h) // the app sends X-App-Flavor, Accept-Language, ...
		}
		w.Header().Set("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
		if r.Method == http.MethodOptions {
			w.WriteHeader(http.StatusNoContent)
			return
		}
		if strings.HasPrefix(r.URL.Path, "/api/v1/") {
			http.StripPrefix("/api/v1", mux).ServeHTTP(w, r)
			return
		}
		mux.ServeHTTP(w, r)
	})
}

// scanCheck is what the Flutter app calls.
func (s *Server) scanCheck(w http.ResponseWriter, r *http.Request) {
	var in struct {
		Message string `json:"message"`
		Sender  string `json:"sender"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 1<<16)).Decode(&in); err != nil || in.Message == "" {
		http.Error(w, "message required", http.StatusBadRequest)
		return
	}
	writeJSON(w, detect.AnalyzeWithFallback(r.Context(), s.fb, in.Message, in.Sender))
}

// smsReceive is the AppLink MO webhook. AppLink checks statusCode in the body
// (not just HTTP 200), so we answer S1000 once accepted and work asynchronously.
func (s *Server) smsReceive(w http.ResponseWriter, r *http.Request) {
	var in applink.Inbound
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 1<<16)).Decode(&in); err != nil {
		writeJSON(w, map[string]string{"statusCode": "E1312", "statusDetail": "bad request"})
		return
	}
	// AppLink puts our applicationId in every MO; drop anything else.
	if s.appID != "" && in.ApplicationID != "" && in.ApplicationID != s.appID {
		log.Printf("sms/receive: ignored (applicationId mismatch)")
		writeJSON(w, map[string]string{"statusCode": "S1000", "statusDetail": "Success"})
		return
	}
	// Key users by the raw sourceAddress: with number masking ON it is not a
	// phone number, and converting it (as before) silently dropped every message.
	if from := strings.TrimSpace(in.SourceAddress); from != "" {
		s.router.Route(from, in.Message)
	}
	writeJSON(w, map[string]string{"statusCode": "S1000", "statusDetail": "Success"})
}

// subscriptionNotify is called by AppLink when a subscription changes
// (e.g. "unreg scam", renewal, payment failure). The body contains our app
// password, so it is never logged.
func (s *Server) subscriptionNotify(w http.ResponseWriter, r *http.Request) {
	var in struct {
		ApplicationID      string `json:"applicationId"`
		Password           string `json:"password"`
		SubscriberID       string `json:"subscriberId"`
		Status             string `json:"status"`
		SubscriptionStatus string `json:"subscriptionStatus"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 1<<16)).Decode(&in); err != nil {
		writeJSON(w, map[string]string{"statusCode": "E1312", "statusDetail": "bad request"})
		return
	}
	status := in.Status
	if status == "" {
		status = in.SubscriptionStatus
	}
	user := strings.TrimSpace(in.SubscriberID)

	switch {
	case s.subs == nil || user == "":
		// nothing to update
	case !s.trusted(in.ApplicationID, in.Password):
		log.Printf("subscription/notify: ignored (applicationId/password mismatch)")
	case applink.Active(status):
		s.subs.Add(user)
		log.Printf("subscription/notify: active (%s)", strings.ToUpper(status))
	default:
		// UNREGISTERED, BLOCKED, TEMPORARY_BLOCKED, ...: paid extras off.
		s.subs.Remove(user)
		log.Printf("subscription/notify: inactive (%s)", strings.ToUpper(status))
	}
	writeJSON(w, map[string]string{"statusCode": "S1000", "statusDetail": "Success"})
}

func (s *Server) trusted(appID, password string) bool {
	if s.appID != "" && appID != s.appID {
		return false
	}
	if s.password != "" && subtle.ConstantTimeCompare([]byte(password), []byte(s.password)) != 1 {
		return false
	}
	return true
}

// ack answers AppLink callbacks we don't act on yet (delivery reports, CaaS).
func (s *Server) ack(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, map[string]string{"statusCode": "S1000", "statusDetail": "Success"})
}

// ussdReceive is a placeholder: USSD is blocked until AppLink assigns a keyword.
func (s *Server) ussdReceive(w http.ResponseWriter, r *http.Request) {
	writeJSON(w, map[string]string{"statusCode": "S1000", "statusDetail": "Success"})
}

func writeJSON(w http.ResponseWriter, v any) {
	w.Header().Set("Content-Type", "application/json")
	json.NewEncoder(w).Encode(v)
}

// linkCheck inspects one link (official list, lookalike, shortener, IP, .apk).
func (s *Server) linkCheck(w http.ResponseWriter, r *http.Request) {
	var in struct {
		URL string `json:"url"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 1<<12)).Decode(&in); err != nil || in.URL == "" {
		http.Error(w, "url required", http.StatusBadRequest)
		return
	}
	writeJSON(w, detect.CheckLink(in.URL))
}

// reportNumber: the app reports a scam number. The reporter is the app
// install (X-Device-Id), so one install counts once per number.
func (s *Server) reportNumber(w http.ResponseWriter, r *http.Request) {
	var in struct {
		Number string `json:"number"`
	}
	if s.reports == nil {
		http.Error(w, "reports off", http.StatusServiceUnavailable)
		return
	}
	if err := json.NewDecoder(http.MaxBytesReader(w, r.Body, 1<<10)).Decode(&in); err != nil {
		http.Error(w, "number required", http.StatusBadRequest)
		return
	}
	if strings.TrimSpace(r.Header.Get("X-Device-Id")) == "" {
		http.Error(w, "X-Device-Id required", http.StatusBadRequest)
		return
	}
	count, err := s.reports.Report(in.Number, deviceID(r))
	if err != nil {
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusBadRequest)
		json.NewEncoder(w).Encode(map[string]string{"error": err.Error()})
		return
	}
	shown := 0
	if count >= WarnAt {
		shown = count
	}
	writeJSON(w, map[string]any{"reported": true, "reports": shown, "warn_at": WarnAt})
}

// lookupNumber: "reports" is the number of different people who reported it
// in the last 30 days, or 0 below the threshold.
func (s *Server) lookupNumber(w http.ResponseWriter, r *http.Request) {
	if s.reports == nil {
		http.Error(w, "reports off", http.StatusServiceUnavailable)
		return
	}
	n := NormalizeNumber(r.URL.Query().Get("number"))
	if n == "" {
		writeJSON(w, map[string]any{"valid": false, "reports": 0})
		return
	}
	writeJSON(w, map[string]any{"valid": true, "number": n, "reports": s.reports.Lookup(n), "warn_at": WarnAt})
}