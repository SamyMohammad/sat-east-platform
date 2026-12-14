# ADR-012: Build the web app to WebAssembly with a JS fallback

**Status:** Proposed · **Date:** 2026-12-14 · **Deciders:** Developer

## Context
The web app starts slowly on phones. `flutter build web --wasm` emits two builds: a WebAssembly one (dart2wasm + skwasm) and the existing JavaScript one (dart2js + CanvasKit). The Flutter loader picks one per browser.

Measured on commit `da66457` with Flutter 3.44.1, from page load to the first Flutter frame of the sign-in page. Headless Chrome on a GitHub runner, brotli, production CSP, median of 7 runs, each build measured twice:

| Profile | JS | Wasm |
|---|---|---|
| Desktop, no throttling | 1.13–1.16 s | 0.58–0.61 s |
| CPU 4x slower, 9 Mbps | 6.5–6.7 s | 4.9–5.0 s |
| CPU 6x slower, 1.6 Mbps | 22.1–22.8 s | 21.4 s |

Main-thread blocking time falls by 53–63%. Total download is about the same (3,666 KB JS, 3,728 KB wasm).

## Decision
1. CI, staging and prod build with `--wasm`, so staging tests what prod ships.
2. Keep the loader defaults of Flutter 3.44: Chromium browsers run wasm; Safari (so every iPhone browser) and Firefox keep the JS build.
3. `main.dart.wasm` and `main.dart.mjs` are served `no-cache`, like `main.dart.js`.
4. No COEP header, so skwasm renders on a single thread. COEP breaks jsDelivr, R2 and Supabase fetches (see `_headers`).

## Consequences
- iPhone and Firefox users see no change.
- The wasm build is one file: Flutter 3.44 does not pass `--enable-deferred-loading` to dart2wasm. Chromium users download the teacher and mock code up front, so ADR-011's split only helps the JS build. The timings above already include this cost.
- Sentry does not symbolicate Flutter wasm stack traces. Errors from Chromium arrive without source lines; reproduce them on the JS build to get a readable trace.
- Two engines to check: test a release on Chrome and on Safari or Firefox.
- On very slow networks the gain is small, because download size dominates.
- Rollback: remove `--wasm` from the three build commands and the CI check for the wasm files.

## Revisit
On a Flutter upgrade: deferred loading for wasm, and wasm on Safari and Firefox.
