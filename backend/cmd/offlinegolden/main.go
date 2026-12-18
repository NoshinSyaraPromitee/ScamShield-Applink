// Command offlinegolden writes the rules engine's answers for every message in
// testdata/ (plus a few edge cases) to the app's test fixtures, so the app's
// offline copy of the rules (mock_scan_analyzer.dart) can be checked against
// the Go code. Run it from backend/ after changing the rules:
//
//	go run ./cmd/offlinegolden
//
// then run `flutter test test/offline_rules_test.dart` in app/.
package main

import (
	"encoding/csv"
	"encoding/json"
	"os"
	"path/filepath"

	"github.com/scamshield/backend/internal/detect"
)

type sample struct {
	Message string        `json:"message"`
	Sender  string        `json:"sender"`
	Want    detect.Result `json:"want"`
}

// Edge cases the CSVs don't cover well.
var extra = [][2]string{
	{"Mail karim@gmail.com for details", ""},
	{"Visit https://www.bkash.com/help.", ""},
	{"Click bit.ly/abc123 now", ""},
	{"Install the update: http://103.21.44.9/bkash-update.apk", ""},
	{"Go to www.nagad-bonus.shop?id=7 today", ""},
	{"Verify at http://xn--bkash-9ya.com/login", ""},
	{"bKash: never share your PIN or OTP with anyone.", "bKash"},
	{"আমি কাল ফিরব, চিন্তা করো না", ""},
	{"আপনার জরিমানার টাকা আজই দিন, না হলে মামলা হবে", "01711000000"},
	{"Your DMP traffic case fine is Tk 1000. Pay at https://dmp.gov.bd", "01320042207"},
	{"Your DMP traffic case fine is Tk 1000. Pay at https://dmp.gov.bd", "+8801711000000"},
	{"Sorry vai, vul kore apnar number e 5000 taka pathiyechi, ferot din", "01811000000"},
	{"", ""},
}

func main() {
	var out []sample
	add := func(msg, sender string) {
		out = append(out, sample{Message: msg, Sender: sender, Want: detect.Analyze(msg, sender)})
	}
	for _, name := range []string{"dev_set.csv", "test_set.csv", "messages.csv"} {
		f, err := os.Open(filepath.Join("testdata", name))
		if err != nil {
			panic(err)
		}
		rows, err := csv.NewReader(f).ReadAll()
		f.Close()
		if err != nil || len(rows) < 2 {
			panic("cannot read " + name)
		}
		col := map[string]int{}
		for i, h := range rows[0] {
			col[h] = i
		}
		for _, r := range rows[1:] {
			sender := ""
			if i, ok := col["sender"]; ok {
				sender = r[i]
			}
			add(r[col["message"]], sender)
		}
	}
	for _, e := range extra {
		add(e[0], e[1])
	}
	b, err := json.MarshalIndent(out, "", "  ")
	if err != nil {
		panic(err)
	}
	dst := filepath.Join("..", "app", "test", "fixtures", "offline_rules_golden.json")
	if err := os.MkdirAll(filepath.Dir(dst), 0o755); err != nil {
		panic(err)
	}
	if err := os.WriteFile(dst, append(b, '\n'), 0o644); err != nil {
		panic(err)
	}
}
