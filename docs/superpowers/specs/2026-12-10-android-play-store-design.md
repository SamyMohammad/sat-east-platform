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
| A6 | Store listing: privacy update, Data safety, content rating, target audience, screenshots, feature graphic, description | owner fills Play Console |
| A7 | Internal testing (≈1 week) → Production staged rollout | smoke list on real devices |

## Owner actions

- Restore `sat-prod` and add its secrets (blocks A7).
- Confirm Play Console identity verification is complete.
- Pick 5–10 beta students with Android phones for Internal testing.
- Create the upload keystore (or let the router script it) and store the backup.

## Out of scope

iOS, in-app purchase / Play Billing, push notifications, managed DRM, teacher area on mobile.
