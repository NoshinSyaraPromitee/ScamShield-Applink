package server

import (
	"encoding/json"
	"fmt"
	"net/http"
	"os"
	"strings"
)

// Lesson is one Scam Simulator message (content/lessons.json).
type Lesson struct {
	ID      string   `json:"id"`
	Sender  string   `json:"sender"`
	Body    string   `json:"body"`
	IsScam  bool     `json:"isScam"`
	SignsEn []string `json:"signsEn"`
	SignsBn []string `json:"signsBn"`
}

type lessonFile struct {
	PracticePrefix string   `json:"practicePrefix"`
	Lessons        []Lesson `json:"lessons"`
}

// LoadLessons reads the Scam Simulator lessons. The same file is copied into
// the app (app/assets/data/lessons.json) so the app works offline too.
func LoadLessons(path string) ([]Lesson, error) {
	raw, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	var f lessonFile
	if err := json.Unmarshal(raw, &f); err != nil {
		return nil, fmt.Errorf("lessons: %w", err)
	}
	if len(f.Lessons) == 0 {
		return nil, fmt.Errorf("lessons: %s has no lessons", path)
	}
	for _, l := range f.Lessons {
		if !strings.HasPrefix(l.Body, f.PracticePrefix) {
			return nil, fmt.Errorf("lessons: %s does not start with the practice prefix", l.ID)
		}
	}
	return f.Lessons, nil
}

// WithLessons enables GET /lessons for the Flutter app.
func (s *Server) WithLessons(l []Lesson) *Server { s.lessons = l; return s }

func (s *Server) lessonsList(w http.ResponseWriter, r *http.Request) {
	if len(s.lessons) == 0 {
		http.Error(w, "lessons not loaded", http.StatusServiceUnavailable)
		return
	}
	writeJSON(w, s.lessons)
}
