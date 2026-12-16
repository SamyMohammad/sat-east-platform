# Capture protection hardening (screenshots and screen recording)

**Date:** 2026-12-16 · **Status:** Draft, web-video decision approved by owner (project thread 2026-12-16) · **Related:** [ADR-002](../../adr/ADR-002-video-hosting.md), [ADR-008](../../adr/ADR-008-observability-push-appcheck.md), [Android plan](2026-12-10-android-play-store-design.md), R-04 in `docs/13`

## Goal

Make it as hard as the platforms allow, at $0, for a signed-in student to take a screenshot or screen
recording of paid content (videos, notes, questions) on Android, iOS and the web, and make every
leak traceable to an account.

## What already ships (SEC-03/05/06, #111)

| Platform | Today |
|----------|-------|
| Android | `FLAG_SECURE` on the whole app for students (`screen_protector`): screenshots, recordings, casting and the Recents thumbnail are blank |
| iOS | Secure-layer trick: screenshots render black; content blurred while `UIScreen.isCaptured`; screenshot and recording events reported |
| Web | Deterrents only (browsers cannot block capture): blur on focus loss, no print / copy / right-click on content, PrintScreen detected (clipboard cleared, 2 s blur), tiled `name · short_id` watermark on every `QuestionView`, moving watermark on video, page watermark on notes |
| Server | `capture_events` log through `log_capture_event` (rate limited, no penalty) |

## Limits no app can remove

- **A second camera** filming the screen cannot be blocked anywhere. The visible watermark (name +
  short id) is what makes such a leak traceable.
- **Web:** any desktop recorder (OBS, Snipping Tool, extensions) records the browser. Only hardware
  DRM can black the video out, and only on some PCs.
- **Web video download:** a technical user can take the AES key from dev tools and download the HLS;
  the file has no watermark (ADR-002).
- **Rooted / modified Android** can switch `FLAG_SECURE` off.

## Decisions

| # | Decision |
|---|----------|
| C-1 | **Web video stays, with $0 hardening** (owner, 2026-12-16). No paid DRM (Bunny MediaCage Enterprise starts at $99/month plus licences and still does not protect Widevine L3 clients) and no Android-only video (iPhone and laptop students would lose video). DRM is re-evaluated after the beta if leaks appear (R-04). This closes ADR-002 action item 2: the owner accepts the web-download risk. |
| C-2 | Detection on Android is logging only: `FLAG_SECURE` already blanks the output, the callbacks just tell us who tried. Same `capture_events` table, no new table. |
| C-3 | Consequences stay human: the student sees a warning after a capture event, and the teacher sees the log and decides. No automatic suspension in the beta. |
| C-4 | Tunables (warning text trigger, key-fetch cap, integrity mode) live in `settings` (rule 5). |

## Stories

Each story gets its own brainstorm → plan → implement → review loop. Order: H1 → H2 → H3 → H4 → H5.

| ID | Story | Notes |
|----|-------|-------|
| H1 | **Real-device check** of what ships: Android screenshot, built-in screen recorder, Recents, cast / Smart View, the native video surface (ExoPlayer), notes and questions; web on Chrome and Edge (blur, PrintScreen, print preview). Checklist in `docs/setup/capture-protection-check.md`, results recorded there | Claude writes the checklist; owner runs it with the staging APK and staging web. Any failure becomes a bug fix before H2 |
| H2 | **Android capture detection (SEC-07):** Android 14+ `Activity.registerScreenCaptureCallback` (`DETECT_SCREEN_CAPTURE`) and Android 15+ `WindowManager.addScreenRecordingCallback` (`DETECT_SCREEN_RECORDING`), both install-time permissions, fed into the existing `SecureScreen.captureEvents` → `log_capture_event` | Check first whether `screen_protector` exposes these; else a small method channel in `MainActivity`. H1 records whether the screenshot callback still fires under `FLAG_SECURE`. Play Data safety unchanged (already declares in-app activity) |
| H3 | **Video key fetch cap on web (SEC-10):** the `api` Edge Function counts `/v/:token/key` fetches per playback token and refuses past `settings.video_key_fetch_limit`; refusals are logged as suspicious. Hurts scripted download tools, not normal playback (hls.js fetches the key once per playlist load and again only after a reload) | Spike the right limit against ABR switches and the stall watchdog's fresh `video-otp` call before fixing the number |
| H4 | **Teacher capture log + student warning (SEC-09):** teacher RPC `teacher_list_capture_events` (per student: counts by kind and platform, last time; paged), a Capture log tab in the teacher Students area; the student sees a one-time English banner after a logged event ("Screen capture is not allowed. Your teacher can see capture attempts.") | Migration + RLS + pgTAP, `grant execute ... to authenticated`, teacher-only. Closes the "teacher view is a later story" note in SEC-06 |
| H5 | **Device integrity on Android (SEC-08):** Firebase App Check with Play Integrity (the client setup ADR-008 still has open); `video-otp` and the notes signed-URL route refuse rooted, emulator or re-signed builds once enforced (`APP_CHECK_MODE` monitor → enforce after clean logs) | Needs the Firebase project and the Play app id (A1). Web is not affected; Turnstile already guards auth |

Not planned: DevTools detection on web (easy to bypass, false positives), burned-in per-student
video watermarks (needs server transcoding per student; no budget), iOS work beyond what ships (iOS
is out of scope for now).
