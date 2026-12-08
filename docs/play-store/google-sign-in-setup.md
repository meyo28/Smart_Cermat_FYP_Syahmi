# Setting up "Continue with Google"

The app code is ready. Google only lets an app use Google sign-in after the app
is registered in **Google Cloud Console**. This is free and takes about 15
minutes. Until it's done, the button stays hidden and the app works as before.

Google redesigns this console from time to time. If a button has a slightly
different name, look for the closest match.

## Your app's details

| What | Value |
| --- | --- |
| Package name | `com.smartcermat.app` |
| SHA-1 of the **debug** key (`flutter run`) | `5C:50:11:1A:96:67:DA:6A:98:3A:BE:58:66:B3:1A:6A:D6:8A:A2:25` |
| SHA-1 of the **upload** key (your release builds) | `92:06:06:75:76:B8:A2:1E:50:BB:7B:64:01:1D:45:5E:2D:79:D3:DE` |
| SHA-1 of the **Play App Signing** key | You get it after the first upload to Play Console (step 6) |

SHA-1 fingerprints are not secret. They only identify a key.

## 1. Create a project

1. Go to <https://console.cloud.google.com> and sign in with the Google account
   that will own the app. Use the same one as your Play Console account if you
   can.
2. Click the project picker at the top → **New project**.
3. Name it `SmartCermat` → **Create**, then select it.

## 2. Set up the consent screen

1. In the menu, open **APIs & Services → OAuth consent screen**. It may also be
   called **Google Auth Platform**. Click **Get started**.
2. **App information:** App name `SmartCermat`, plus your support email.
3. **Audience:** **External**.
4. **Contact information:** your email → accept the policy → **Create**.
5. Open **Branding** and add:
   - the app logo (optional),
   - Application home page and **Privacy policy link**: the privacy policy URL,
     once the server is online.
6. Open **Audience** and click **Publish app**, so that the status says
   **In production**.
   ⚠️ In "Testing" mode, only the test users you list can sign in, and everyone
   else gets an error. SmartCermat only asks for the basic name and email, so
   publishing needs no review from Google.

## 3. Create the Android clients (one per signing key)

1. Open **Clients** (or **APIs & Services → Credentials**) → **Create client**.
2. Application type **Android**. Name: `SmartCermat (debug)`.
3. Package name `com.smartcermat.app`, SHA-1 = the **debug** SHA-1 above →
   **Create**.
4. Repeat for the **upload** key: name `SmartCermat (upload)`, the same package
   name, SHA-1 = the **upload** SHA-1 above.

There's nothing to copy from the Android clients. They only tell Google which
apps are allowed.

## 4. Create the Web client (the app needs its ID)

1. **Create client** again → type **Web application**. Name:
   `SmartCermat server client`.
2. Leave the URI fields empty → **Create**.
3. **Copy the Client ID.** It looks like
   `123456789012-abc...xyz.apps.googleusercontent.com`.

Even though this is an Android app, the current Google sign-in library needs
this **Web** client ID. That's normal.

## 5. Build the app with the Client ID

Add one more `--dart-define` to your usual command:

```
flutter run --dart-define=GOOGLE_SERVER_CLIENT_ID=<the web client id> ^
  --dart-define=API_BASE=... --dart-define=APP_TOKEN=...
```

The login screen now shows **Continue with Google**. Try it on your phone.

## 6. After the first upload to Play Console (don't skip this)

Play Store users download a copy of the app that **Google re-signs with its own
key** (Play App Signing), so that key must be registered too:

1. Play Console → your app → **Test and release → App integrity → App
   signing**.
2. Copy the **SHA-1** of the **App signing key certificate**.
3. In Google Cloud, create a third Android client: `SmartCermat (Play)`, the same
   package name, this SHA-1.

If you skip this, Google sign-in works on your laptop builds but **fails for
everyone who installs from the Play Store**.

## If it doesn't work

| What you see | Usual cause |
| --- | --- |
| No Google button | The app was built without `GOOGLE_SERVER_CLIENT_ID` |
| "Google sign-in was cancelled" right after picking an account | The SHA-1 or package name doesn't match. Check that the Android client exists for the key this build is signed with (debug, upload or Play) |
| "Couldn't sign in with Google" | No internet, the wrong Web client ID, or the consent screen still in "Testing" |
| Works from `flutter run` but not from Play | Step 6 is missing |
