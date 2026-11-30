package server

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"regexp"
	"testing"
)

const lessonsPath = "../../../content/lessons.json"

func loadTestLessons(t *testing.T) []Lesson {
	t.Helper()
	l, err := LoadLessons(lessonsPath)
	if err != nil {
		t.Fatal(err)
	}
	return l
}

// The rules from task 24: 30 labelled messages, fictional brands, no working
// links, a practice prefix, about 40% real messages, signs in both languages.
func TestLessonsFollowTheContentRules(t *testing.T) {
	lessons := loadTestLessons(t)
	if len(lessons) != 30 {
		t.Errorf("want 30 lessons, got %d", len(lessons))
	}

	// Whole words only ("robibar" is Sunday). "pathao" is left out on purpose:
	// it is a real company but also everyday Banglish for "send".
	realBrands := regexp.MustCompile(`(?i)\b(bkash|nagad|rocket|upay|banglalink|grameenphone|gp|robi|` +
		`teletalk|airtel|dmp|daraz|sonali|dutch-bangla|brac)\b`)
	clickable := regexp.MustCompile(`(?i)https?://|www\.|\b[a-z0-9-]+\.(com|net|org|xyz|top|bd|info|app|site)\b`)
	realNumber := regexp.MustCompile(`01[3-9]\d{8}`) // full numbers could belong to real people

	ids := map[string]bool{}
	scams := 0
	for _, l := range lessons {
		if ids[l.ID] {
			t.Errorf("duplicate id %s", l.ID)
		}
		ids[l.ID] = true
		if l.IsScam {
			scams++
		}
		if b := realBrands.FindString(l.Sender + " " + l.Body); b != "" {
			t.Errorf("%s mentions a real brand %q; use a fictional one", l.ID, b)
		}
		if clickable.MatchString(l.Body) {
			t.Errorf("%s has a clickable link; defang it like name[.]xyz", l.ID)
		}
		if realNumber.MatchString(l.Sender + l.Body) {
			t.Errorf("%s has a full phone number; mask it like 01XXXXXXX45", l.ID)
		}
		if len(l.SignsEn) < 2 || len(l.SignsEn) != len(l.SignsBn) {
			t.Errorf("%s needs at least 2 signs, same count in English and Bangla", l.ID)
		}
	}
	if legit := len(lessons) - scams; legit*100/len(lessons) < 35 || legit*100/len(lessons) > 45 {
		t.Errorf("about 40%% should be real messages, got %d of %d", legit, len(lessons))
	}
}

// The app ships its own copy for offline use; it must never drift from content/.
func TestAppLessonsCopyMatches(t *testing.T) {
	src, err1 := os.ReadFile(lessonsPath)
	app, err2 := os.ReadFile("../../../app/assets/data/lessons.json")
	if err1 != nil || err2 != nil {
		t.Fatal(err1, err2)
	}
	if !bytes.Equal(src, app) {
		t.Fatal("app/assets/data/lessons.json differs from content/lessons.json: copy it again")
	}
}

func TestLessonsEndpoint(t *testing.T) {
	r, _, _ := newRouter(t)
	srv := New(r, nil).WithLessons(loadTestLessons(t))
	for _, path := range []string{"/lessons", "/api/v1/lessons"} {
		rec := httptest.NewRecorder()
		srv.Handler().ServeHTTP(rec, httptest.NewRequest(http.MethodGet, path, nil))
		var got []Lesson
		if err := json.Unmarshal(rec.Body.Bytes(), &got); err != nil || len(got) != 30 {
			t.Fatalf("%s: got %d lessons, err %v", path, len(got), err)
		}
	}
}

func TestLessonsEndpointWithoutFile(t *testing.T) {
	r, _, _ := newRouter(t)
	rec := httptest.NewRecorder()
	New(r, nil).Handler().ServeHTTP(rec, httptest.NewRequest(http.MethodGet, "/lessons", nil))
	if rec.Code != http.StatusServiceUnavailable {
		t.Fatalf("want 503 when lessons are not loaded, got %d", rec.Code)
	}
}
