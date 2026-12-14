# Android release setup (lane G, A1)

App id `com.elmenshawy.math` (flavors add `.dev` / `.staging`). Workflow: `.github/workflows/android-release.yml`.

## 1. Upload keystore
Run once from the repo root (needs `keytool` and an authenticated `gh`):

```powershell
scripts\android-keystore.ps1
```

It creates `%USERPROFILE%\sat-android-upload\upload.jks` (RSA 4096, alias `upload`) plus `README.txt`, creates the `android-release` GitHub environment and sets its secrets: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.
**Move the folder to a password manager, then delete it.** This is only the *upload* key; Play App Signing holds the real signing key, so a lost upload key can be reset through Play support.

## 2. Environment config (`android-release`)
Secrets above, plus (optional now):
- `SENTRY_AUTH_TOKEN` (secret) and `SENTRY_ORG` (var, repo-level): symbol upload is skipped with a notice if missing.
- `PLAY_SERVICE_ACCOUNT_JSON` (secret) and `PLAY_UPLOAD_ENABLED=true` (var): enables the Play internal-track upload. Leave off until the first manual upload (section 4).

Vars: staging uses the repo-level `STAGING_*` vars. Prod reads `PROD_SUPABASE_URL` and `PROD_PUBLISHABLE_KEY` from this environment (copied from `production`; re-copy when `sat-prod` is restored), plus `PROD_SENTRY_DSN`, `PROD_POSTHOG_KEY`, `PROD_TURNSTILE_SITE_KEY` and `PROD_WEB_APP_URL` (the prod web app origin, `https://host`) when they exist. `PROD_TURNSTILE_SITE_KEY` must equal the key of the prod web build, and the prod web app with `/app-captcha/` must be deployed before the AAB is built. The workflow fails when a site key is set without a valid `PROD_WEB_APP_URL`. Staging derives its web origin from the repo var `CF_PAGES_PROJECT`. `STAGING_POSTHOG_KEY` may be empty.

## 3. Building
- **Staging APK:** Actions → *Android release* → Run workflow on `main`. Artifact `android-staging-*` (installable, signed with the upload key). `versionName` `0.0.<run>`.
- **Prod AAB:** push a tag `android-vX.Y.Z`. Obfuscated build; symbols and obfuscation map go to Sentry; AAB, `mapping.txt`, `obfuscation.json` and `build/symbols` are kept 90 days as an artifact. `versionCode` is the run number.
- Local release build: copy nothing; with no key it signs with the debug key. To sign locally create `apps/client/android/key.properties` (gitignored) with `storeFile`, `storePassword`, `keyAlias`, `keyPassword`.

## 4. First Play upload
Play Console → create the app `com.elmenshawy.math` → enable Play App Signing → upload the first AAB manually to the internal track. After that, create a Play API service account with release access, store its JSON as `PLAY_SERVICE_ACCOUNT_JSON`, and set `PLAY_UPLOAD_ENABLED=true`.

## Unverified until the first CI run
Exact names `app-prod-release.aab` and `build/symbols/app.android-arm64.symbols`, and whether `dart-symbol-map upload` accepts Flutter's obfuscation map. Fix in the workflow if the first run says otherwise.
