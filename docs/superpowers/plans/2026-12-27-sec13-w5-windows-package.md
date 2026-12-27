# W5: Windows package and release workflow (SEC-13)

## Context
Students need the Windows app from the Microsoft Store, because a web page cannot block screen capture. W1-W4 are merged. W5 turns the build into an MSIX package and adds the release workflow. Spec: `docs/superpowers/specs/2026-12-23-windows-app-design.md`. Store registration is postponed by the owner, so the identity is a placeholder.

Branch `feat/SEC-13-windows-package`, worktree `C:/Users/Lenovo/sat-wt-windows2`, already created from `origin/main` (`1ddfa35`).

## Findings that shape the work
- `mdk.dll`, `ffmpeg-9.dll` and `libass.dll` are built with MSVC 14.52. The CI runner `windows-2022` and this PC have Visual Studio 2022, whose redist here is 14.44. `msix` 3.18 copies the runtime of the newest Visual Studio on the build machine, so it could ship one older than the libraries need. Runner `windows-2025-vs2026` lists runtime 14.52.
- WebView2 data already goes to the app support folder (`turnstile_windows.dart`), so the read-only install folder is no problem.
- FFmpeg reports LGPL 2.1 or later, build `e061d2c`. `mdk.dll` does not link to `libass.dll` directly; our video has no styled subtitles.
- Store rules: the first version number cannot be 0 and the fourth must be 0.
- `main.cpp` uses one mutex and window title for all builds, so staging and prod would block each other.
- The app has no licences page.

## Tasks
Code by `implementer` (Sonnet), docs by Haiku, one after the other in the same worktree. I review, run the gates and commit.

**1. Package config and script**
- `apps/client/pubspec.yaml`: dev dependency `msix: 3.18.0` and `msix_config`: `os_min_version: 10.0.19041.0`, `sign_msix: false`, `install_certificate: false`, `build_windows: false`, `capabilities: internetClient`, logo `assets/launcher/icon_legacy.png`. No `store: true` there, since the command line cannot switch it off.
- `scripts/windows-package.ps1`, used locally and in both workflows. Input: flavor, version, env file, identity values. It builds with obfuscation and symbols, then runs `msix:create`.
- Identities: `Elmenshawy.Math.Dev`, `.Staging`, and prod from variables. Display names "Elmenshawy Math Dev" / "Staging" / "Elmenshawy Math". Dev and staging use the publisher ID Microsoft defines for unsigned packages, so they install without a certificate.
- `scripts/windows-package-check.ps1` unpacks the MSIX and fails unless: identity, version and minimum Windows are right; `mdk.dll`, `fvp.dll` and the licence files are present; the trimmed libraries are absent; the packaged `msvcp140.dll`, `vcruntime140.dll` and `vcruntime140_1.dll` are at least as new as the newest linker version among the shipped DLLs.

**2. Runner and libraries**
- `windows/runner/main.cpp`: mutex name includes the package family name when packaged; focusing the running window checks that it belongs to the same package.
- `windows/CMakeLists.txt`: leave out `libass.dll` if video still plays without it. If not, keep it and add its notices.

**3. Licences in the app**
- FFmpeg LGPL text, a notice with the exact source commit, and the libmdk text as assets, loaded on Windows only and registered with Flutter's `LicenseRegistry`.
- An "Open-source licences" row in `account_screen.dart` that opens Flutter's licence page through a `go_router` route. Shown on Windows only, so Android and web do not change. Widget tests first.

**4. Workflows**
- `ci.yml`, job `client-windows`: runner `windows-2025-vs2026`; build through the script, then run the check. This proves packaging on the PR, since a new manual workflow cannot run before it is on `main`. Add the two scripts to the `client` path filter.
- New `.github/workflows/windows-release.yml`, modelled on `android-release.yml`:
  - Tag `windows-vX.Y.Z` (strict, X at least 1) gives a prod Store package `X.Y.Z.0`. It stops if the real Store identity variables are missing, so a placeholder can never ship.
  - Manual run on `main` gives a staging package `1.0.<run>.0`.
  - Same captcha and web address checks as Android, `ENABLE_PURCHASE: false`, Sentry symbols, package and symbols kept as artifacts.
  - GitHub environment `windows-release`, separate from Android so this job never sees the keystore.

**5. Docs**
- `docs/setup/windows.md`, `docs/setup/microsoft-store-listing.md` (no prices, SAT trademark line).
- `apps/landing/privacy.html` and `delete-account.html`: Windows section, and wording that now says only "Android app".
- ADR-006 and the notices part of `third_party/fvp/LICENSE-libmdk.md`.
- `docs/STATUS.md` is left alone: another session owns it.

## Needs the owner
- **GitHub environment `windows-release`:** I will show the settings before creating it: limited to `main` and `windows-v*` tags, holding the public prod values already used for Android.
- **Install test on this PC:** I will ask right before it. No certificate is added; the unsigned staging package needs one administrator approval.
- **Merge**, and then the landing site deploy.
- Written confirmation from the `fvp` author stays required before the public release, not for this PR.

## Verification
- `dart format` on changed files, `flutter analyze --fatal-infos`, related tests locally; full suite, Windows build and package check on CI.
- The check script must fail on a deliberately wrong package (old runtime, wrong minimum version).
- Install test with the package built by CI: starts, captcha loads, video plays, one capture check is black, licences page opens, staging runs beside the unpackaged app, update to a higher version keeps the sign-in, uninstall is clean. Sign-in is done by the owner.
- Web and Android: existing tests pass and no new files in their bundles.
