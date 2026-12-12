package main

import (
	"bufio"
	"context"
	"log"
	"net/http"
	"os"
	"strings"
	"time"

	"github.com/scamshield/backend/internal/applink"
	"github.com/scamshield/backend/internal/detect"
	"github.com/scamshield/backend/internal/server"
	"github.com/scamshield/backend/internal/store"
)

func main() {
	loadDotEnv(".env") // DATABASE_URL etc. from backend/.env (git-ignored)

	client := applink.New(applink.Config{
		SMSURL:          env("APPLINK_SMS_URL", "http://localhost:7000/sms/send"),
		AppID:           os.Getenv("APPLINK_APP_ID"),
		Password:        os.Getenv("APPLINK_PASSWORD"),
		OTPRequestURL:   os.Getenv("APPLINK_OTP_REQUEST_URL"),
		OTPVerifyURL:    os.Getenv("APPLINK_OTP_VERIFY_URL"),
		SubscriptionURL: os.Getenv("APPLINK_SUBSCRIPTION_SEND_URL"),
		ChargingInfoURL: os.Getenv("APPLINK_SUBSCRIPTION_CHARGING_INFO_URL"),
	})
	// Failed SMS are retried with backoff instead of being lost.
	sender := server.NewRetrySender(client)

	// Optional LLM second opinion on borderline messages (redacted text only).
	var fb detect.Fallback
	if key := os.Getenv("ANTHROPIC_API_KEY"); key != "" {
		fb = detect.NewLLMFallback(key)
		log.Println("llm: second opinion ON (redacted text only)")
	}

	fwd := server.NewForwarder(sender, fb)
	signup := server.NewSignup(client, client)
	router := server.NewRouter(sender, fwd, signup)

	if help, err := server.LoadHelp(env("HELP_TREE", "../content/emergency_tree_sms.json"), sender); err != nil {
		log.Printf("help: %v (using short placeholder reply)", err)
	} else {
		router.WithHelp(help)
	}

	// Family Guard: the child (guardian) must have the paid plan.
	// GUARD_REQUIRE_SUB=false skips that check for a demo before billing is live.
	subs := server.NewSubscribers()
	signup.OnActive = subs.Add
	isSub := subs.Has
	if os.Getenv("GUARD_REQUIRE_SUB") == "false" {
		isSub = nil
		log.Println("guard: plan check OFF (demo mode)")
	}
	guard := server.NewGuard(sender, isSub)
	guard.DemoCode = os.Getenv("GUARD_DEMO_CODE")
	if guard.DemoCode != "" {
		log.Println("guard: DEMO code enabled")
	}
	fwd.OnHighRisk = guard.Alert
	router.WithGuard(guard)

	// Scam-number reports ("scam report 01X...", app Report button). Only
	// salted hashes are kept; set REPORT_SALT in backend/.env.
	salt := os.Getenv("REPORT_SALT")
	if salt == "" {
		salt = "scamshield-dev-salt"
		log.Println("reports: REPORT_SALT not set; using a dev salt")
	}
	reports := server.NewReports(salt)
	router.WithReports(reports)

	// Optional database (Supabase/Postgres): subscribers and Family Guard
	// pairings survive restarts. Without DATABASE_URL everything stays in memory.
	// Sign in with Google accounts: memory until the database is connected.
	var accounts server.AccountStore = server.NewMemAccounts()
	accountsSaved := false

	if url := os.Getenv("DATABASE_URL"); url != "" {
		ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
		db, err := store.Open(ctx, url)
		switch {
		case err != nil:
			log.Printf("db: could not connect (%v); using memory only", err)
		case subs.Restore(ctx, db) != nil, guard.Restore(ctx, db) != nil:
			log.Printf("db: could not load saved state; using memory only")
		default:
			defer db.Close()
			log.Println("db: connected; subscribers and Family Guard pairings are saved")
			if err := reports.Restore(ctx, db); err != nil {
				log.Printf("db: number reports not loaded (run backend/sql/number_reports.sql in Supabase); reports stay in memory")
			} else {
				log.Println("db: number reports are saved")
			}
			if _, _, err := db.GetAccount(ctx, "startup-check"); err != nil {
				log.Printf("db: app_users not readable (run backend/sql/app_users.sql in Supabase); Google accounts stay in memory")
			} else {
				accounts, accountsSaved = db, true
			}
		}
		cancel()
	} else {
		log.Println("db: DATABASE_URL not set; using memory only")
	}

	srv := server.New(router, fb).WithGuard(guard).WithReports(reports).WithSubscriptions(subs, os.Getenv("APPLINK_APP_ID"), os.Getenv("APPLINK_PASSWORD")).
		WithRelaySecret(os.Getenv("RELAY_SECRET"))

	// Sign in with Google: the same web client ID the app is built with
	// (GOOGLE_WEB_CLIENT_ID). Tokens are verified here against Google's keys.
	if id := os.Getenv("GOOGLE_WEB_CLIENT_ID"); id != "" {
		srv.WithGoogleAccounts(server.NewGoogleVerifier(id), accounts)
		log.Printf("google sign-in: ON (accounts saved in database: %v)", accountsSaved)
	} else {
		log.Println("google sign-in: OFF (GOOGLE_WEB_CLIENT_ID not set)")
	}
	if lessons, err := server.LoadLessons(env("LESSONS_FILE", "../content/lessons.json")); err != nil {
		log.Printf("lessons: %v (GET /lessons answers 503)", err)
	} else {
		srv.WithLessons(lessons)
		log.Printf("lessons: %d Scam Simulator lessons loaded", len(lessons))
	}
	addr := env("ADDR", ":8080")
	log.Println("ScamShield backend listening on", addr)
	log.Fatal(http.ListenAndServe(addr, srv.Handler()))
}

// loadDotEnv sets KEY=VALUE lines from path, without overriding variables that
// are already set. A missing file is fine. Values are never logged.
func loadDotEnv(path string) {
	f, err := os.Open(path)
	if err != nil {
		return
	}
	defer f.Close()
	sc := bufio.NewScanner(f)
	for sc.Scan() {
		line := strings.TrimSpace(sc.Text())
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		k, v, ok := strings.Cut(line, "=")
		if !ok {
			continue
		}
		k, v = strings.TrimSpace(k), strings.Trim(strings.TrimSpace(v), `"'`)
		if os.Getenv(k) == "" {
			os.Setenv(k, v)
		}
	}
}

func env(k, d string) string {
	if v := os.Getenv(k); v != "" {
		return v
	}
	return d
}