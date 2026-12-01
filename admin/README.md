# SmartCermat Admin

A small web dashboard for running SmartCermat. PHP + MySQL on XAMPP, no
framework and no build step.

**Privacy by design:** the admin never stores anyone's finances. No transactions,
balances, loans, names or accounts ever reach this server. It holds only the
things the *operator* controls (articles, announcements, settings) and the few
things the app sends on purpose (feedback, request counts).

## What it does

| Page | Purpose |
| --- | --- |
| Dashboard | Overview: AI status, today's requests, new feedback, live content |
| Articles | Write and publish learning articles in English and Bahasa Malaysia, with a live preview |
| Announcements | A banner on the app's Home screen, with optional start/end times and a level (info, warning, success) |
| Settings | AI on/off switch and limits, loan warning thresholds, BNPL plan types, app token |
| Feedback | Inbox of anonymous messages from the app (new / read / done) |
| AI usage | Requests, errors, latency and token counts per day and per task. **Numbers only, never content** |
| Admins | Add admins, reset passwords, remove admins |
| Audit log | Who changed what, and when |

## The Gemini proxy

`api/gemini.php` lets the Gemini API key live on the server instead of inside
the APK (where anyone can extract it). The app sends the same request it would
send to Google; the server adds its key and forwards it, then returns Google's
answer untouched. It records only the status, time taken and token counts.

It enforces a model allow-list, a per-install hourly limit and a daily limit for
everyone, and the switch in Settings turns it off instantly.

## Setup (XAMPP, Windows)

1. Put this folder at `C:\xampp\htdocs\FYP1\admin` and start **Apache** and
   **MySQL** in the XAMPP Control Panel.
2. Run the setup once:

   ```
   C:\xampp\php\php.exe C:\xampp\htdocs\FYP1\admin\bin\setup.php
   ```

   It creates the database and tables, writes `config/config.local.php`, adds
   starter articles, and prints the **admin username, password and app token**.
   Save them: the password is not shown again.
3. Open http://localhost/FYP1/admin/ and sign in.
4. In `config/config.local.php` set `gemini_api_key` to your key to switch the
   AI proxy on. (Until then the AI status shows "no key".)

`config/config.local.php` holds secrets and is git-ignored. Never commit it.

## Connecting the app

Build the app with the server address and the app token:

```
flutter run -d <device-id> ^
  --dart-define=API_BASE=http://10.0.2.2/FYP1/admin/api ^
  --dart-define=APP_TOKEN=<the app token>
```

- `10.0.2.2` is how the Android emulator reaches your computer. A real phone
  needs your computer's LAN address (and the PC firewall to allow it).
- Debug builds allow plain `http`. A release build needs **https**.
- Without `API_BASE`/`APP_TOKEN` the app works exactly as before (offline, with
  its own `GEMINI_API_KEY` if given).

The token is a shared secret compiled into the app. It keeps casual traffic
out and lets you rotate (Settings -> App token); it is not a login. Real
protection comes from the rate limits and the on/off switch.

## API (all return JSON)

| Endpoint | Method | Notes |
| --- | --- | --- |
| `api/app_config.php` | GET | AI status and models, loan thresholds and plan types, live announcements |
| `api/articles.php?lang=en` | GET | Published articles (`lang` optional) |
| `api/feedback.php` | POST | `{message, category, rating?, app_version?}`; 5 per install per day |
| `api/gemini.php?model=...` | POST | Gemini proxy; headers `X-App-Token`, `X-Install-Id`, `X-Task` |

Every request needs the `X-App-Token` header. Install IDs are random codes made
by the app; the server stores only a salted hash of them.

## Security notes

- Passwords are stored with `password_hash`; login attempts are throttled.
- Every form has a CSRF token; all database access uses prepared statements;
  output is escaped; sessions are hardened (HttpOnly, SameSite, regenerated at
  login); pages send a Content-Security-Policy.
- Config, includes, SQL and `bin` folders are blocked from the web by
  `.htaccess`; `tests/` is reachable from this computer only.
- Before going online: use HTTPS, change the generated passwords, and set a spending
  limit on the Gemini key.

## Tests

With Apache and MySQL running:

```
py -I admin\tests\smoke_test.py
```

It exercises login, CSRF, every admin page, all four API endpoints, the limits
and the privacy rules (no content stored) against a fake Gemini
(`tests/fake_gemini.php`). It uses a temporary `config/config.test.php`, which
it removes afterwards.

`py -I admin\tests\demo_data.py add` fills the dashboard with believable demo
data for a presentation; `remove` deletes exactly what `add` created.
