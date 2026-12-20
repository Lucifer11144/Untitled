# Voyager extension repository (`extensions-repo/`)

A self-contained Gradle project and Python toolchain that builds two minimal
Android extension APKs for `com.jigyasa.app`, signs them with a release
keystore, and generates a GitHub Pages-ready static repository:

```text
extensions-repo/
  settings.gradle.kts / build.gradle.kts   shared AGP + metadata conventions
  gradlew, gradlew.bat, gradle/wrapper/   standalone Gradle wrapper
  manifest/AndroidManifest.xml             shared manifest template
  extension-api/                           shared Kotlin contract (compileOnly)
  extensions/
    railradar/                             extension.properties + source
    reclaim-buses/                         extension.properties + source
  scripts/
    build_and_sign.py                      Gradle build -> zipalign -> apksigner
    generate_index.py                      dist/index.json + index.min.json
  keystore.properties.example              local secret template (no real keys)
  .gitignore                               ignores keys, keystore.properties, dist/, build/

dist/                                      generated, git-ignored
  apks/railradar-1.0.0.apk
  apks/reclaim-buses-1.0.0.apk
  index.json
  index.min.json
  signer-sha256.txt
```

The extensions wrap:

| Module | Wrapped product page | API base | Package ID | Extension ID |
| --- | --- | --- | --- | --- |
| `railradar` | `https://railradar.in/railradar` | `https://api.railradar.in` | `com.jigyasa.extensions.railradar` | `railradar` |
| `reclaim-buses` | `https://maps.reclaim.city/buses/` | `https://api.reclaim.city` | `com.jigyasa.extensions.reclaimbuses` | `reclaim-buses` |

They use the documented provider APIs rather than scraping the web pages, and
share one contract (`extension-api`) and one manifest template
(`manifest/AndroidManifest.xml`). Each module's `extension.properties` is the
single source of truth for package ID, version, versionCode, factory class,
homepage, API base and description; the shared Gradle configuration turns that
into manifest placeholders and `BuildConfig` fields.

## Compatibility with the app's repository importer

The repository parser is native Kotlin, not Dart: see
`android/app/src/main/kotlin/com/jigyasa/app/extensions/ExtensionRepositoryManager.kt`
and `ExtensionModels.kt`. (`lib/extensions/extension_models.dart` mirrors the
state sent back to Flutter.) The generated index matches its requirements:

- Root object with an `extensions` array (`schemaVersion` and descriptive fields
  are ignored by the parser).
- Each entry has non-empty `id`, `name`, `pkg`, `version`, `factoryClass`, plus
  `versionCode` (positive integer), `sha256` (64 hex chars), `signerSha256`
  (64 hex chars) and `apkUrl`.
- `apkUrl` may be absolute HTTPS or relative to `index.json`. The generator
  emits absolute URLs when a base URL is supplied (default) and relative
  `apks/...` paths with `--base-url ""`.
- The app checks index size (<= 2 MB) and APK size (<= 80 MB), downloads the
  APK, verifies its SHA-256, package name, `versionCode`, and signing
  certificate SHA-256 against both the index entry and the repository's pinned
  signer, then checks the manifest metadata `com.jigyasa.extension.id`,
  `com.jigyasa.extension.factory`, and `com.jigyasa.extension.api == 1`.
- The build script enforces that all APKs in this repository share one signer,
  because the dialog pins one signer SHA-256 per repository.
- The host prefers the highest `versionCode` when the same package exists in
  multiple repositories (non-bundled wins a tie), so these `versionCode: 2`
  signed APKs supersede the bundled `versionCode: 1` debug-signed samples once
  the HTTPS repository is added.
- No code-loading checks are bypassed: these are normal, signer-verified APKs
  consumed by the host's existing validation and `PathClassLoader`.

## Prerequisites

- JDK 17+ (the workflow uses JDK 21)
- Android SDK with platform `android-36` and build-tools `36.0.0`
- Python 3.9+ (standard library only)
- `ANDROID_HOME` / `ANDROID_SDK_ROOT` set, or `sdk.dir` in
  `extensions-repo/local.properties` (or the sibling
  `android/local.properties` is used as a local fallback)

## 1. Create and configure a release keystore

Create the keystore **outside the repository** and back it up. Losing it means
you cannot ship updates to an existing repository without asking users to
re-add the repository with a new signer fingerprint.

```bash
keytool -genkeypair -v -keystore ~/keys/voyager-extensions.p12 \
  -storetype PKCS12 -alias voyager-extensions \
  -keyalg RSA -keysize 4096 -validity 10000
```

Provide credentials either through **environment variables** (recommended for
CI) or through an ignored local `extensions-repo/keystore.properties`
(copy `keystore.properties.example`). Environment variables win.

| Environment variable | keystore.properties key | Notes |
| --- | --- | --- |
| `EXTENSION_KEYSTORE` | `storeFile` | Path to `.p12` / `.jks`; relative paths resolve against `extensions-repo/` |
| `EXTENSION_KEYSTORE_PASSWORD` | `storePassword` | Keystore password |
| `EXTENSION_KEY_ALIAS` | `keyAlias` | Key alias, e.g. `voyager-extensions` |
| `EXTENSION_KEY_PASSWORD` | `keyPassword` | Optional; defaults to the keystore password |

PowerShell example:

```powershell
$env:EXTENSION_KEYSTORE = "C:\keys\voyager-extensions.p12"
$env:EXTENSION_KEYSTORE_PASSWORD = "your-keystore-password"
$env:EXTENSION_KEY_ALIAS = "voyager-extensions"
$env:EXTENSION_KEY_PASSWORD = "your-key-password"
```

Bash example:

```bash
export EXTENSION_KEYSTORE="$HOME/keys/voyager-extensions.p12"
export EXTENSION_KEYSTORE_PASSWORD="your-keystore-password"
export EXTENSION_KEY_ALIAS="voyager-extensions"
export EXTENSION_KEY_PASSWORD="your-key-password"
```

Never commit `keystore.properties`, `*.p12`, `*.jks`, `*.keystore`, or
passwords. `extensions-repo/.gitignore` excludes them, plus `dist/` and
`build/`.

## 2. Build, sign and index

From the repository root:

```bash
python extensions-repo/scripts/build_and_sign.py
python extensions-repo/scripts/generate_index.py
```

`build_and_sign.py` runs the standalone Gradle wrapper for both release APKs,
zipaligns each unsigned APK, signs it with `apksigner` (v1/v2/v3 enabled,
v4 disabled), verifies it, copies it to `extensions-repo/dist/apks/`, and writes
the common fingerprint to `dist/signer-sha256.txt`. It does not print or store
passwords.

`generate_index.py` reads each module's `extension.properties`, hashes the
signed APKs, verifies the required app fields, and writes:

- `extensions-repo/dist/index.json` (pretty-printed)
- `extensions-repo/dist/index.min.json` (minified copy for static hosting/CDNs)

The default base URL is `https://lucifer11144.github.io/Untitled`; override it
with `EXTENSIONS_REPO_BASE_URL` or `--base-url`:

```bash
python extensions-repo/scripts/generate_index.py --base-url https://lucifer11144.github.io/Untitled
```

Use `--base-url ""` if you want relative `apkUrl` values (`apks/...`) and will
host the `dist/` directory at whatever HTTPS origin/path serves `index.json`.

## 3. Print the Trusted APK signer SHA-256

After building, print the saved fingerprint (needs no keystore or passwords):

```bash
python extensions-repo/scripts/build_and_sign.py --print-signer
```

That prints only the 64-character uppercase hex digest, for example:

```text
67B8406ABBB27DBD64DCA92EFEE12B270FA69B127E81F161245A83B78CF0C116
```

The first run with your own keystore prints a different fingerprint; use that
one. You can also read it directly with the Android SDK:

```bash
# Linux/macOS
"$ANDROID_HOME/build-tools/36.0.0/apksigner" verify --print-certs extensions-repo/dist/apks/railradar-1.0.0.apk
```

```powershell
# Windows PowerShell
& "$env:ANDROID_HOME\build-tools\36.0.0\apksigner.bat" verify --print-certs extensions-repo\dist\apks\railradar-1.0.0.apk
```

Look for `Signer #1 certificate SHA-256 digest:`. The app accepts the digest
with or without uppercase; both APKs must show the same value.

## 4. Paste the repository URL into Voyager

With the default GitHub Pages deployment, the exact repository URL is:

```text
https://lucifer11144.github.io/Untitled
```

In the app: **Extensions → Repositories (storage icon) → HTTPS repository URL**,
paste the URL above, paste the fingerprint from `--print-signer` into
**Trusted APK signer SHA-256**, and choose **Add repository**, then refresh.

The app appends `/index.json` when the URL does not already end with it, so
`https://lucifer11144.github.io/Untitled/index.json` is also accepted. Do not
add a trailing slash. If you host `dist/` at a different HTTPS path or custom
domain, generate the index with that base URL and paste the same base URL into
the dialog.

## 5. Publish with GitHub Actions (GitHub Pages)

The workflow is at `.github/workflows/publish-extensions.yml` (GitHub only
reads workflows from the repository root `.github/workflows/`). It runs on
manual `workflow_dispatch` or tags matching `extensions-v*`, builds/signs the
APKs, generates the indexes, uploads `extensions-repo/dist` as the Pages
artifact, and deploys it.

One-time setup:

1. Add these repository **Actions secrets**:
   - `EXTENSION_KEYSTORE_BASE64` — base64 of the `.p12`/`.jks` file
   - `EXTENSION_KEYSTORE_PASSWORD`
   - `EXTENSION_KEY_ALIAS`
   - `EXTENSION_KEY_PASSWORD`
2. Create the base64 value locally, for example:

   ```bash
   # Linux
   base64 -w0 ~/keys/voyager-extensions.p12
   # macOS
   base64 -i ~/keys/voyager-extensions.p12
   ```

   ```powershell
   # Windows PowerShell
   [Convert]::ToBase64String([IO.File]::ReadAllBytes("C:\keys\voyager-extensions.p12"))
   ```

3. In **Settings → Pages → Build and deployment**, choose **GitHub Actions**
   as the source (the workflow also requests Pages enablement).
4. Optional: add repository variable `EXTENSIONS_REPO_BASE_URL` if your Pages
   URL differs (custom domain, renamed repository, or fork). Otherwise the
   workflow uses `https://<owner>.github.io/<repo>`.
5. Trigger the workflow manually or push a tag such as:

   ```bash
   git tag extensions-v1.0.0
   git push origin extensions-v1.0.0
   ```

The workflow summary shows the signer SHA-256 and repository URL. The
temporary decoded keystore is created with mode `0600` under `$RUNNER_TEMP` and
deleted in an `always()` step. No keystore or password is written into the
artifact or checked into git.

### Local static hosting / other hosts

`dist/` is a plain static directory: copy its contents to any HTTPS static
host, GitHub Pages branch, object storage bucket, or CDN so that:

- `<base>/index.json` (and optionally `<base>/index.min.json`) is reachable
- `<base>/apks/<id>-<version>.apk` matches each `apkUrl`
- the host serves files without forcing downloads on the JSON files

The app only accepts `https://` repository URLs, so plain local `http.server`
is useful only for inspecting the files in a browser, not for installing in
the app.

## Publishing an update

1. Edit `extension.properties` for the module: bump `version` and increase
   `versionCode` (never reuse a `versionCode` for a changed APK).
2. Optionally update `name`, `description`, `homepage`, or `baseUrl`.
3. Re-run `build_and_sign.py` and `generate_index.py`.
4. Publish `dist/` (or run the workflow). The app compares `versionCode` and
   shows **Update** when a newer one is available. Keep using the same
   keystore so the pinned signer continues to match.

## Adding another extension

1. Copy `extensions/railradar/` to `extensions/<new-id>/`, update its
   `extension.properties`, package/namespace, factory class, and source.
2. Add the module path to `include(...)` in `settings.gradle.kts`; the shared
   root build configuration detects every `:extensions:*` module.
3. Rebuild and regenerate the index; every APK in the repository must be signed
   by the same key (the build script enforces this).

## Security notes

- Only publish APKs built from this repo with the protected release keystore.
- The app pins the repository's signer SHA-256 at add time, and also checks the
  APK's own signer against the index. Rotating keys requires users to remove
  and re-add the repository with the new fingerprint.
- There is no reflection/loader bypass or runtime security relaxation in this
  pipeline; it produces ordinary signed APKs for the host's existing
  verification flow.
