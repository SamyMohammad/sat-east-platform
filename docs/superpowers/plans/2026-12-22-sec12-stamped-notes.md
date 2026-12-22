# Stamp the student's identity into notes PDFs (SEC-12)

## Context

The student's name on notes is only drawn by the app over a clean PDF. Anyone who saves the file from the browser's network tab gets the original with no name on it. After this change a student only ever receives a copy with their name and short id inside every page, so a leaked copy names its source.

Owner decision (2026-12-22): style A, a light diagonal line plus a small footer line; the app overlay goes away.

Spec: `docs/superpowers/specs/2026-12-22-stamped-notes-design.md` (committed locally with the SEC-12 PRD row).
Worktree: `C:/Users/Lenovo/sat-wt-stream`. Code by the `implementer` agent, tests first. I review, run the gates, commit and open the PRs. Each merge waits for the owner's yes.

**Known limits:** a PDF editor can remove the stamp; an Arabic name is not printed (short id only); copies already downloaded stay clean.

## Delivery: two PRs

### PR 1: server (nothing changes for students)

1. **Migration** `<next timestamp>_sec12_stamped_notes.sql`, from `supabase/templates/rpc.sql`:
   - Setting `rate_notes_file_per_min` = 20 (hidden from the teacher screen, like the other `rate_*` keys; add it to the hidden-key list in test 33).
   - `public.notes_file_grant(p_asset_id)` → `{path, stamp, name, short_id}`.
     - Student: `private.device_allowed()`, the rate limit (`private.hit_rate_limit`), then `private.notes_object_readable(path)`; `stamp` = true.
     - Teacher: any notes asset, including one not confirmed yet; `stamp` = false.
     - Short id as in `video_playback_grant`. Errors: `not_authenticated`, `device_revoked`, `rate_limited`, `invalid_input`, `forbidden`.
   - `public.notes_access(p_asset_id)` → boolean, same access rules, no rate limit.
   - `security definer`, `search_path = ''`, revoked from `public, anon`, granted to `authenticated`.
2. **pgTAP** `82_stamped_notes.test.sql`: missing, unknown and revoked device; locked topic; other course; unready note; expired access; free preview; rate limit; teacher path; anon refused.
3. **Edge Function** `supabase/functions/notes/`, separate from `api` so a memory spike cannot take down video or payments:
   - `stamp.ts`: `@cantoo/pdf-lib@2.11.1`, pinned. Diagonal and footer per page, placed from the crop box and page rotation. Name printed only if the font can draw every character, otherwise the id alone. Full rewrite; never `forIncrementalUpdate`, which keeps the clean original at the start of the file.
   - `app.ts` with injected dependencies and `index.ts`, modelled on `api` (`verifyAuth`, `x-device-id` forwarding, `appCheckGate`, `captureError`, same CORS origins from `VIDEO_ALLOWED_ORIGINS`).
   - `POST /notes/file {asset_id}`: grant as the caller → read the object with the service role → stamp when `stamp` is true → bytes with `no-store`. Response type must be `application/octet-stream`: `functions_client` 2.7.1 decodes any other binary type as text and corrupts it.
   - `POST /notes/check {asset_id}`: teachers only; does a trial stamp and returns `{ok:true}` or `notes_invalid_pdf`.
   - Any stamping failure returns an error and no bytes. Logs never contain the path, name or token.
   - `supabase/config.toml`: `[functions.notes] verify_jwt = false`, as for `api` (the function verifies the JWT itself).
4. **Deno tests:** every page stamped, including rotated and cropped pages; output does not start with the original; Arabic and mixed names fall back to the id; encrypted or damaged file; failure sends no bytes; teacher gets the original; student refused on `/check`.
5. **Docs:** `docs/06` setting, `docs/07` §1.1 and §1.2 (replaces the `pdf-url` row), §9 error code.

**Gate after PR 1 deploys to staging.** As teacher, upload temporary synthetic notes of about 20 MB and call `/notes/check`: once alone, then three at the same time. Delete the files afterwards. If a call hits the CPU or memory limit, lower `notes_max_mb` (setting and bucket limit) in PR 2 to the largest size that passes, and tell the owner.

### PR 2: client and closing the direct path

1. **Migration:** replace the Storage policy `notes: read accessible object` with teacher-only select. `private.notes_object_readable` stays, because the `topic_assets` policy and the new grant use it. Update tests 37, 47 and 80, which read the Storage object as a student.
2. **Notes client** (`apps/client/lib/features/notes/`):
   - `NotesRemoteDataSource`: download through the `notes/file` function, access check through `notes_access`; `FunctionException` mapped with `mapFunctionException`. Wiring in `core/di/injection.dart`.
   - `NotesRepository.download` takes the asset id. Cache rules stay as they are.
   - `main.dart`: new cache box names (`notes_pdf_v2`, `notes_pdf_index_v2`), and delete the two old boxes, which hold clean copies.
   - Remove `NotesPageWatermark` and `NotesWatermark`, plus the profile read in `NotesViewerCubit` that only served them.
   - `notes_copy.dart`: copy for `device_revoked` and `rate_limited`.
3. **Teacher upload** (`features/teacher/notes/`): `TeacherNotesActions.upload` calls `/notes/check` between upload and confirm. A refusal uses the existing clean-up and shows "This PDF can't be protected. Export it again and re-upload."
4. **Tests:** data source, repository and cubit success and failure; old boxes deleted; upload refused by the check; notes screen. Goldens for the notes viewer if the overlay appears in them.
5. **Docs:** spec status, `docs/05` PDF row, `docs/STATUS.md`.

## Effect on users

After PR 2, a tab opened before the deploy cannot open notes until it is refreshed, and an older app build cannot open notes until it is updated. Production is not deployed yet.

**Rollback:** a new migration restoring the student Storage policy, plus a revert of the client.

## Verification

- **Local:** Deno tests and `deno check`; `dart format` on changed files; `flutter analyze --fatal-infos`; notes, teacher notes and router tests at `-j 2`, run in parallel parts. pgTAP and the full client suite run on CI (Docker is off here).
- **Staging, after PR 2:**
  - One temporary note opened as a student in the app; the stamp is visible and readable, including at 360 px.
  - The saved network response has the stamp on every page.
  - The Storage object requested directly as a student is refused.
  - No device header and an unknown device are refused.
  - The second open comes from the cache, and access is still checked.
  - The temporary note is deleted.
  - The student part needs a student sign-in from the owner, or the owner's approval to switch the samy account to student briefly, as last time.
