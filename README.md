# untitled

**Public Beta (v0.1.0-beta)** · A quiet, accessible map for everyone.

![version](https://img.shields.io/badge/version-v0.1.0--beta-blue)
![status](https://img.shields.io/badge/status-beta-orange)

> **Beta notice:** untitled is under active development. Features may change,
> some providers are not configured by default, and native builds may need
> the local configuration described in [`SETUP.md`](SETUP.md). Please report
> problems on [GitHub Issues](https://github.com/Lucifer11144/Untitled/issues).

**Repository:** <https://github.com/Lucifer11144/Untitled> ·
**Issues / beta feedback:** <https://github.com/Lucifer11144/Untitled/issues>

---

## Overview

untitled is a minimalist, accessibility-first Flutter map app with a strict
four themes in Light and Dark variants - **Hive**, **Bloom**, **Glass**,
and **Graphite** - selected from a clean Appearance screen with only a
Mode toggle (Light/Dark) and a theme selector. The choice persists locally
and defaults to Graphite (Dark) on first launch.

Highlights:

- **Map styles** — Street styles: Ink (monochrome), Blueprint (cobalt on
  navy), Paper (soft light canvas), Midnight (dark canvas), Streets (full
  colour OSM), and Auto (follows Light/Dark). Imagery: Satellite
  (EOxCloudless keyless) and Terrain (OpenTopoMap). Overlays: Transit
  (stations/lines) and Traffic (TomTom flow + incidents when a key is
  configured). Every style except live traffic is keyless.
- **Accessibility-first settings** — text scale, bold text, high contrast,
  reduced motion, screen-reader hints, large targets, one-handed mode,
  voice/visual guidance, and accessible (step-free) routing preferences.
- **13-question onboarding** — defines a separate question set that
  recommends concrete settings based on your answers; skip straight to the map.
- **Local-first assistant** — optional on-device model
  (Qwen2.5-0.5B-Instruct Q4 GGUF, ~430 MB, downloadable or skippable),
  with optional cloud keys (Hugging Face / OpenAI / Gemini) entered by the user.
- **Routing** — OpenRouteService (ORS) behind a swappable service adapter,
  with a clearly-labelled preview route when no key is present.
- **Traffic** — TomTom behind a provider adapter only; no fake data.
  Without a key the Traffic layout shows a
  “Live traffic needs a provider” / add-a-key notice.
- **Auth** — email/password (Firebase on Android/iOS, local-session fallback
  on desktop/web). Google and GitHub buttons gracefully show
  **“Not configured”** until OAuth credentials are supplied.
- **Settings** — Appearance (Light/Dark mode + Hive/Bloom/Glass/Graphite themes), Accessibility,
  AI Assistant, Storage, Map data, Notifications, About, Updates,
  Community (Beta — links to GitHub), Report a problem, and an
  Android Auto “coming soon” placeholder.

## Beta status & known limitations

This is **v0.1.0-beta** — an initial public beta, not a stable release.

Implemented and working (web/debug verified):

- Hive / Bloom / Glass / Graphite themes × Light/Dark (persisted;
  Graphite Dark by default), plus the high-contrast accessibility override.
- Login / create-account flow, skip-to-onboarding, 13-question onboarding
  with recommendations, and settings persistence.
- Map shell (search, layers switch, translucent bottom nav: AI · Device ·
  Profile · Extensions), six street styles plus Satellite/Terrain/Transit
  layouts (tile-only colour filters; markers and pins keep true colour).
- Search sheet with travel profiles, preview/live route card, and
  Traffic layout notice state (no key → clean notice, no fabricated data).
- Assistant sheet with built-in on-device guidance; optional cloud keys.
- `flutter analyze` clean; widget tests pass for login, onboarding,
  theme tokens, settings persistence, and search.

Known limitations / placeholders:

- **Google/GitHub sign-in:** shows “Not configured” until OAuth client IDs
  are provided at build time (see `SETUP.md`).
- **Live traffic:** requires a user-supplied TomTom API key
  (Settings → Map data). No key is bundled.
- **Routing:** requires an ORS key for live directions; without one a
  labelled preview route is shown.
- **Local model inference:** the GGUF file can be downloaded to app storage,
  but there is no native GGUF inference runtime in v0.1 — the assistant
  uses built-in on-device guidance (honestly labelled in the UI).
- **Device / Extensions interiors** are empty scaffolds.
- **Community** in-app space is planned later; for the beta it links to
  GitHub Issues.
- **Android Auto** is a “coming soon” placeholder.
- Satellite imagery (EOxCloudless) is for non-commercial use with
  attribution (CC BY-NC-SA 4.0, Copernicus Sentinel data).

## Quick start

Prerequisites: Flutter 3.50+ / Dart 3.14+ (see `pubspec.yaml`).

```bash
flutter pub get
flutter analyze
flutter test
flutter run            # web/desktop work without any keys
flutter run -d chrome  # or: flutter build web --debug
```

No keys are required to run the beta on web/desktop. For Firebase, ORS,
TomTom, and OAuth configuration, see [`SETUP.md`](SETUP.md).

## Project layout

```text
lib/
  main.dart                  app bootstrap, providers, theme/text scaling
  core/
    config/app_config.dart   compile-time config, beta + repo links, keys
    map/map_styles.dart      keyless tile styles, colour filters, swatches
    state/                   settings, auth, map-view providers
    theme/app_themes.dart  centralized Hive/Bloom/Glass/Graphite tokens (x Light/Dark)
    services/                routing (ORS), traffic (TomTom), AI, search,
                             secret store, storage, feedback, model manager
    services/tn_places_store.dart  offline Tamil Nadu place index
    widgets/common.dart      shared theme-aware widgets
  screens/                   login, onboarding, map shell, settings, …
  widgets/untitled_map.dart  flutter_map shell, GPS puck, search pins
test/                        login, onboarding/theme, settings, search tests
scripts/build_tn_places.py   one-time data prep for the TN dataset
assets/data/tn_places.json   bundled TN places (GeoNames + Overpass)
```

The Android/iOS package ID remains **`com.jigyasa.app`** on purpose so the
existing Firebase app registrations stay valid. The display name everywhere
else is **untitled**.

## Reporting issues (beta feedback)

Please file bugs, accessibility problems, and feature suggestions on
GitHub Issues:

- Repository: <https://github.com/Lucifer11144/Untitled>
- Issues: <https://github.com/Lucifer11144/Untitled/issues>

In the app you can also use **Settings → Report a problem** (forwards to
Firestore `untitled_feedback` when Firebase is configured, otherwise kept
locally on the device).

## Privacy

Settings, routes, and chats stay on the device by default. Firebase is used
only for optional account sync and problem reports. Provider keys are stored
in secure storage (with a local fallback where secure storage is unavailable).
No analytics or advertising SDKs are included.

## Licence & attributions

Map data © OpenStreetMap contributors. Light/dark canvases: Esri canvas
basemaps (Esri, HERE, Garmin, © OpenStreetMap contributors). Satellite:
EOxCloudless by EOX IT Services GmbH (modified Copernicus Sentinel data 2025),
CC BY-NC-SA 4.0. Terrain: OpenTopoMap (CC-BY-SA). See the in-app About screen
for full credits.

### Offline Tamil Nadu place index

Search is offline-first. A one-time prep script builds
`assets/data/tn_places.json` (~43k places, ~3 MB) from:

- **GeoNames** `IN.zip` — Tamil Nadu rows (`admin1_code == 25`), populated
  places plus spots and landmarks. **CC BY 4.0** (<https://www.geonames.org/>).
- **Overpass API** — named bus stations, railway stations, hospitals, colleges,
  universities, tourist attractions and places of worship. From
  **OpenStreetMap contributors**, **ODbL 1.0**
  (<https://www.openstreetmap.org/copyright>).

Both are credited in the app's About screen. The generated file is committed;
the script is only needed to refresh it:

```bash
python scripts/build_tn_places.py                  # full build
python scripts/build_tn_places.py --skip-overpass  # GeoNames only
python scripts/build_tn_places.py --skip-geonames  # Overpass only
```

Standard library only. Downloaded dumps and raw Overpass payloads are cached
under `scripts/.cache/` (git-ignored), and `--refresh-overpass` forces a
re-download. The app loads the JSON once off the UI thread and answers
keystrokes from memory with prefix matching (Tamil script + Latin aliases);
live Photon/Overpass/Nominatim results are biased to the Tamil Nadu bbox and
merged on top.
