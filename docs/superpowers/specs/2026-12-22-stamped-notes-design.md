# Student identity stamped into notes PDFs (SEC-12)

**Date:** 2026-12-22 · **Status:** Stamp style A approved by the owner (2026-12-22); implemented: server in #184, client and closed Storage read in PR 2 (staging check after PR 2 still open) · **Related:** SEC-02, [PDF spike](../../spikes/2026-10-08-pdf-viewer.md), [notes design](2026-10-24-p1-l3-notes-design.md), `docs/07` §1.2 and §8

## Goal

Today the student's name on notes is drawn by the app on top of a clean PDF. Anyone who saves the
file from the browser's network tab gets the clean original. After this change a student only ever
receives a copy with their identity inside the file, so a leaked copy names its source.

## Behaviour

- Every page a student receives carries their name and short id (first 6 hex digits of the user id,
  the same id shown on videos).
- The stamp is a light diagonal line across the page plus a small footer line. The app overlay is
  removed for students, because two watermarks on one page are hard to read. (Rejected: a footer
  only, which can be cropped off a leaked file.)
- A name the PDF font cannot draw (for example an Arabic name) is left out and the short id alone is
  printed. The library otherwise drops such characters without an error.
- Teachers get the original file.
- If stamping fails, the student gets an error. The clean file is never sent instead.

## Design

| Part | Change |
|------|--------|
| Edge Function | New function `notes`, separate from `api`, so a memory spike cannot take down video or payments. `POST /notes/file {asset_id}`: JWT → App Check gate → `notes_file_grant` as the caller → read the object with the service role → stamp → return the bytes, `no-store` |
| `notes_file_grant(p_asset_id)` | New RPC. Raises `device_revoked` without a registered device, applies the current notes access rules and a per-minute limit (new setting), and returns path, name and short id |
| `notes_access(p_asset_id)` | New RPC returning true or false. The app calls it before opening a cached copy; it replaces the Storage `exists` check |
| Storage policy | Students lose `select` on the `notes` bucket; only teachers keep it. **This is what closes the hole.** `private.notes_object_readable` stays for the `topic_assets` policy |
| Stamp | `@cantoo/pdf-lib` (MIT, maintained; the original `pdf-lib` is not), version pinned. The file is fully rewritten. Incremental mode is forbidden: it keeps the original bytes at the start of the file, so the clean copy could be cut back out |
| Upload check | Before a note is confirmed, the server does a trial stamp. A file it cannot stamp (encrypted, damaged, too heavy) is refused while the teacher is still on the screen |
| Client | Notes data source calls the function. The cache uses new box names and deletes the old ones, which hold clean copies |

## Measurements (local, Deno, library 2.11.1)

Edge Function limits: 2 s CPU per request, 256 MB memory. The upload limit is `notes_max_mb` = 20.

| File | CPU | Peak memory |
|------|-----|-------------|
| Teacher's book, 43 pages, 2.4 MB | 0.19 s | 93 MB |
| Teacher's book, 85 pages, 9 MB | 0.30–0.56 s | 115 MB |
| Synthetic scan, 150 pages, 19.6 MB | 0.19–0.42 s | 143 MB |

One request fits. Several large files at once in one worker may not, and hosted CPU can be slower.

**Staging (hosted), 19 MB files:** about 0.46 s CPU per call; 150-160 MB for one or two calls at
once; 249.5 MB (limit 256 MB) when three dense files of 18.8 MB with 12k objects landed in one
worker. Every call passed with 1, 3 and 6 at once, but one more would have killed the worker, so the
function runs the heavy part (read the object and stamp it) one request at a time per worker, in a
small in-worker queue; auth and the grant stay outside it. More than 8 requests waiting get
`rate_limited` at once. `notes_max_mb` stays 20.

Egress stays at about one download per note per device, because the stamped copy is cached.

## Limits

- Someone with a PDF editor can remove the stamp. It deters and traces ordinary sharing.
- Screenshots and photos still work; they carry the stamp.
- Copies downloaded before this ships stay clean.

## Tests

- **pgTAP:** grant refuses a missing or revoked device, a locked topic, another course and an unready
  note; the rate limit applies; a student cannot read the Storage object; a teacher can.
- **Edge Function:** every page is stamped (including rotated and cropped pages); output does not
  contain the original as a prefix; Arabic name falls back to the id; a stamp failure returns an
  error and no bytes; errors never contain the path or the name.
- **Client:** cached copy opens only while access holds; old cache boxes are deleted; error states.
- **Staging:** save the file from the network tab and check the stamp; request the Storage object
  directly as a student and check it is refused.

## Rollout

1. Function and RPCs, plus the staging load check. Nothing changes for students.
2. Client switch and the Storage policy change together. A tab opened before this cannot open notes
   until it is refreshed.
