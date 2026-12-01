# SmartCermat

An AI-powered personal finance app for Malaysian youth, built with Flutter for
Android. Everything is stored on the phone, in a separate local database for
each account.

## Look

Three looks and six accent colours, chosen in **More -> Appearance** and
applied instantly:

- **Midnight** (default): a softer, lighter dark
- **Neon Dark**: near-black with glowing accents
- **Light**: bright and clean

All colours live in `lib/theme/app_theme.dart` (`AppColors`, backed by
`AppPalette`). Use those names instead of raw colours so new screens follow
whatever look is selected, and keep them out of `const` expressions. A test
checks every look and accent for readable text contrast (WCAG AA).

## Features

- **Profile**: your name, expected monthly income and a profile photo (take one
  or pick from the gallery). The photo is kept inside the app.
- **Wallets**: several wallets (bank, e-wallet, cash, credit card) with their own
  balances and card designs.
- **Transactions**: income and expenses with categories, notes, and an optional
  payment method (Cash, QR / e-wallet, Card, Transfer). Search, sort and filter.
- **Speak or Type**: say or type "makan nasi lemak 8 ringgit guna QR" and the
  transaction form is filled in for you. Works in Bahasa Malaysia, English and
  mixed, including spoken numbers ("lima puluh sen"). Gemini does the
  understanding, with an offline keyword fallback.
- **Scan Receipt**: Gemini reads a receipt photo; the photo is kept with the
  transaction.
- **Loans & BNPL tracker**: Atome, SPayLater, Grab PayLater and bank financing.
  Mark instalments paid (optionally recording the expense), see how much of your
  income they take, get plain-language warnings, and get a reminder at 9 AM
  before each due date.
- **Reports**: week, month, quarter and year views, credit vs debit, and
  spending by day of week.
- **Budgets and savings goals**.
- **AI Coach**: ask about your spending and loans in English or Bahasa Malaysia.
- **Learn**: short articles on budgeting, BNPL and scams in English and Bahasa
  Malaysia, plus a tip of the day on Home. A few articles are built in; more
  arrive from the admin server.
- **Announcements and feedback**: a notice from the operator can appear on Home
  (and be closed), and users can send anonymous feedback from More.
- **Loan calculator**: car and home loans (reducing, flat and Islamic).
- **Statement export**: monthly PDF statement.

## Run it

Requires Flutter (stable) and an Android emulator or phone.

```
flutter pub get
flutter run -d <device-id> --dart-define=GEMINI_API_KEY=your_key_here
```

Use `flutter devices` to find the device id. Without a key the app still works,
but the AI features (Speak or Type understanding, Scan Receipt, AI Coach) are
unavailable; Speak or Type falls back to a simple on-device parser.

The key is compiled into the app, so do not share a build made with a key you
care about. Put a spending limit on the key.

### With the admin server (optional)

The `admin/` folder next to this project is a small PHP + MySQL dashboard (see
`admin/README.md`). When the app is built with the server's address it:

- sends AI requests through the server, so the Gemini key stays off the phone;
- downloads articles, announcements, loan warning thresholds and BNPL plan types;
- can send anonymous feedback.

```
flutter run -d <device-id>   --dart-define=API_BASE=http://10.0.2.2/FYP1/admin/api   --dart-define=APP_TOKEN=<token from admin setup>
```

If the server is off or unreachable, nothing breaks: the app keeps the last data
it downloaded and everything else works offline.

## Test

```
flutter analyze
flutter test
```

## Project layout

```
lib/
  main.dart            app entry, login gate, bottom navigation
  models/              database, wallets, loans, categories
  pages/               screens
  services/            Gemini, server client (cloud.dart), login, parsing, reminders
  data/                built-in starter articles
  widgets/             shared widgets (transaction form, bottom bar, cards)
test/                  unit and widget tests
```

## Privacy

Accounts, transactions, budgets, loans and photos stay on the device. Only
these leave it:

- the text or receipt photo you use with an AI feature, sent to Gemini (through
  the admin server when the app is built with one; the server does not store it,
  only request counts);
- feedback you choose to send, stored without your name or account.

A random install code (not linked to you) is used to apply request limits.
Android cloud backup is turned off for the app, so the database is not copied to
a Google account.
