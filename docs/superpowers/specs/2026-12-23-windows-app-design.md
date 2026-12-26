# Windows student app (SEC-13)

**Date:** 2026-12-23 · **Status:** Approved by owner · **Related:** [ADR-006](../../adr/ADR-006-distribution-app-stores.md), [Android plan](2026-12-10-android-play-store-design.md)

## Context

The owner does not want paid content copied, and a web page cannot block screen capture. The Windows trial (2026-12-23) showed that our Flutter app can. With protection on, none of these captured any content, while each captured it with protection off: Print Screen, Snipping Tool screenshot, Game Bar screenshot and recording, Chrome share of the full screen, and five ffmpeg methods covering GDI, Desktop Duplication and Windows Graphics Capture.

- **Chrome share of the app window:** worked with protection off; with it on, Chrome produced no capture.
- **Not finished:** a saved Snipping Tool recording (its selection view did not show the app) and OBS (not installed).
- **Sound is recorded normally.** Game Bar's protected recording was black but had full audio.

Outcome: a student-only Windows app in the Microsoft Store with video, notes, questions and exams. The website keeps working as today. Closing video and notes on the web is a separate, later plan, because iPhone students still depend on the web.

## Decisions

1. **Access app**, as on Android (ADR-006): no prices, purchase or activation; staff are sent to the website. `Env.isAccessApp` already gives this off the web.
2. **Microsoft Store, MSIX package.** Microsoft signs the package and delivers updates, so no certificate is bought. Individual registration is free. Minimum Windows 10 version 2004, the first with full capture exclusion.
3. **Fail closed.** If Windows refuses the protection, paid content stays hidden. Today the error is only logged.
4. **No notes cache on disk on Windows.** Files there are easy to copy, so notes download on each open.
5. **`fvp` for video.** Its README allows commercial Flutter apps with the included key. Keep a copy of that text in the repo, and ask the author for written confirmation before the public release.

## Stories, one PR each

Code by the `implementer` agent, tests first, in worktree `C:/Users/Lenovo/sat-wt-windows` on a new branch from `origin/main` per story. The trial code is a reference; `spike_windows.dart` is never merged. I review, run the gates and open the PRs. Each merge waits for the owner's yes.

**W1. Windows foundation**
- `apps/client/windows/`: app name, icon, version, single instance, minimum window size.
- `main.dart`: Hive data goes to the app support folder on Windows, not the user's Documents; no notes cache boxes (`configureDependencies` already accepts none).
- CI: a Windows build job on pull requests that touch `apps/client`.

**W2. Capture protection**
- Bring over `WindowsSecureScreen`, its tests and the runner channel `sat/secure_screen`.
- `SecureScreenCubit` / `SecureScreenState`: new "protection failed" state. `ProtectedContent` then shows a cover with a **Try again** button instead of the content, and the video pauses. Applies to Windows only; Android, iOS and web behaviour stays the same.
- Content stays covered until the first successful read-back, so nothing shows before protection is on.

**W3. Video**
- `fvp` 0.40.0, registered for Windows only, in `video_engine_factory_native.dart`.
- Full screen through a runner channel, with Esc to leave; `SystemChrome` does nothing on Windows.
- Keep `fvp`'s native libraries out of the Android build; compare the AAB size before and after.
- Unused `mdk` plugins (braw, r3d, nvjp2k) left out of the Windows package if playback still works.

**W4. Sign-in and device**
- `webview_win_floating` 3.0.4 implements the `webview_flutter` API on Windows, so `TurnstileWebViewCaptcha` is reused. Prove this first on staging: if Turnstile does not pass, stop and return to the owner. Captcha is never turned off.
- The WebView sits above Flutter widgets, so check scrolling and dialogs on sign-in, sign-up and reset.
- `DeviceInfo` sends `windows` and "Windows app". Migration: the device registration functions accept `windows`, plus pgTAP. The device limit is unchanged, so the app takes one of the student's two places.
- The migration must be on the server before an app that sends `windows` is released.

**W5. Package and release**
- `msix` as a dev dependency; workflow `windows-release.yml` on a `windows-v*` tag, modelled on `android-release.yml`: prod build, obfuscation, Sentry symbols, MSIX as an artifact. Manual run gives a staging build.
- `docs/setup/windows.md`, store listing text, `privacy.html` section for the Windows app.

**W6. Test and publish**
- 5 to 10 students on their own laptops for about a week, then public release.

**Docs with the stories:** PRD row SEC-13, ADR-006 update, `docs/05`, `docs/07` platform value, `docs/STATUS.md`.

## Owner actions

- Register a free individual developer account at `storedeveloper.microsoft.com`. It asks for a government ID and a selfie; only the owner does this.
- Reserve the app name and send me the package identity values, which are not secret.
- Upload the first package and answer the store forms; I prepare the text.
- Create a reviewer student account with an active course.
- Optional: install OBS for the last capture check.

## Limits to accept

- A phone filming the screen, sound recording, a virtual machine, or an expert who removes the protection.
- The server cannot prove a request comes from the real Windows app. An expert could imitate it and download the video without the student's name. The lock on web later will have the same weakness.
- Mac students use the phone app or the website.

## Verification

- **Every PR:** `dart format` on changed files, `flutter analyze --fatal-infos`, related tests locally in parallel, full suite and pgTAP on CI, Windows build.
- **W2:** the trial's capture scripts against the real app, protection off as a control and then on, for video, notes, a question and an exam; also minimise, resize, full screen and second monitor. A forced failure must show the cover.
- **W4, on staging:** sign-in with captcha, device limit reached, removed device refused, stamped notes open, video plays and stops when a second device starts one.
- **W5:** install the MSIX on this machine, repeat one capture check on the installed app, update from one version to the next, uninstall.
- **W6:** at least one Windows 10 and one Windows 11 laptop, Intel and AMD or NVIDIA graphics, plus OBS and a saved Snipping Tool recording.
- Web and Android regression: existing tests, web bundle size and Android AAB size unchanged apart from noise.

