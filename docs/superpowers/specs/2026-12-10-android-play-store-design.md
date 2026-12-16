# Android on Google Play: access app launch plan

**Date:** 2026-12-10 · **Status:** Approved by owner (grilling session 2026-12-10) · **Related:** [ADR-006](../../adr/ADR-006-distribution-app-stores.md), [ADR-008](../../adr/ADR-008-observability-push-appcheck.md), [prod readiness](2026-11-21-prod-readiness-design.md), [payments](2026-12-07-pay-manual-transfer-design.md)

## Goal

Publish the Flutter client on Google Play as a student **access app** (see `docs/14`), after the web beta is live. Android only; iOS later.

## Gaps found on `main` (2026-12-10)

| Gap | Where |
|-----|-------|
| Video does not play off the web: non-web builds get `VideoEngineStub` (returns `unsupported`) | `features/video/data/services/video_engine_stub.dart` |
| Turnstile captcha is a stub off the web; with Supabase CAPTCHA on in prod every sign-in / sign-up / reset from Android fails with `captcha_failed` | `core/captcha/turnstile_captcha_stub.dart`, `docs/setup/auth.md` |
| Release manifest has no `INTERNET` permission (only debug/profile have it) | `android/app/src/main/AndroidManifest.xml` |
| Release build signed with the debug key | `android/app/build.gradle.kts` |
| `applicationId` is the placeholder `dev.sateast.sat_east_client` (TODO) | same |
| Activation screen and "buy / activate" copy are not behind `ENABLE_PURCHASE` | `features/activation`, `home_copy`, `course_map_copy`, `catalogue_copy` |
| No self-service account deletion; `admin_delete_student` refuses students with orders (`orders.user_id` is `on delete restrict`) | `20261125110000_p3_admin_delete_student.sql` |
| `sat-prod` is paused with no secrets | `docs/STATUS.md` |

## Decisions

1. **Timing:** web beta first; Android follows right after. The owner's Play account is personal but created before Nov 2023, so the 12-tester / 14-day closed-test rule does not apply.
2. **Access app (ADR-006 accepted):** no prices, buy buttons, activation-code screen or copy that points to buying, on Android. A student with no enrollment sees a neutral message (`No active courses on this account`). Purchase and activation stay on the web.
3. **Students only:** teacher, assistant and admin roles get one screen on Android: "Please use the website for the teacher area" + sign out.
4. **Video:** a `NativeVideoEngine` behind the existing `VideoEngine` interface using `video_player` (ExoPlayer plays the same AES-128 HLS from R2), with `FLAG_SECURE` (`screen_protector`) and the moving watermark. Managed DRM stays a later option.
5. **Captcha:** Cloudflare Turnstile rendered in a WebView on Android (package or a small hosted page; pick after checking maintenance on pub.dev). Same Supabase CAPTCHA setting for web and app.
6. **Sign-up** is allowed in the app.
7. **Account deletion:** self-service request from Account (web and Android) with re-auth by password; deleted after a **7-day grace period** by cron, cancellable meanwhile. Learning data, profile and devices are deleted; orders and transfer proofs are anonymised (name, email, proof image removed; amount and date kept for accounting). Needs a migration changing the `orders` FK. Grace days come from `settings`. A public web page explains how to delete (Play needs the URL).
8. **Identity:** `applicationId` `com.elmenshawy.math` (flavors keep `.dev` / `.staging`); store title `Elmenshawy: SAT & EST Math`; launcher label `Elmenshawy Math`; icon from `BrandMark` on navy. "SAT" is used descriptively only (College Board trademark).
9. **Signing and release:** Play App Signing; upload keystore base64 in GitHub secrets plus an offline backup. A CI workflow builds a signed AAB on a `android-v*` tag, `versionCode` from the run number. First upload manual; later uploads to the Internal track by a Play service account.
10. **Backend:** every Play track uses the `prod` flavor against `sat-prod`. Staging builds go out as a direct APK for the router's checks. Restoring `sat-prod` is a hard prerequisite.
11. **Play Console declarations:** target ages 13–15, 16–17, 18+ (not under 13, so no Families policy). Data safety: email, name, in-app activity, crash logs (Sentry), analytics (PostHog); not sold or shared; deletion on request. Update `privacy.html` for the app and self-delete; no PostHog session replay on Android.
12. **Testing:** Internal testing with 5–10 beta students for about a week, then Production with a staged rollout (20% → 100%).
13. **iOS:** out of scope; new code (video engine, captcha, deletion) must not be Android-only so iOS can follow.
14. **Order:** finish the mock exam screen (lane A) first, then A1–A7 below; payments story 3 runs in parallel in its own worktree (coordinate A5 with any `orders` changes).

## Stories

Each story gets its own brainstorm → plan → implement → review loop.

| ID | Story | Notes |
|----|-------|-------|
| A1 | Android foundation: `applicationId`, app name and icon, `INTERNET` in main manifest, release signing config, CI AAB workflow | owner creates the upload key and secrets |
| A2 | Access-app gating: hide activation and purchase copy off the web, staff "use the website" screen | flag-driven, tests per screen |
| A3 | `NativeVideoEngine` (`video_player` + `FLAG_SECURE` + watermark) | progress tracking parity with web |
| A4 | Turnstile captcha in a WebView | sign-in, sign-up, reset |
| A5 | Self-service account deletion (7-day grace, order anonymisation), web + Android, public deletion page | migration + RLS + pgTAP; ADR candidate for the anonymisation rule |
| A6 | Store listing: privacy update, Data safety, content rating, target audience, screenshots, feature graphic, description | owner fills Play Console. The privacy page and Data safety form must mention the Turnstile check (`apps/landing/privacy.html:51` lists Cloudflare only for hosting, video and backups) |
| A7 | Internal testing (≈1 week) → Production staged rollout | smoke list on real devices |

## A4 decisions

Plan: `docs/superpowers/plans/2026-12-12-android-turnstile.md`.

| # | Decision |
|---|----------|
| A4-1 | `webview_flutter` plus a small hosted page, not a Turnstile package (the community packages are single-maintainer, tied to an unstable WebView engine or abandoned). |
| A4-2 | The page ships inside the web client at `apps/client/web/app-captcha/`, served at `<web app URL>/app-captcha/`. Its hostname is the web app's own, so no extra hostname is needed in Cloudflare and web and app share one site key (decision 5). |
| A4-3 | New public define `WEB_APP_URL` (the web app origin), no default. A site key without a valid URL shows the failed state and is reported; it never falls back to "no captcha". |
| A4-4 | Site key, theme and an attempt counter go in the query string. A fragment would make a retry a same-document navigation that does nothing. |
| A4-5 | The page posts JSON on a JavaScript channel named `CaptchaBridge` and Dart calls `setToken`. The token is never logged, stored, put in a URL or sent to `ErrorReporter`. |
| A4-6 | The failed state reuses the web copy ("The security check didn't load." and "Try again") through a shared widget. Retry is manual. |
| A4-7 | The page scales itself down when the slot is narrower than 300 px (296 px at a 360 dp phone), instead of using the compact size. |
| A4-8 | Third-party cookies are turned on for this WebView on Android, as Cloudflare's mobile guide shows. This makes `webview_flutter_android` a direct dependency. |

## A5 decisions

Brainstorm 2026-12-16 (sent to the owner in the project thread; open to change before merge). Migration
`20261217100000_a5_account_deletion.sql`, pgTAP `74_a5_account_deletion`.

| # | Decision |
|---|----------|
| A5-1 | Students only. Teacher, assistant and parent accounts never see the section and get `forbidden`. |
| A5-2 | Re-auth: the student types their password and `request_account_deletion` checks it against `auth.users` with `crypt`, so no second Turnstile check is needed on Account. Rate limited (`rate_account_deletion_per_hour`, 5); a wrong password is returned, not raised, so it still counts. |
| A5-3 | Grace `account_deletion_grace_days` (7, `settings`, not teacher-editable because the public page states it). The account keeps working; Account shows the date and **Cancel deletion** (no password). |
| A5-4 | Open orders: a request is refused while an order is `under_review` (`account_has_open_payment`); `awaiting_payment` and `rejected` orders are cancelled. While scheduled, a trigger on `orders` refuses a new order or a proof (`deletion_scheduled`). |
| A5-5 | Anonymisation: `orders.user_id` becomes nullable `on delete set null`. Kept: course, amount, currency, coupon, dates, method, transaction reference (needed for duplicate checks). Removed: the link to the account, `payment_proofs.sender`, `orders.raw_payload`; the screenshot is due for `purge-payment-proofs` at once. One audit row with counts only. |
| A5-6 | `admin_delete_student` uses the same step (`private.delete_student_account`), with no grace; it no longer refuses students with orders. |
| A5-7 | Deletion by pg_cron `account-deletions` every hour (at :05), so it happens on the date shown to the student. SQL only (no Edge Function): the screenshots go at the next daily proof purge (03:30 UTC). |
| A5-8 | Public page `apps/landing/delete-account.html` (`/delete-account`) for the Play Console URL; Privacy links to it. No confirmation email in this story. |

## A6 decisions

Brainstorm 2026-12-16 (sent to the owner in the project thread; open to change before merge). Paste-ready values: `docs/setup/play-store-listing.md`.

| # | Decision |
|---|----------|
| A6-1 | `privacy.html` adds the Turnstile check, payment proofs (website only, screenshot deleted 90 days after the decision), payment emails through Brevo, and an Android app section (internet only, capture blocked, name watermark). The old "no payment details" line is removed. |
| A6-2 | Data safety covers what the Android app collects: name, email, user IDs, app interactions, answers and results, crash logs, diagnostics, device IDs. No financial info (no purchase in the app). Nothing is shared; providers are service providers. |
| A6-3 | Target audience 13+ (13–15, 16–17, 18+); content rating Education, nothing objectionable; no ads. |
| A6-4 | Icon 512 is the launcher icon; the feature graphic is HTML rendered by Playwright (`scripts/render-store-graphics.cjs`). Screenshots come from the staging web app at 360 × 640 × 3, because `FLAG_SECURE` blocks them in the app. |
| A6-5 | App access needs a reviewer student account on `sat-prod`; it is created in A7. |

## Owner actions

- Restore `sat-prod` and add its secrets (blocks A7).
- Play Console account deletion URL: `<landing site>/delete-account` (A6).
- Confirm Play Console identity verification is complete.
- Pick 5–10 beta students with Android phones for Internal testing.
- Create the upload keystore (or let the router script it) and store the backup.

## Out of scope

iOS, in-app purchase / Play Billing, push notifications, managed DRM, teacher area on mobile.
