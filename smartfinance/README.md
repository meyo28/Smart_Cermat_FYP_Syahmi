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
  services/            Gemini, login, quick entry parsing, reminders, receipts
  widgets/             shared widgets (transaction form, bottom bar, cards)
test/                  unit and widget tests
```

## Privacy

Data never leaves the device except the text or receipt photo sent to Gemini
when you use an AI feature. Android cloud backup is turned off for the app, so
the database is not copied to a Google account.
