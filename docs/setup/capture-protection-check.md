# Capture protection: real-device check (H1)

Story H1 of the [capture hardening spec](../superpowers/specs/2026-12-16-capture-protection-hardening-design.md).
Checks what SEC-03/05/06 (#111) ship, on real devices, before any new hardening is built.
Fill in the Result column (pass / fail + a note) and commit the file. Any fail becomes a bug fix before H2.

## Before you start

- **Android:** the staging APK from Actions → *Android release* (see [android.md](android.md)), on a real phone. Note the model and Android version below.
- **Web:** staging web on Chrome and Edge, Windows.
- A **test student** with an active course that has a ready video, a note and questions. A **teacher** account for the control rows.
- Supabase staging SQL editor open, to read the log:
  `select kind, platform, route, created_at from public.capture_events order by created_at desc limit 20;`

Device: ______ · Android version: ______ · APK version: ______ · Browser versions: ______ · Date: ______

## Android (student signed in)

Expected everywhere: the capture is black or blank, or the OS says the app does not allow it.
Android sends no capture events yet (that is H2), so `capture_events` stays empty for Android.

| # | Step | Expected | Result |
|---|------|----------|--------|
| A1 | Screenshot (power + volume down) on Home | Blocked or black | |
| A2 | Screenshot inside a question (practice) | Blocked or black | |
| A3 | Screenshot inside the notes viewer | Blocked or black | |
| A4 | Start the built-in screen recorder, play a video for 20 s, stop | Recording is black while the app is open, including the video area | |
| A5 | Same recording, but move through Home → course → note while recording | Black for every screen | |
| A6 | Open Recents (app switcher) | App thumbnail is blank | |
| A7 | Cast / Smart View / screen mirroring to a TV or another device, play a video | Mirror shows black or the app refuses | |
| A8 | Third-party recorder app from Play (for example AZ Screen Recorder), play a video | Black | |
| A9 | Sign out, screenshot the sign-in screen | Allowed (signed-out screens are unprotected) | |
| A10 | Sign in as the teacher, screenshot | Allowed (teachers are unprotected, they see "use the website") | |
| A11 | Back to the student: moving watermark on the video shows the name and short id and moves | Visible, readable, moves | |

## Web (student signed in)

Browsers cannot block capture; these rows check the deterrents.

| # | Step | Expected | Result |
|---|------|----------|--------|
| W1 | Press PrintScreen on a question | Content blurs about 2 s; pasting into Paint gives nothing; a `printscreen / web` row appears in `capture_events` | |
| W2 | Same on the notes viewer and on a playing video | Same as W1 | |
| W3 | Click another window (or Alt+Tab) while on a question, a note, a video | Content is hidden with "Content hidden" | |
| W4 | Switch to another tab and back | Hidden while away, back on return | |
| W5 | Ctrl+P on a question and on a note | Print preview is blank | |
| W6 | Select question text and Ctrl+C; right-click on content | Nothing copied; no context menu | |
| W7 | Tiled watermark `name · short id` on every question; page watermark on notes; moving watermark on video | Visible on all three | |
| W8 | Windows Snipping Tool (Win+Shift+S) on a question | Captured (cannot be blocked); note whether the blur kicked in first | |
| W9 | Teacher account: PrintScreen and Alt+Tab | Nothing hidden, no log row | |
| W10 | Press PrintScreen 25+ times within a minute | At most `capture_event_rate_limit` (20) rows per `capture_event_rate_window_s` (60 s); the app shows no error | |

## Results summary

Fails and follow-ups:

-
