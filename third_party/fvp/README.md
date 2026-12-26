# fvp (vendored, Windows only)

A trimmed copy of [`fvp`](https://github.com/wang-bin/fvp) **0.40.0**
(<https://pub.dev/packages/fvp/versions/0.40.0>), the `video_player` backend built on
`libmdk`. License: BSD-3-Clause, see `LICENSE`. The native SDK has its own terms, see
`LICENSE-libmdk.md`.

Why it is vendored: `fvp` declares Android, iOS, macOS, Linux and more as plugin
platforms. A normal dependency would build and bundle its native libraries into the
Android and iOS apps even though they only need it on Windows (SEC-13, LRN-02;
`docs/05` section on video). This copy declares the `windows` platform only, so
`flutter pub get` registers it for Windows builds and nothing else.

## What was removed or changed against upstream 0.40.0

Removed (not needed for Windows):

- `android/`, `ios/`, `macos/`, `darwin/`, `linux/`, `elinux/`, `ohos/`, `example/`
- `analysis_options.yaml`, `config.yaml`, `README.md` (upstream), the upstream
  `windows/mdk-sdk/` folder, the downloaded SDK archive and `windows/fvp-deps.lock`
  (all downloaded or generated at build time, see `.gitignore`)

Changed:

- `pubspec.yaml`: `flutter.plugin.platforms` lists only `windows`; `dev_dependencies`
  (`ffigen`, lints, `flutter_test`) removed. The `version:` line is unchanged: the
  CMake script reads it.

Everything else (`lib/`, `windows/*.cpp|h|txt`, `windows/include/`, `cmake/`) is
byte-for-byte upstream. `lib/src/version.h` is rewritten with identical content by
`cmake/deps.cmake` on every Windows build.

## The native SDK is pinned by the app

`windows/CMakeLists.txt` downloads an MDK SDK archive. Upstream defaults to the
moving "nightly" folder. The app sets `FVP_DEPS_URL` and `FVP_DEPS_SHA256` in
`apps/client/windows/CMakeLists.txt` so the archive is fixed and verified. The three
optional plugin DLLs (`mdk-braw`, `mdk-r3d`, `mdk-nvjp2k`) and `.pdb` files are not
copied into the app bundle, see the same file.

## How to update

1. Download the new `fvp` release from pub.dev and unpack it elsewhere.
2. Replace `lib/`, `windows/*.cpp|h|txt|rc.in`, `windows/include/`, `cmake/`,
   `LICENSE`, `CHANGELOG.md` and `pubspec.yaml` from it, then redo the two
   `pubspec.yaml` changes above.
3. Pick the MDK SDK release `fvp` was tested with, set the new URL and SHA-256 in
   `apps/client/windows/CMakeLists.txt`, and record the SHA-256 from the GitHub
   release asset digest.
4. Re-read the libmdk license text (`LICENSE-libmdk.md`) and update the retrieval date.
5. Build (`flutter build windows --release`), run the video harness and the CI bundle
   check, and compare the Android build contents (no `mdk`, `fvp` or `ffmpeg` files).
