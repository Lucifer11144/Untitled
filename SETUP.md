# untitled — Setup (Beta)

This document explains where to add local credentials for the
**v0.1.0-beta** build. **Never commit private keys.**
`.gitignore` already excludes `.env`, keystores, and the Firebase
config files below.

The app runs on web/desktop with **no keys at all** (local-session fallback,
preview routes, traffic notice). Add the items below only for the
corresponding live features. The Android/iOS package ID is intentionally
unchanged: **`com.jigyasa.app`**.

## 1. Firebase (`com.jigyasa.app`)

Project: `shadelink-2668a` (existing ShadeLink project).

Download/register the Android and iOS apps for bundle/package ID
`com.jigyasa.app` in the Firebase console, then place:

| Platform | File to add (git-ignored) |
|----------|---------------------------|
| Android  | `android/app/google-services.json` |
| iOS      | `ios/Runner/GoogleService-Info.plist` |

Notes:

- The iOS bundle ID is set in `ios/Runner.xcodeproj/project.pbxproj`
  (`com.jigyasa.app`); Android `namespace`/`applicationId` are set in
  `android/app/build.gradle.kts`.
- Firestore collections are namespaced `untitled_*`
  (e.g. feedback: `untitled_feedback`).
- Without these files (or on desktop/web) auth falls back to a local
  session stored in preferences — by design for the beta.

## 2. Google / GitHub sign-in (optional)

Buttons show **“Not configured”** until credentials are supplied
at build time via `--dart-define` (see `lib/core/config/app_config.dart`):

```bash
flutter run \
  --dart-define=GOOGLE_WEB_CLIENT_ID=... \
  --dart-define=GOOGLE_IOS_CLIENT_ID=... \
  --dart-define=GITHUB_AUTH_ENABLED=true
```

- Google: create OAuth web/iOS clients in Google Cloud Console and
  enable Google sign-in in Firebase Auth.
- GitHub: enable the GitHub provider in Firebase Auth
  (`signInWithProvider(GithubAuthProvider())`).

## 3. OpenRouteService routing key (ORS)

Required for live step-free/accessible directions. Without a key the app
shows a clearly labelled **preview route**.

Either supply it at build time:

```bash
flutter run --dart-define=ORS_API_KEY=...
```

or enter it in-app at **Settings → Map data → OpenRouteService**.
Stored keys take precedence and live in secure storage.

## 4. TomTom traffic key (optional)

Required for live Traffic Flow tiles + incidents. Without a key the
Traffic layout shows a clean notice
(“Add a TomTom key in Settings → Map data to show live traffic”) —
no fake data is shown.

Either supply it at build time:

```bash
flutter run --dart-define=TOMTOM_API_KEY=...
```

or enter it in-app at **Settings → Map data → TomTom Traffic**.
Traffic is isolated behind `TomTomTrafficService`, so the provider can
be swapped later without changing the map layout.

## 5. Local AI model & cloud keys (optional)

- **Local model:** Settings → AI Assistant → Download model
  (Qwen2.5-0.5B-Instruct Q4 GGUF, ~430 MB) or Skip. On web, downloads are
  unavailable and the built-in on-device guidance is used instead.
- **Cloud keys:** Hugging Face / OpenAI / Gemini keys can be pasted in
  Settings → AI Assistant; they are stored in secure storage and only
  used if you choose a cloud provider.

## 6. Verify

```bash
flutter pub get
flutter analyze   # expect: No issues found!
flutter test      # login, onboarding/theme, settings, search
flutter build web --debug
```

Before committing, audit the tree:

```bash
git status --porcelain
git diff --cached --name-only   # must contain no .env / key files
```
