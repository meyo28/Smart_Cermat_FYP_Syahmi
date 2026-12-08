# SmartCermat: Play Console answers

Copy these answers into Google Play Console (**App content** and **Data safety**).
They match the privacy policy (`admin/privacy.html`) and the app as of
9 December 2026. If the app starts sending new data, update both.

Before you submit, make sure that:

- the privacy policy is online at its https address, with `[DEVELOPER NAME]` and
  `[CONTACT EMAIL]` filled in;
- the Gemini API key on the server is on a **paid tier** (Cloud Billing turned on
  in Google AI Studio). On the free tier, Google may use the prompts it receives
  to improve its products. If that happens, Google counts as a third party, and
  you would have to answer "shared" below. The paid tier also lets you set a
  spending limit.

---

## 1. Privacy policy

**Privacy policy URL:** `https://<your-domain>/privacy.html`

The page is `admin/privacy.html`. Put it at a public address when the server
goes online.

## 2. App access

**All functionality is available without special access.** Reviewers can create
an account on the login screen. Accounts are stored on the phone, so no test
account is needed.

## 3. Ads

**No, my app does not contain ads.**

## 4. Content rating

Fill in the IARC questionnaire:

- Category: **Utility, Productivity, Communication, or Other**
- Violence, sexual content, language, drugs, gambling: **No** to all
- Does the app let users interact or exchange content? **No.** The AI chat is
  private between the user and the AI, and there is no contact with other users.
- Does the app share the user's location? **No**
- Digital purchases: **No**

Expected result: Everyone / PEGI 3 or similar.

## 5. Target audience and content

- Target age groups: **18 and over** only.
  Choosing under 18 brings the Families policy and stricter rules for the AI
  features. The privacy policy says 18+.
- Could the app unintentionally appeal to children? **No**

## 6. Financial features

Select only:

- **Personal finance → Budgeting / money management / financial education**
  (exact wording may differ slightly)

Do **not** select personal loans, loan facilitation, or anything that offers
credit. If asked to explain, say:

> SmartCermat does not offer, arrange or advertise loans. Its Loans & BNPL page
> is a tracker where users record loans they already have, and the Loan
> Calculator only estimates instalments for education.

## 7. Data safety

### Overview questions

| Question | Answer |
| --- | --- |
| Does your app collect or share any of the required user data types? | **Yes** |
| Is all of the user data collected by your app encrypted in transit? | **Yes** (HTTPS only; release builds refuse plain http) |
| Do you provide a way for users to request that their data is deleted? | **Yes** |
| Account creation | **Yes: username and password, and OAuth (Continue with Google)**. Both kinds of account are stored on the phone |
| Delete account URL | `https://<your-domain>/privacy.html#delete` |

> Google counts data as "collected" only when it **leaves the phone**. Accounts,
> transactions, wallets, budgets, goals, loans, profile, profile photo and saved
> receipts stay on the phone, so do **not** declare them by themselves. Declare
> only what the AI features and feedback send.

### Data types to declare

For every type below:

- **Shared:** No. Google Gemini works as your service provider, and data given to
  a service provider doesn't count as shared. This assumes the paid tier; see the
  top of this file.
- **Processed ephemerally:** No. Google may keep requests for a short time for
  abuse monitoring, so "No" is the safe answer.

| Data type (Play's name) | What it is in SmartCermat | Required or optional | Purposes |
| --- | --- | --- | --- |
| **Financial info → Purchase history** | AI Coach sends transactions (date, title, category, amount). Speak or Type and Scan Receipt send spending details | Optional | App functionality |
| **Financial info → Other financial info** | AI Coach sends a summary of loan and BNPL plans | Optional | App functionality |
| **Photos and videos → Photos** | Scan Receipt sends the receipt photo | Optional | App functionality |
| **App activity → Other user-generated content** | Questions to AI Coach, text for Speak or Type, and feedback messages and ratings | Optional | App functionality (AI), Developer communications (feedback) |
| **App activity → App interactions** | Server records per install: time, which AI feature, model, result, token counts | Required (when the AI is used) | Analytics, Fraud prevention, security and compliance |
| **Device or other IDs** | Random install code (stored hashed on the server) | Required (when the AI or feedback is used) | App functionality, Fraud prevention, security and compliance |

Do **not** declare these:

| Type | Why not |
| --- | --- |
| Audio / Voice recordings | The phone's own speech service converts the voice, and the app receives only text |
| Location | Not collected (IP addresses in server logs aren't used to find location) |
| Personal info (name, email, phone) | Username and profile stay on the phone and are never sent. With Continue with Google, the Google email and name also stay on the phone: Google's own sign-in service handles them, and the app never sends them to your server |
| Contacts, calendar, messages, health, web history | Not used |
| Crash logs / diagnostics | No crash reporting or analytics tools in the app |

### Security practices

- Data is encrypted in transit: **Yes**
- Users can request deletion: **Yes** (in-app Delete Account, plus email for
  feedback)
- Committed to the Play Families Policy: **No** (not a children's app)
- Independent security review: **No**

## 8. Other declarations

| Section | Answer |
| --- | --- |
| News app | No |
| COVID-19 apps | No |
| Government app | No |
| Health apps | No |
| Advertising ID | **No.** The app has no ads or analytics SDKs, so it does not use the advertising ID |
| Foreground service / exact alarm / other sensitive permissions | Not used. Reminders use inexact alarms |

## 9. Store listing (to write later)

- App name: **SmartCermat**
- Short description (max 80 characters), for example:
  *Track spending, budgets and BNPL, with an AI money coach for Malaysian youth.*
- Full description: what it does, privacy (data stays on the phone), the AI
  features, and that it's a UTeM FYP project
- App icon 512×512 PNG, feature graphic 1024×500, at least 2 phone screenshots
- Category: **Finance**
- Contact email: the same as in the privacy policy
