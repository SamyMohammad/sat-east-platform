# One video at a time per account (SEC-11)

**Date:** 2026-12-22 · **Status:** Behaviour approved by the owner (2026-12-22: "last device wins"); implemented in the SEC-11 PR · **Related:** [capture hardening](2026-12-16-capture-protection-hardening-design.md), [ADR-002](../../adr/ADR-002-video-hosting.md), `docs/07` §8

## Goal

A student account plays one video at a time. This makes sharing an account inconvenient, and
repeated switching leaves a record the teacher can use.

## Behaviour

- Starting a video takes the stream. The player that had it stops at its next heartbeat
  (`video_progress_interval_s`, 15 s today) and shows: "This video is playing somewhere else.
  Only one video can play at a time." with a **Play here** button, which takes the stream back.
- The rule is per playback, so two tabs on one device also count. It does not depend on the
  device header being enforced.
- A paused player notices when it is played again, at the next heartbeat.
- Teachers are exempt (staff preview).

## Design

| Part | Change |
|------|--------|
| Table | `private.video_streams`: `user_id` (primary key), `session_id`, `asset_id`, `device_id` (nullable), `started_at`, `last_seen_at`. One row per student, so the newest grant replaces the old one atomically |
| Switch log | `private.video_stream_switches`: `user_id`, from / to `device_id`, `created_at`. A row is written only when a **different registered device** takes a stream seen in the last `video_stream_active_s` (new setting, 45). The teacher view belongs to SEC-09 (H4) |
| `video_playback_grant` | New `p_session_id uuid default null`. Null means take over: create a new session. A value means renew: allowed only while it is still the current session, else `playback_superseded`. Returns `session_id`. The rate limit runs before any stream write |
| Playback token | Carries the session id. A token without it is refused, so a player open during the deploy asks for a new grant |
| Key and playlist routes | Refuse a superseded session, through a service-role check |
| `save_video_progress` | New `p_session_id uuid default null`. A superseded session raises `playback_superseded` before any progress is written; the current one updates `last_seen_at`. Null stays allowed for old builds |
| Player cubit | Keeps the session id. `load` and `retry` take over |
| **Automatic recovery** | `_recover()` must **renew** with its session id. Today it asks for a fresh grant after a 10 s stall, which would silently steal the stream back |

Changing a function signature drops the old one, so PostgREST never sees two overloads.
`playback_superseded` is added to the EF error list, `ErrorCodes`, `docs/07` §9 and the video copy.
It is an expected outcome and is not reported to Sentry.

## Limits

- The old player can run for up to one heartbeat, longer if it is offline.
- Segment URLs already handed out stay valid until they expire (`video_playlist_ttl_s`, 4 h), and a
  client that already has the key can keep decrypting. This rule stops normal sharing, not a
  scripted download (H3 and DRM cover that).
- Up to one heartbeat of watched time can be lost on the player that is stopped.

## Tests

- **pgTAP:** takeover replaces the session; renew works while current and fails after a takeover;
  superseded progress writes nothing; a rate-limited grant does not take the stream; a switch is
  logged only for a different, recently active device; teachers are exempt; clients cannot read
  the private tables.
- **Edge Function:** the token carries the session; key and playlists refuse a superseded or missing one.
- **Cubit:** superseded heartbeat stops playback; recovery renews and never takes over; "Play here" takes over.
- **Staging:** two browsers on one account, then the stall case with the network throttled.

## Rollout

One PR, after #180 (it supplies the device id for the switch log). Migration, Edge Function and web
ship together. The new client must be deployed before old builds are judged: an old build is still
stopped at the key route, but shows the generic error.
