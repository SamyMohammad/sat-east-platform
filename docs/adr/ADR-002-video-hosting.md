# ADR-002: Video hosting and protection

**Status:** Proposed (revised 2026-10-06) · **Deciders:** Teacher (cost / risk), Developer

## Context
Paid course videos are the main leak risk. Needs: protected streaming, per-student watermark,
playback on Flutter web/Android/iOS — and, for launch, **near-zero cost** (budget constraint).
YouTube (unlisted) and Google Drive were rejected: links are shareable, no per-user watermark,
Drive is not built for streaming at scale and allows download.

## Decision
**Phase 1 (MVP + beta): self-built protection** — encrypted HLS on Cloudflare R2.
**Upgrade path:** VdoCipher (or Bunny Stream DRM) behind the same client interface, switched on
when leaks appear or revenue justifies it.

### Self-built design
| Layer | How |
|-------|-----|
| Packaging | `ffmpeg` → HLS (720p + 480p renditions), **AES-128** segment encryption, one key per video. Script in `tools/video-pipeline/`. |
| Storage / delivery | **Cloudflare R2** (10 GB free, **zero egress fees**), private bucket. |
| Access | `video-otp` route (Edge Function `api`) checks enrollment + access window, returns short-lived (≤ 5 min) signed playlist URL + key URL. Keys stored in `private.video_keys`, never in R2. |
| Watermark | Flutter overlay: student name + phone/short id, moving position every few seconds, semi-transparent. |
| Capture blocking | Mobile: Android `FLAG_SECURE`; iOS secure-layer trick + recording blur (SEC-03). Web cannot block capture: deterrents (blur on focus loss, no print/copy, tiled watermark) plus a server-side event log (SEC-05/06); DRM stays the later upgrade. |
| Players | `video_player` (ExoPlayer / AVPlayer) on mobile; `hls.js` on web (Safari native HLS). |
| Sharing | Device limit (AUTH-04). |

Client code depends only on a `VideoSource` interface (`getPlayback(assetId) → PlaybackInfo`);
`R2HlsVideoSource` now, `VdoCipherVideoSource` later — swapping is one data-source change.

## Options considered
| Option | Cost | Protection | Notes |
|---|---|---|---|
| **Self-built AES-128 HLS on R2 (chosen for MVP)** | ≈ $0–1 / month | Medium | Strong on mobile (FLAG_SECURE); weak on web — see consequences |
| VdoCipher (upgrade path) | Annual plan | Strong: Widevine/FairPlay DRM + built-in dynamic watermark | Common in MENA ed-tech |
| Bunny Stream | Pay per GB, low | Token auth + optional DRM | Watermark needs custom overlay |
| Self-hosted Widevine/FairPlay | Free licences but… | Strong | Needs Google/Apple approval + licence servers — not realistic for a solo dev |

## Consequences
- **Known weakness (teacher must accept):** on the **web**, a technical user can extract the AES key
  from dev tools and download the video. A downloaded file has **no watermark** (it is an overlay),
  so a leak cannot be traced to a student. On **mobile**, protection is close to the DRM option.
- Encryption + watermark + device limit deter the large majority of students; the residual risk is
  accepted for launch and re-evaluated after the beta (track as R-04).
- Cloudflare's terms for serving video from R2 must be confirmed during the spike.
- Costs scale with storage only (egress is free) — monitor monthly.

## Spike results (2026-10-08)
Findings: [`docs/spikes/2026-10-08-encrypted-hls.md`](../spikes/2026-10-08-encrypted-hls.md).
Web is proven. Android, iOS and real R2 are still open. Changes to the design above:
- **Web player:** own `dart:js_interop` wrapper around a self-hosted hls.js, not
  `video_player_web_hls`. That plugin swallows fatal errors in release builds and hides the
  hls.js config.
- **TTLs:** the key URL stays ≤ 5 min. Playlist URLs live for the session, because a 5 min
  playlist token blocks ABR switching. Segment URLs are presigned for about 4 h; they are
  encrypted, so they hold no secret.
- **Access:** `video-otp` returns `/v/<token>/master.m3u8`. Playlists and the key resolve
  relative to it. `api` runs with `verify_jwt = false` and checks auth per route.
- **Client:** a stall watchdog plus a fresh `video-otp` call resumes playback at the last position.

## Windows player (2026-12-26, SEC-13)
The Windows student app plays the same encrypted HLS with `video_player` on the `fvp` backend
(libmdk), proven against a synthetic AES-128 stream. `fvp` is vendored under `third_party/fvp`
with only its `windows` platform, so Android and iOS builds do not contain it; the libmdk SDK
archive is pinned by URL and SHA-256. libmdk is free for Flutter apps, commercial use included, per
its README (`third_party/fvp/LICENSE-libmdk.md`); it bundles FFmpeg and libass, whose notices the
Windows package must carry (story W5). Playback URLs carry a token, so the native player's logs
are switched off at start. Windows has no hls.js and no DRM: protection there is the watermark,
the device limit and the window capture block (ADR-006).

## Action items
1. [~] Spike (1 day): encrypted HLS from R2 playing on web (hls.js), Android and iOS, with the
       watermark overlay and a signed key URL from a local Edge Function. **Web done. Devices and
       R2: run `spikes/video-hls/README.md` §2–3.**
2. [x] Teacher: accept the web-download risk in writing, or fund VdoCipher from launch. **Accepted 2026-12-16** (owner, project thread): web video stays on AES-128 HLS with $0 hardening ([capture hardening spec](../superpowers/specs/2026-12-16-capture-protection-hardening-design.md)); DRM re-evaluated after the beta.
3. [ ] Naming convention for uploads: `SAT_T05_Linear_03_Parallel-Perpendicular.mp4`.

## Update 2026-11-21 (VID-01: upload from the dashboard)
- Teachers upload from the Videos screen. The browser transcodes with **ffmpeg.wasm** (single-thread, no COOP/COEP) to the same 540p AES-128 HLS the CLI produced, then uploads through presigned R2 URLs and the existing `teacher_*` RPCs. No server runs ffmpeg.
- **YouTube is removed** (server, client, data): it had no protection and no watermark. `provider` is `r2_hls` only.
- Measured limits (spike `spikes/video-wasm/`): ~0.2-0.6x realtime, so a 10 min video takes ~28 min with the tab open; memory stays ~0.6 GB. Caps: `video_upload_max_source_mb` (500) and `video_upload_max_duration_s` (900) in `settings`.
- **Licence flag:** `@ffmpeg/core` 0.12.10 is `GPL-2.0-or-later` (bundles x264). Serving the wasm to users may carry source-offer obligations. Owner must decide before release; record the decision here.
- **Licence handling (2026-11-21):** the client loads the unmodified LGPL/GPL `@ffmpeg/core@0.12.10` from jsDelivr, pinned by version and SHA-256. Upstream source: github.com/ffmpegwasm/ffmpeg.wasm (tag v0.12.10). We neither modify it nor redistribute it from our origin. The core is no longer vendored in `apps/client/web/vendor/` (it exceeded Cloudflare Pages' 25 MiB file limit).
- A managed provider (Bunny / Cloudflare Stream) remains the upgrade path for long videos, ABR and mobile upload.
