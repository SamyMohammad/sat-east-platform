# Lane G story A4: Turnstile captcha in a WebView (Android, iOS-ready)

## Context
Supabase checks a Cloudflare Turnstile token on sign-in, sign-up and password reset. The web build has the widget. Every other build uses `createCaptcha` from `turnstile_captcha_stub.dart`, which returns `NoCaptcha`, so the app sends no token and GoTrue answers `captcha_failed`. Nobody can sign in from Android while the Supabase CAPTCHA setting is on.

**Goal:** the mobile build shows the same challenge in a WebView and hands its token to the three existing auth forms through the existing `Captcha` / `CaptchaController` interface.

Spec: `docs/superpowers/specs/2026-12-10-android-play-store-design.md` (A4, decisions 5 and 13). Setup: `docs/setup/auth.md`, `docs/setup/android.md`.

**In scope:** the captcha page, the native captcha view, one new public build value (`WEB_APP_URL`), the Android release workflow, tests and docs.

**Out of scope:**
- changes to the auth screens, `AuthCubit`, the auth data layer, or web captcha behaviour;
- native deep links for the reset email (`docs/setup/auth.md` §0 defers them);
- a connectivity package or automatic retry when the network returns;
- an iOS build or device check (the code supports iOS; nothing builds it yet);
- the privacy page and Data safety text (A6).

**Server contract:** none. No migration, RPC, grant, RLS or Edge Function change. The token goes to GoTrue as `captchaToken`, as it does today. `captcha_failed` is already mapped.

## Decisions
| # | Decision |
|---|---|
| A4-1 | **`webview_flutter` plus a small hosted page**, not a Turnstile package. Comparison below. |
| A4-2 | The page ships inside the web client: `apps/client/web/app-captcha/`, served at `<web app URL>/app-captcha/`. Its hostname is the web app's own, so Turnstile's hostname check sees the same host as on the web. **No extra hostname in Cloudflare**, and web and app share one site key, as decision 5 requires (Supabase holds one CAPTCHA secret per project). |
| A4-3 | New public define `WEB_APP_URL` (the web app's origin). It has no default. With a site key but no valid URL the form shows the failed state and reports it. It never falls back to "no captcha". |
| A4-4 | The site key and theme go in the **query string**, with an attempt counter. A fragment is wrong here: reloading the same URL with a fragment can be treated as a same-document navigation, so Retry would do nothing. The site key is public. |
| A4-5 | Token hand-off: the page posts JSON over a JavaScript channel named `CaptchaBridge`, and Dart calls `setToken`. The token is never logged, stored, put in a URL or sent to `ErrorReporter`. |
| A4-6 | Failed state: the web copy ("The security check didn't load." + "Try again"), extracted to a shared widget. Retry is manual. |
| A4-7 | The page scales itself down when the slot is narrower than 300 px. At a 360 dp phone the slot is 296 px (see facts). `compact` (150×140) would change the form height for a 4 px shortfall. |
| A4-8 | Third-party cookies are turned on for this WebView on Android, as Cloudflare's mobile guide shows. The default is off. This needs `webview_flutter_android` as a direct dependency (already transitive). |

### Package comparison (pub.dev, 2026-12-12)
| Option | Latest stable | Needs | Verdict |
|---|---|---|---|
| **`webview_flutter`** (flutter.dev) | 4.14.1, 2026-07-07; android 4.14.1, 2026-08-28 | Dart ^3.10 / Flutter ≥3.38; android impl Dart ^3.12 / Flutter ≥3.44 | **Chosen.** Official, 4.6M downloads a month. Resolves on our pin. |
| `cloudflare_turnstile` | 3.8.1, 2026-07-29 | Dart ^3.5, `flutter_inappwebview ^6.1.5` | Rejected. Single community package. Its WebView engine's last stable release is 6.1.5 (2024-10-08), only betas since. Defaults `baseUrl` to `http://localhost/`. Brings a large plugin for one widget. |
| `flutter_turnstile` | 1.2.0, 2024-07-30 | `webview_flutter_android ^3.16.4` | Rejected. Abandoned, and blocks the current Android implementation. |

Inline HTML through `loadHtmlString(baseUrl:)` was also considered. It avoids a deploy step, but the spec names a package or a hosted page, and Cloudflare documents only a loaded page. Keep it as the fallback if the hosted page fails on real devices.

**SDK check (done):** `flutter pub add webview_flutter` on this repo's `pubspec.yaml` and lockfile with Flutter 3.44.1 / Dart 3.12.1 added exactly four packages and moved nothing else:
```text
webview_flutter 4.14.1
webview_flutter_android 4.14.1
webview_flutter_platform_interface 2.15.1
webview_flutter_wkwebview 3.26.2   (3.27.x needs Dart 3.13 / Flutter 3.47: the #121 trap)
```
`flutter build apk --flavor dev --debug` also builds in a scratch copy with the plugin registered, so AGP 9.0.1 with `android.builtInKotlin=false` is fine. The first run failed in `:app:packageDevDebug` with no root cause in the output. Two reruns of the same tree passed, so treat that failure as local and rerun before investigating. A release (R8) build was not tried; the staging APK workflow covers it.

## Key facts (verified at `a6a4649`)
Paths are under `apps/client/` unless they start with `docs/` or `.github/`.
- **Interface:** `lib/core/captcha/captcha.dart`. `CaptchaController` L5-39: `setToken`, `bindView`, `unbindView`, `reset` (clears the token, then calls the bound view). `Captcha` L42-47: `enabled`, `buildView`. `NoCaptcha` L50.
- **Switch:** `lib/core/captcha/turnstile_captcha.dart` exports the stub, or `turnstile_captcha_web.dart` when `dart.library.js_interop` exists. The only caller of `createCaptcha` is `lib/core/di/injection.dart:151`, a lazy singleton. `ExternalLinkLauncher` (L149) and `ErrorReporter` (L152) are registered next to it.
- **Web view to match:** `turnstile_captcha_web.dart`. 300×65 (L59-60), language `en`, `expired-callback` / `timeout-callback` / `error-callback` all clear the token, failed row at L175-186. Script timeout is 20 s (`lib/core/web/script_loader.dart`).
- **Screens need no change:** `sign_in_screen.dart` L51 and L59-67, `forgot_password_screen.dart` L32-34 and L49-56, `sign_up_screen.dart` L70 and L83-86. Each keeps submit off until there is a token, passes it, then calls `reset()` whatever the outcome.
- **Error copy exists:** `captcha_failed` in `supabase_error_mapper.dart:17` and `auth_copy.dart:15`.
- **Slot width:** `lib/shared/widgets/app_auth_card.dart` pads by `AppSpace.s4` (16) outside and again inside the card, whose theme margin is zero. At 360 that leaves 360 − 32 − 32 = **296**, below Turnstile's 300 minimum. The column stretches its children, so a `SizedBox(width: 300)` becomes 296. The web view has the same 4 px shortfall; leave it.
- **Env:** `lib/core/env/env.dart` has `turnstileSiteKey` and `landingUrl`, but no web app URL.
- **Android:** `INTERNET` is already in the main manifest. Flutter's default `minSdk` is 24, which is what the plugin needs. Our `gradle.properties` sets `android.builtInKotlin=false` with AGP 9.0.1. iOS target 13.0 matches the plugin's.
- **CSP fits the page:** `web/_headers` applies to every path. It allows `challenges.cloudflare.com` in `script-src`, `connect-src` and `frame-src`, and inline styles. It has no `'unsafe-inline'` for scripts, so **the page's script must be its own file**. `X-Frame-Options: DENY` is fine, because the WebView loads the page top-level.
- **Pages routing (checked on staging):** an unknown path such as `/nope/` answers 200 with the Flutter app, not 404. If the captcha page is not deployed yet, the WebView loads the whole web app. Only the missing `ready` message reveals that, so the 20 s watchdog is required.
- **Workflow:** `.github/workflows/android-release.yml` builds both env files with `jq` (prod and staging jobs) and already passes `TURNSTILE_SITE_KEY`.
- **GitHub variables (checked):** repo level has `CF_PAGES_PROJECT=sat-staging` and `STAGING_TURNSTILE_SITE_KEY`. The `android-release` environment has only `PROD_SUPABASE_URL` and `PROD_PUBLISHABLE_KEY`. `CF_PAGES_PROJECT_PROD=sat-prod` is in the `production` environment only, so the Android workflow can't read it. `https://sat-prod.pages.dev` does not answer yet.
- **Plugin behaviour (read in 4.14.1 source):**
  - The Android controller turns on DOM storage and multiple windows by default. JavaScript must be enabled.
  - `onNavigationRequest` fires on Android for main-frame navigations only, and also for `target=_blank` links. On iOS it fires for iframes too, and for our own `loadRequest`.
  - `onHttpError` gives only `request.uri` and the status code, and fires for subresources.
  - `AndroidWebViewCookieManager.setAcceptThirdPartyCookies(controller, true)` takes the `AndroidWebViewController` from `controller.platform`.
- **Cloudflare facts:** a token lives 300 s and is single-use. `refresh-expired`, `refresh-timeout` and `retry` default to `auto` (retry every 8 s). Don't set a custom user agent: a change mid-session fails the challenge.

## Page ↔ app contract
```text
GET <WEB_APP_URL>/app-captcha/?sitekey=<key>&theme=light|dark&attempt=<n>

page -> app, one JSON string per message on window.CaptchaBridge.postMessage:
  {"type":"ready"}                  widget rendered
  {"type":"token","token":"..."}    challenge solved
  {"type":"expired"}                token expired, or interactive challenge timed out
  {"type":"error","code":"110200"}  Turnstile error code, or "script" / "render" / "sitekey"
  {"type":"unsupported"}            browser not supported by Turnstile

app -> page:
  window.captchaReset()             clears and re-runs the widget
```

## Tasks
Run in order; 1 and 2 may run in parallel. The implementer writes tests first and never commits. Test names start with `A4:`.

**1. The hosted page**

Files:
- create `apps/client/web/app-captcha/index.html`
- create `apps/client/web/app-captcha/app-captcha.js`
- edit `apps/client/web/_headers`
- create `apps/client/test/core/captcha/app_captcha_page_test.dart`

Behaviour:
- `index.html`: `lang="en"`, `viewport` `width=device-width, initial-scale=1`, `robots` `noindex`, title "Security check", transparent background, zero margin, no scroll, one `<div id="widget">`, and `<script src="app-captcha.js" defer>`. No inline script and no inline event handlers.
- `app-captcha.js`:
  - Reads the query. Accepts `sitekey` only if it matches `^[0-9A-Za-z_-]{10,100}$`, else posts `error`/`sitekey`. `theme` is `dark` only when it equals `dark`, else `light`.
  - Adds `https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit`. On `onerror`, posts `error`/`script`.
  - On load, calls `turnstile.render` with `language: 'en'`, the theme, and all callbacks. Leaves refresh and retry at `auto`. Posts `ready` after `render` returns; posts `error`/`render` if it throws.
  - `callback` → `token`. `expired-callback` and `timeout-callback` → `expired`. `error-callback` → `error` with the code, and returns `true`. `unsupported-callback` → `unsupported`.
  - Scale: `min(1, window.innerWidth / 300)` as a CSS transform on `#widget`, origin top left, recomputed on `resize`.
  - Defines `window.captchaReset`, a no-op until the widget exists.
  - `post()` does nothing when `window.CaptchaBridge` is missing, so the page opens in a normal browser. It never writes to the console.
- `_headers`: add `/app-captcha/*` with `Cache-Control: no-cache`, next to the other non-overlapping blocks. Do not touch the CSP.

Tests (read the files from disk on the VM):
- the page has no inline script body and no `on*=` attribute;
- every script URL in the page and the JS is same-origin or `https://challenges.cloudflare.com`;
- the JS contains each message type of the contract, plus `CaptchaBridge` and `captchaReset`;
- `_headers` has the `/app-captcha/*` block, and its CSP still lists `https://challenges.cloudflare.com` in `script-src`, `connect-src` and `frame-src`.

Accept: opened in Chrome from a static server (see Verification), key `1x00000000000000000000AA` renders and solves; a 296 px wide viewport shows the whole widget with no scrollbar.

**2. Dependencies and build value**

Files:
- `apps/client/pubspec.yaml`, `apps/client/pubspec.lock`
- `.github/dependabot.yml`
- `apps/client/lib/core/env/env.dart`
- `apps/client/env/dev.example.json`, `staging.example.json`, `prod.example.json`
- `.github/workflows/android-release.yml`

Behaviour:
- Add `webview_flutter: ^4.14.1` and `webview_flutter_android: ^4.14.1`; dev dependency `webview_flutter_platform_interface: ^2.15.1`. Use `flutter pub add` with Flutter 3.44.1. The lock diff must show only the four packages above. Anything else moving is a stop.
- Dependabot: ignore `webview_flutter_wkwebview` `>=3.27.0`, with a comment in the style of the `lottie` entry (needs Dart 3.13).
- `Env.webAppUrl`: `String.fromEnvironment('WEB_APP_URL')`, with a doc comment: public, origin only, used by the mobile captcha.
- Env examples: `"WEB_APP_URL"` = `""` in dev, `"https://sat-staging.pages.dev"` in staging, `"https://<prod web host>"` in prod.
- Workflow, staging job: `WEB_APP_URL: https://${{ vars.CF_PAGES_PROJECT }}.pages.dev`. Prod job: `WEB_APP_URL: ${{ vars.PROD_WEB_APP_URL }}`. Add both to the `jq` objects.
- In both jobs, before the build:
  - site key set and `WEB_APP_URL` not matching `^https://[A-Za-z0-9.-]+/?$` → `::error::`, exit 1;
  - site key empty → `::warning::` that sign-in will fail if the Supabase CAPTCHA is on.
- `ci.yml` and `deploy-prod.yml` stay as they are: web builds don't use `WEB_APP_URL`.

Accept: `flutter pub get` leaves the lock unchanged; analyze is clean.

**3. Message parsing and page URL** (pure Dart)

Files:
- create `apps/client/lib/core/captcha/turnstile_page.dart`
- create `apps/client/test/core/captcha/turnstile_page_test.dart`

Behaviour:
- `sealed class TurnstileMessage` with `TurnstileReady`, `TurnstileToken(token)`, `TurnstileExpired`, `TurnstileError(code)`, `TurnstileUnsupported`, and `static TurnstileMessage? parse(String raw)`. Bad JSON, a non-object, an unknown type, or an empty or non-string token returns null. `TurnstileToken.toString()` must not contain the token.
- `TurnstileError.isConfiguration` is true for `110100`, `110110`, `110200`, `400020`, `400021`, `400070` and `sitekey`: retrying can't help. `TurnstileError.isFatal` is true for those and for `script`, `render` and `200100` (wrong clock or cached challenge: Cloudflare lists it as not retried, so without the failed row the user would be stuck). All other codes (`110600`, `110620`, `200500`, `300*`, `600*`) are not fatal: the widget stays and Turnstile retries.
- `Uri? captchaPageUri({required String webAppUrl, required String siteKey, required bool dark, required int attempt, bool allowLocalHttp = kDebugMode})`. Requires `https` and a host. `http` is allowed only when `allowLocalHttp` is true and the host is `localhost` or `127.0.0.1`. A trailing slash is fine. Otherwise null.

Tests: each message type; each malformed case; the fatal / non-fatal / configuration table; the `toString` rule; URL cases (https, trailing slash gives exactly `/app-captcha/` and not `//app-captcha/`, empty, `http` remote rejected, localhost allowed only with the flag, attempt changes the URL, key is encoded).

**4. Native captcha view** (after 2 and 3)

Files:
- create `apps/client/lib/core/captcha/turnstile_captcha_native.dart`
- create `apps/client/lib/core/captcha/captcha_load_failed.dart`
- edit `apps/client/lib/core/captcha/turnstile_captcha.dart`, `turnstile_captcha_web.dart`
- delete `apps/client/lib/core/captcha/turnstile_captcha_stub.dart`
- edit `apps/client/lib/core/di/injection.dart`
- create `apps/client/test/core/captcha/fake_webview_platform.dart`, `turnstile_captcha_native_test.dart`

Factory, same signature in both files:
```dart
Captcha createCaptcha(
  String siteKey, {
  String webAppUrl = '',
  ErrorReporter reporter = const NoopErrorReporter(),
  ExternalLinkLauncher openLink = launchExternalLink,
})
```
- `turnstile_captcha.dart` exports the native file by default and the web file when `dart.library.js_interop` exists. The web file ignores the three new parameters and keeps its behaviour.
- The native factory returns `NoCaptcha` for an empty key, or when `defaultTargetPlatform` is not Android or iOS (desktop has no WebView plugin here). Otherwise it returns `TurnstileWebViewCaptcha`, which also takes `DateTime Function() now` (default `DateTime.now`) for tests.
- `injection.dart` passes `Env.webAppUrl`, `getIt<ErrorReporter>()` and `getIt<ExternalLinkLauncher>()`.
- `CaptchaLoadFailed({required VoidCallback onRetry})`: the `Wrap` from `turnstile_captcha_web.dart` L175-186, unchanged, used by both views.

View states, `loading` → `ready` → `failed`:

| Event | Result |
|---|---|
| first build | bind the controller; start the page (needs `Theme`, so start from `didChangeDependencies`, once) |
| invalid page URL | `failed`, report once (`AppError(ErrorCodes.captchaFailed, 'web app url')`) |
| `ready` | `ready`, cancel the watchdog. Also accepted after a watchdog failure, so a slow network heals itself |
| `token` | `setToken(token)`, remember the time received |
| `expired` | `setToken(null)`; Turnstile refreshes itself |
| non-fatal `error` | `setToken(null)`, keep the widget |
| fatal `error`, `unsupported` | `setToken(null)`, `failed`. Report `isConfiguration` codes once per view: the code only |
| main-frame load error (`isForMainFrame != false`), or HTTP ≥ 400 whose request path is the page's path | `setToken(null)`, `failed` |
| no `ready` in 20 s | `failed` |
| exception while creating or configuring the WebView | `failed` |
| "Try again" | `loading`, attempt + 1, load the new URL, restart the watchdog |
| `controller.reset()` | `ready`: `runJavaScript('window.captchaReset()')`, and if that throws, reload with attempt + 1. `loading` or `failed`: nothing |
| app resumes and the token is 300 s old or more | `controller.reset()`. Timers can be suspended in the background, so `expired` may arrive late |
| dispose | cancel the watchdog, remove the observer, unbind, load `about:blank` so the page stops refreshing |

Every callback checks `mounted` first, because the form disposes its `CaptchaController`.

WebView setup, in this order: JavaScript on; transparent background; on Android, third-party cookies on (`controller.platform is AndroidWebViewController`); add channel `CaptchaBridge`; set the navigation delegate; load the page. Leave the user agent alone.

Navigation rule:
- not main frame → allow (Turnstile's iframes);
- the page's own scheme, host, port and path, or `about:blank` → allow;
- an `https` URL on `cloudflare.com` or a subdomain (the widget's Privacy and Help links) → block, open with `openLink`;
- anything else → block.

Layout: `SizedBox` 300×65 with the `WebViewWidget` while `loading` or `ready`; `CaptchaLoadFailed` when `failed`. Default gesture handling: taps reach the widget, drags scroll the form.

Tests (`FakeWebViewPlatform` records calls and lets the test fire messages and errors; set `WebViewPlatform.instance`; no real network or timers):
- factory: empty key → `NoCaptcha`; Windows → `NoCaptcha`; Android and iOS with a key → enabled;
- the channel and delegate are set before the first load; the URL has the key, theme and attempt;
- `token` enables the controller; `expired` and a non-fatal error clear it and keep the widget;
- each route to `failed`: fatal code, `unsupported`, main-frame error, HTTP 404 on the page, watchdog, empty URL, setup exception;
- a subresource HTTP error and an iframe load error do not fail the view;
- "Try again" loads attempt 2, and a later `ready` shows the widget;
- a late `ready` after the watchdog recovers;
- `reset()` runs the script when ready, reloads when the script throws, does nothing when failed;
- resume: token age 299 s kept, 300 s reset;
- the navigation table, including a blocked `http` link and a look-alike host such as `cloudflare.com.evil.test`;
- a configuration code is reported once, `200100` is not reported, and no reported value contains the token;
- a message after dispose does nothing.

The fake's controller is not an `AndroidWebViewController`, so the cookie call is skipped in tests and checked on the emulator.

**5. Form check with the native view** (after 4)

Files:
- create `apps/client/test/features/auth/presentation/screens/native_captcha_screens_test.dart`
- edit `apps/client/android/app/src/debug/AndroidManifest.xml`

Behaviour and tests:
- With `pumpAuthScreen(captcha: ...)` from `auth_screen_harness.dart` and the fake platform, for each of sign-in, sign-up and forgot-password: submit is off; a `token` message turns it on; submitting passes the token to the cubit and runs the reset script.
- At 360×800 each screen has no overflow in `ready` and in `failed`.
- Do not edit the three screens. If a test seems to need that, stop and report.
- Debug manifest: add `<application android:usesCleartextTraffic="true"/>`, so an emulator can load the page from a local server. Debug builds only; the main manifest must not change.

**6. Docs**
- `docs/setup/auth.md`, Captcha section:
  - drop "(web build only)"; explain that the mobile app loads `/app-captcha/` from the web app's host, so the widget needs no extra hostname;
  - add `WEB_APP_URL` next to `TURNSTILE_SITE_KEY`, and the rule that the web deploy with the page goes out **before** an app build that uses it;
  - note: don't remove the web hostname from the widget, or both web and app sign-in stop;
  - error `110200` in Sentry means the hostname is missing from the widget.
- `docs/setup/android.md` §2: `PROD_WEB_APP_URL`, and `PROD_TURNSTILE_SITE_KEY` must equal the web build's key.
- `docs/05-system-architecture.md` §6 (around L137): add `WEB_APP_URL` to the public client values.
- Spec: an "A4 decisions" table with A4-1..A4-8. A note on the A6 row: the privacy page and Data safety form should mention the Turnstile check (`apps/landing/privacy.html:51` lists Cloudflare only for hosting, video and backups).
- `docs/STATUS.md`, by the router after the merge (not in this PR; parallel lanes do the same): lane G A1–A3 merged, A4 state, next A5.

Then `/flutter-code-quality:review-gate` → `/flutter-code-review` → offer the `code-reviewer` agent. PR title: `feat(android): A4 Turnstile captcha in a WebView (AUTH-01)`.

## Owner and router steps
Staging needs nothing new: its site key variable exists and the widget already lists `sat-staging.pages.dev` (`docs/setup/auth.md`).

For prod, all part of the already open "prod Turnstile site key" item in STATUS and needed before A7:
1. **Owner, Cloudflare dashboard → Turnstile:** add a prod widget, Managed mode, with the prod web hostname (`sat-prod.pages.dev`, or the real host if Pages assigns another). Do not add `localhost`.
2. **Owner, Supabase `sat-prod`:** enable CAPTCHA with that widget's secret key.
3. **Router, GitHub:** set `PROD_TURNSTILE_SITE_KEY` in both the `production` and `android-release` environments, and `PROD_WEB_APP_URL` in `android-release`.
4. **Order:** deploy the prod web app first, then build the Android app.

## Verification
From `apps/client`:
```bash
dart format <changed files>          # never repo-wide
flutter analyze --fatal-infos
flutter test -j 1 test/core/captcha test/core/di test/features/auth
flutter build web --release --dart-define-from-file=env/dev.json
bash ../../scripts/secret-grep.sh build/web
test -f build/web/app-captcha/index.html && test -f build/web/app-captcha/app-captcha.js
flutter build apk --flavor dev --debug --dart-define-from-file=env/dev.json
```
CI runs no pgTAP for this story and no Android build on PRs, so the local APK build is the only Android compile check.

**Before merge, Android emulator at 360 dp** (an AVD exists on this machine). In `env/dev.json` (not committed) set `WEB_APP_URL` to `http://localhost:8080` and `TURNSTILE_SITE_KEY` to a Cloudflare test key; test keys work on any host. The file also needs a real Supabase URL and publishable key (copy staging's public values from the repo variables), or the app stops at its configuration check. These steps test the form up to submit: a server with CAPTCHA on rejects test tokens with `captcha_failed`, which is the expected banner.
```bash
python -m http.server 8080 --directory web
adb reverse tcp:8080 tcp:8080
flutter run --flavor dev --dart-define-from-file=env/dev.json
```
1. `1x00000000000000000000AA`: the widget is whole, and submit turns on for all three forms.
2. `3x00000000000000000000FF`: the interactive challenge can be tapped, and the form still scrolls.
3. `2x00000000000000000000AB`: submit stays off and the app does not crash.
4. Server stopped: the failed row shows. Start it, tap "Try again", and it recovers.
5. Airplane mode before opening the form, then off and "Try again": recovers. Airplane mode after a token: submit gives the normal network error.
6. The staging site key on `localhost`: error `110200`, the failed row, no endless loading.
7. The widget's Privacy link opens the browser and the app stays on the form.
8. Light and dark themes.

**After merge, on a real phone.** CI deploys the page to staging. Check that `https://sat-staging.pages.dev/app-captcha/` shows the captcha page and not the Flutter app. Then run *Android release* → staging APK:
1. Sign up, sign in and request a reset with the real staging widget. This is the first end-to-end proof of the hostname check and the enforced CSP inside a WebView, so A4 is done only when it passes.
2. A wrong password, then a second attempt: the widget resets and the second token is accepted.
3. Leave the app in the background for six minutes with a solved challenge, return and sign in.
4. Web sign-in still works.

## Risks
- **Real challenge in a WebView.** Cloudflare may score WebViews more strictly than browsers. Test keys can't show this; only the staging check can. If it fails: check cookies and user agent first, then try the inline HTML fallback.
- **Old web deploy.** The app depends on a page hosted by the web app. A web rollback past this PR breaks app sign-in. The watchdog turns that into the failed row.
- **Old Android System WebView.** Turnstile posts `unsupported` and the user sees the failed row. No special copy for now.
- **`webview_flutter_wkwebview` 3.27+** needs Dart 3.13. The Dependabot ignore covers it until the SDK bump.
- **Shared files** with other lanes: `pubspec.yaml`, `pubspec.lock`, `injection.dart`, `env.dart`. Merge `main` before the PR and re-run `flutter pub get`.
- **Open Dependabot PRs touch the same files:** #146 (`pubspec.yaml`, `pubspec.lock`) and #145 (`android-release.yml`). If either merges first, take `main`'s version, run `flutter pub add` again and compare the lock with the new `main`, so "only four packages" still means something.
