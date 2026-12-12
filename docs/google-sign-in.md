# Sign in with Google (task row 78)

Google sign-in is an extra way to make an app account, next to mobile
number + password. Google accounts are kept on our backend (Supabase), so
they work on a new phone too. It does not replace AppLink OTP: the paid plan
still starts with `scam join` and the OTP.

How it works:

1. The app gets a signed ID token from Google.
2. It sends the token to `POST /auth/google`. The Go backend checks it
   itself: signature against Google's public keys, issuer, audience (our web
   client ID), expiry, verified email. The app's word is never trusted.
3. Known account: the backend returns the birth date, the app signs in.
   New account: the app asks for the birth date and sends it once.
4. Backend not reachable (offline, mock mode): the account is kept on the
   phone and the birth date is sent at the next sign-in.

## What is stored

| Where | What |
|---|---|
| This phone (SharedPreferences `auth.users`) | Google user ID, name, email, date of birth |
| Our backend / Supabase (`app_users`) | SHA-256 hash of the Google user ID, date of birth, created / last seen |
| Nowhere | The Google ID token (sent once per sign-in, checked, never stored), email and name on the server |

`POST /auth/google/delete {"id_token": ...}` deletes the server record (the
token proves it is the owner). There is no delete button in the app yet.

No Google scopes are requested (no contacts, no Drive), only the basic
sign-in. Logging out also signs out of Google in the app, so the account
chooser shows again next time.

## Google logo on the Android button

Google's branding guidelines ask for the official "G" logo on custom sign-in
buttons. Download the logo from Google's *Sign in with Google branding
guidelines* page, save it as `app/assets/images/google_g.png` (square PNG),
and rebuild. Without it the button shows a neutral account icon. The web
button is drawn by Google and already has the logo.

## Without setup

If the app is built without `GOOGLE_WEB_CLIENT_ID`, the Google button is not
shown at all. If the backend has no `GOOGLE_WEB_CLIENT_ID`, `/auth/google`
answers 503 and the app keeps Google accounts on the phone only. Phone
sign-up works as before either way.

## Backend setup

1. Supabase → SQL Editor → New query → paste `backend/sql/app_users.sql` → Run.
2. `backend/.env`: `GOOGLE_WEB_CLIENT_ID=<web client ID>` (the same value the
   app is built with; it is not a secret).
3. Start the backend. The log should say
   `google sign-in: ON (accounts saved in database: true)`.
   `false` means the table is missing (step 1): accounts then live in memory
   and are lost at restart.
4. The backend fetches Google's keys from `www.googleapis.com`, so the laptop
   running it needs internet.

## One-time setup in Google Cloud (about 15 minutes)

All in one Google Cloud project, at console.cloud.google.com → APIs & Services.

1. **OAuth consent screen** (Google Auth Platform → Branding / Audience):
   app name *ScamShield BD*, support email, user type **External**.
   While the app is in **Testing**, only the test users you add can sign in,
   so add each teammate's and each judge demo Gmail address as a test user.
2. **Credentials → Create credentials → OAuth client ID → Web application.**
   Name it *ScamShield web*. Under **Authorized JavaScript origins** add
   `http://localhost` and `http://localhost:7357`.
   Copy the client ID (`…apps.googleusercontent.com`). This is
   `GOOGLE_WEB_CLIENT_ID`, used by **both** web and Android. A client ID is not
   a secret, but there is no client secret involved; don't create or share one.
3. **Credentials → Create credentials → OAuth client ID → Android**, once per
   package name and per laptop that builds the APK:
   - package name: `com.scamshieldbd.scamshield`
     (and `com.scamshieldbd.scamshield.staging` if you build the staging flavor)
   - SHA-1: from the laptop that builds the APK. Release builds are signed
     with the debug key for now, so it is the debug key's SHA-1:

     ```powershell
     keytool -list -v -alias androiddebugkey -storepass android -keypass android -keystore $env:USERPROFILE\.android\debug.keystore
     ```

     Copy the `SHA1:` line. Each teammate's laptop has a different one, so
     add one Android client per laptop that builds the demo APK.

   The Android client ID is **not** put in the app; Google matches it by
   package name + SHA-1.

## Run / build

Web (must be on port 7357 or another origin added in step 2):

```powershell
flutter run -d chrome -t lib/main_web.dart --web-hostname localhost --web-port 7357 `
  --dart-define=MOCK_API=true --dart-define=GOOGLE_WEB_CLIENT_ID=<web client ID>
```

APK (add the same define to the build command you already use). To use the
real backend accounts, also pass `LIVE_ACCOUNTS=true` (or `LIVE_SCAN=true`,
which turns it on too) and `API_URL`:

```powershell
flutter build apk --dart-define=GOOGLE_WEB_CLIENT_ID=<web client ID> --dart-define=LIVE_ACCOUNTS=true --dart-define=API_URL=<ngrok URL>/api/v1 <your other --dart-define flags>
```

## If it doesn't work

| Symptom | Usual cause |
|---|---|
| No Google button | APK/web built without `GOOGLE_WEB_CLIENT_ID` |
| Android: chooser closes at once, nothing happens | Wrong/missing SHA-1 or package name in step 3. Google reports this as "canceled", so the app shows no error |
| "Google sign-in isn't set up in this app" | Wrong client ID, or a configuration error from Google |
| Web: "origin not allowed" in the browser console | Run on `localhost:7357`, or add your origin in step 2 |
| "Access blocked: app not verified / not a test user" | Add that Gmail as a test user (step 1) |
| "Google sign-in isn't set up" right after choosing the account | Backend answered 401: its `GOOGLE_WEB_CLIENT_ID` differs from the app's |
| Works, but a new phone asks for the birth date again | App not built with `LIVE_ACCOUNTS`/`LIVE_SCAN`, backend unreachable, or `app_users` table missing |

## Test checklist (APK on a real phone)

1. Sign in with Google → chooser → pick an account → "One more step" → choose
   date of birth → Home.
2. Settings shows the name and the **email** (not a phone number).
3. Log out → sign in with Google again → goes straight to Home (no date step).
4. Sign in with Google, then press Cancel on the date step → back to the form,
   nothing saved; signing in again shows the date step again.
5. Close the chooser without picking → no error, form still there.
6. Phone number sign-up and log in still work exactly as before.
7. Large text / look is set from the Google user's age (60+ → classic).
8. New phone (or clear the app's data): sign in with the same Google account →
   straight to Home, no date step (backend must be reachable).
9. Supabase → Table editor → `app_users`: one row per Google user, only a hash
   and a date; no email.
