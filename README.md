<p align="center">
  <img src="app/assets/icon/icon.png" width="110" alt="ScamShield BD logo">
</p>

<h1 align="center">ScamShield BD</h1>

<p align="center">
  <b>Not sure if a message is a scam? Send it to 21213 and get an answer in seconds.</b><br>
  Built first for older people, and for the sons and daughters who look after them.<br>
  Team Buildship · Islamic University of Technology · Banglalink AppLink AppQuest 2.0
</p>

<p align="center">
  <img src="docs/images/story.jpg" width="720" alt="Rahima, 68, checks a message on her phone">
</p>

**Track:** Theme 4, Frontier Technologies & Resilient Systems · Category 12, Cybersecurity, Digital Identity & Privacy · SDG 9, 16

## Try it

| | |
|---|---|
| **SMS** (any Banglalink phone) | Send `scam help` to **21213** |
| **Android app** | [Download the APK](https://github.com/NoshinSyaraPromitee/ScamShield-Applink/releases/latest) · on the login screen tap **Demo: older user (65)** or **Demo: younger user (25)**, no sign-up needed |

## What it does

<table>
  <tr>
    <td align="center"><img src="docs/images/home.jpg" width="170"><br>Home</td>
    <td align="center"><img src="docs/images/home-60plus.jpg" width="170"><br>60+ look: big, clear text</td>
    <td align="center"><img src="docs/images/message-result.jpg" width="170"><br>Message check</td>
    <td align="center"><img src="docs/images/sms-help.jpg" width="170"><br>Live SMS on 21213</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/before-you-pay.jpg" width="170"><br>Before You Pay</td>
    <td align="center"><img src="docs/images/family-guard.jpg" width="170"><br>Family Guard</td>
    <td align="center"><img src="docs/images/practice.jpg" width="170"><br>Practice scams</td>
    <td align="center"><img src="docs/images/scammed.jpg" width="170"><br>I've been scammed</td>
  </tr>
</table>

- **Check a message or call:** the answer, the reason and the safe next step. It never says "100% safe".
- **Family Guard:** when a parent checks a dangerous message, their son or daughter gets an SMS: "Call her now". The message itself is never shared.
- **60+ mode:** a big-text, high-contrast look, picked automatically from the birth date.
- **Before You Pay:** a few quick questions before you send money.
- **Number reports:** a number is flagged only after 3 different people report it. Reports expire after 30 days.
- **After a scam:** the right helplines, a ready incident report, and the nearest police station.
- **Practice:** 30 safe example scams in English and Bangla.

## SMS commands (21213)

| Send | You get |
|---|---|
| `scam <message>` | Is it a scam, and why (one SMS) |
| `scam help` | Step-by-step help after a scam, with helplines |
| `scam report 01XXXXXXXXX` | Report a scam number |
| `scam number 01XXXXXXXXX` | Has this number been reported? |
| `scam join` → `scam <OTP>` | Subscribe (Tk 30/month + tax) |
| `scam guard` / `scam guard <code>` / `scam guard stop` | Family Guard pairing |
| `STOP scam` | Unsubscribe (handled by AppLink) |

## AppLink APIs

| API | Use | Status |
|---|---|---|
| SMS | Receive checks on 21213, send answers and alerts | Live |
| Subscription | Tk 30/month + tax (Tk 41.70) | Live |
| OTP | Confirms `scam join` | Built |
| CaaS | Tk 5 incident report | Roadmap |
| USSD | Not used: AppLink no longer assigns USSD keywords | Dropped |

## How it works

```
Phone --SMS "scam ..."--> AppLink 21213
      --> Vercel relay (callbacks/): answers S1000 at once, forwards with a secret header
      --> Go backend (backend/): scam rules, reports, Family Guard, OTP, subscription
      --> AppLink /sms/send --> answer SMS back to the phone

Flutter app (app/) --REST /api/v1--> Go backend --> Supabase Postgres
```

| Folder | What it is |
|---|---|
| `app/` | Flutter Android app (Bangla + English, two looks, Kotlin call warning) |
| `backend/` | Go server: SMS router, scam rules, reports, Family Guard, rate limits |
| `callbacks/` | Vercel functions AppLink calls; they reply `S1000` and relay to the backend |
| `content/` | Help tree and the 30 practice lessons (copied into `app/assets/data/`) |
| `docs/` | `detection.md` (how scam checks work), `google-sign-in.md` |

## Results

Rules only, on 200 labelled messages (100 scam, 100 real). The rules were developed on a separate 72-message set.

| Language | Precision | Recall |
|---|---|---|
| Banglish | 0.82 | 0.78 |
| Bangla | 0.70 | 0.82 |
| English | 0.84 | 0.72 |
| **All** | **0.79** | **0.77** |

Precision: when we warn, how often it really is a scam. Recall: how many scams we catch.

## Run it yourself

**Backend** (Go):

```powershell
cd backend
go test ./...
go run ./cmd/evaluate testdata/test_set.csv
powershell -ExecutionPolicy Bypass -File .\run-live.ps1   # live AppLink; asks for the API key
```

In a second window: `ngrok http --url=<your-ngrok-domain> 8080`

Settings go in `backend/.env` (never commit it): `DATABASE_URL`, `REPORT_SALT`, `RELAY_SECRET`, `GOOGLE_WEB_CLIENT_ID`, optional `ANTHROPIC_API_KEY`. SQL for Supabase is in `backend/sql/`.

**App** (Flutter):

```powershell
cd app
flutter pub get
flutter build apk --release --flavor production -t lib/main_staging.dart `
  --dart-define=LIVE_SCAN=true --dart-define=LIVE_GUARD=true `
  --dart-define=API_URL=https://<your-backend>/api/v1
```

## Security and privacy

- AppLink callbacks are accepted only through the relay (shared secret).
- Rate limits on every app request.
- Messages are not stored. Family alerts never include the message.
- Reported numbers are stored as salted hashes. Reports never include a name.
- The optional AI second opinion never sees numbers or links, and can only raise a warning, never lower one.
- No secrets in the app or in git.

## Team Buildship

- **Noshin Syara Promitee** (lead): app and design, SMS help, number reports, security
- **Tasnia Rahman Maha**: OTP sign-up, subscription, Google sign-in, test set
- **Zannatul Ferdous Maliha**: Go backend, scam rules, evaluation

## Declarations

- **Prior work:** the Flutter scaffold and tooling were reused from our earlier PlantPal project. All ScamShield features are new for this competition.
- **AI use:** Claude (Anthropic) helped write code, content and documentation. The team reviewed all of it.
- **Third-party services:** Banglalink AppLink, Vercel, Supabase, ngrok.
- **Test data:** real messages have names and numbers removed. Practice lessons use fictional brands.
