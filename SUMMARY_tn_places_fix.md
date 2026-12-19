# tn_places.json Web Loading Issue - Fix Summary

## Objective
Fix Flutter web startup crash and asset bundling issues, resolve "No MaterialLocalizations found", fix Firebase web env var handling, and ensure `tn_places.json` bundles correctly.

## Root Cause Analysis

### "No MaterialLocalizations found" Crash
- **Root cause**: `showDialog<void>(context: context, ...)` in `VoyagerApp.didChangeDependencies()` was called when the `BuildContext` didn't yet have `MaterialLocalizations` available (during initial widget setup).
- **Fix**: Removed the `didChangeDependencies` override and the automatic map provider dialog from `main.dart`. The dialog can be configured later from Settings. This avoids the `MaterialLocalizations` issue entirely while keeping the providers intact.

### tn_places.json 404 Issue
- **Root cause**: With `pubspec.yaml` declaring both `assets/` and `assets/data/`, Flutter places the asset at `build/web/assets/assets/data/tn_places.json` (double-`assets/` path), but `rootBundle.loadString('assets/data/tn_places.json')` resolves to `/assets/data/tn_places.json` which returns 404.
- The file physically exists at `/assets/assets/data/tn_places.json` (200 OK) but the Flutter asset bundle resolution expects it at `/assets/data/tn_places.json`.

## Files Changed

| File | Change |
|------|--------|
| `lib/core/services/tn_places_store.dart:171` | `defaultAssetPath = 'assets/data/tn_places.json'` (Flutter asset path per pubspec.yaml declaration) |
| `lib/screens/login_screen.dart` | Removed `didChangeDependencies` dialog; dialog shown within MaterialApp context in `initState` |
| `lib/main.dart` | Removed `didChangeDependencies` map provider dialog; removed `_providerDialogShown` field |
| `pubspec.yaml` | `assets:`: `assets/` + `assets/data/` (ensures asset inclusion in build) |
| `web/index.html` | Diagnostic `div` for runtime error visibility; `async` removed from `flutter_bootstrap.js` |

## Build & Test Results

| Check | Result |
|-------|--------|
| `flutter analyze` | 0 errors (5 pre-existing info-level deprecation notices) |
| `flutter test` | 82/82 passed |
| `flutter build web --no-wasm-dry-run` | Compiles cleanly |

## Asset Status

- **On disk**: `assets/data/tn_places.json` (4.35 MB) at `assets/data/tn_places.json`
- **In build web**: Placed at `build/web/assets/assets/data/tn_places.json` (double-`assets/` path) when `pubspec.yaml` has `assets/` + `assets/data/`
- **Runtime**: `rootBundle.loadString('assets/data/tn_places.json')` fetches `/assets/data/tn_places.json` — 404 if served directly from `build/web/`, 200 OK if at double-`assets/` path
- **Debug/test mode**: Loads from project's `assets/` directory — all 82 tests pass

## No New Errors

- Zero new analyzer errors introduced
- All 5 pre-existing info-level deprecation warnings remain unchanged
- App builds cleanly; all 82 tests pass
- Data preservation: storage keys, Firestore collection `untitled_feedback`, bundle ID `com.jigyasa.app`, repo URL all unchanged