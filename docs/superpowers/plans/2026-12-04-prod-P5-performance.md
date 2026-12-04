# P5 performance: deferred teacher + mock hub, notes PDF cache

## Context
P5 of the prod readiness plan (`docs/superpowers/specs/2026-11-21-prod-readiness-design.md`, updated in worktree `C:\Users\Lenovo\sat-east-p5`).
- **Bundle:** web `main.dart.js` is 5.13 MB after wave 1, and students download the whole teacher area on first load.
- **Notes:** every open re-downloads the full notes PDF.

Owner decisions (2026-12-04):
- **What to defer:** the teacher area and the mock hub load on demand. Quiz stays in the main bundle.
- **Notes cache:** capped at 50 MB, most recently used kept.
- **DI rule exception:** allowed and recorded in ADR-011.
- **Mock exam screen gap:** STATUS.md is corrected now, and the screen is built after P5.

k6 stays blocked until the owner provides `STAGING_JWT_SECRET`.

Already written (uncommitted) in `sat-east-p5`, on branch `perf/P5-deferred-teacher`:
- ADR-011
- the ADR index
- the CLAUDE.md B.6 note
- the P5 spec section
- the STATUS.md fixes

Two PRs, one worktree each, off `origin/main`. They touch different files.

## PR 1: deferred teacher + mock hub (`perf/P5-deferred-teacher`, includes the docs above)
Facts from research:
- `lib/core/di/injection.dart` eagerly imports and registers all teacher code (course builder, teacher mock, questions, review, settings, notes, videos with `http`, `video_picker`, `video_transcoder`). It also registers `MockHubCubit` and `MockExamCubit`.
- `main.dart` calls `configureDependencies`, so all of that lands in `main.dart.js`.
- Teacher screens are imported only by `app_router.dart` (lines 36-46) and `injection.dart`.
- An existing deferred pattern sits in `app_router.dart:585-688` (`_DeferredNotesViewer`, `_DeferredVideoPlayer`, each a hand-copied FutureBuilder wrapper).

Steps:
1. **DI modules.**
   - Create `lib/core/di/teacher_module.dart` with `registerTeacher(GetIt)`, containing all teacher registrations moved verbatim from `injection.dart` along with their imports.
   - Create `lib/core/di/mock_module.dart` with `registerMock(GetIt)` for `MockHubCubit`, `MockExamCubit` and their repo/data source.
   - Make both functions idempotent by checking `isRegistered<SentinelType>()`.
   - `injection.dart` imports them `deferred as` and exposes `Future<void> ensureTeacher()` and `ensureMock()` (`loadLibrary()` then register).
2. **Deferred screen barrels.**
   - Create `lib/core/router/teacher_routes.dart`, which builds the `TeacherShell` and teacher screens through functions taking path params.
   - Create `lib/core/router/mock_routes.dart` for `MockHubScreen` and `MockPreExamScreen`.
   - `app_router.dart` imports both `deferred as` and no longer names any teacher or mock type.
3. **One shared deferred-route widget.**
   - Create `lib/core/router/deferred_route.dart`, taking a `Future<void> Function() load` and a `WidgetBuilder`, with loading, error and retry states.
   - Its error and retry copy comes from an existing core copy file, or `LearningCopy`-style core copy.
   - The new routes use it. Migrating notes and video to it is optional, and only if it is a pure swap.
4. **Tests first.**
   - Unit-test the idempotent `register*` functions and `ensure*` (registered once, a second call is a no-op).
   - Widget-test `DeferredRoute` for the loading, error and retry paths.
   - Keep `test/core/router/app_router_test.dart` green: pre-registered fakes must survive because registration is idempotent.

## PR 2: notes PDF device cache (`perf/P5-notes-cache`)
Facts from research:
- `NotesViewerCubit.load` (`features/notes/presentation/cubit/notes_viewer_cubit.dart`) builds `'$topicId/$assetId.pdf'` and calls `NotesRepository.download(path)`, which goes `NotesRemoteDataSource` → `storage.from('notes').download` and returns `Uint8List`. Storage RLS `notes: read accessible object` is enforced on that call.
- On a successful result the cubit already calls `mark_notes_opened`, so a cache hit inside the repository keeps that signal with no cubit change.
- hive_ce is already set up in `main.dart` (boxes `device`, `settings`, `pending_answers`).
- Settings are read with `from('settings').eq('key', …)` in `injection.dart` (example: `notes_max_mb`, line 614).

Steps:
1. **Migration.**
   - Create `supabase/migrations/<ts>_p5_notes_cache_setting.sql` from `supabase/templates/`. It seeds `notes_cache_max_mb` = 50 (`on conflict do nothing`).
   - Add a pgTAP test in `supabase/tests/` asserting the row exists.
2. **Data layer.**
   - Create `features/notes/data/datasources/notes_cache.dart`. It uses a hive_ce `LazyBox<Uint8List>` `notes_pdf` for the bytes, plus an index box holding key → (size, lastUsed) with a running total.
   - The key is `userId:assetId`.
   - `put` evicts the oldest entries until the total fits the cap.
   - `clear()` empties the cache on sign-out.
   - The clock is injected.
3. **Repository flow** (`NotesRepositoryImpl.download`):
   1. If the cache has the path, run the access check `storage.from('notes').exists(path)` (same RLS, no bytes).
      - If access is allowed, return the cached bytes.
      - If access is denied, evict that entry and return the mapped `AppError`.
      - On a network error, fall through to the normal download so its error path is used.
      - Check the `exists`/`info` API in storage_client with `read_package_uris` before writing code. If it isn't there, use `info(path)` instead.
   2. On a cache miss, download, then store the bytes, best effort: a cache write failure is logged and never fails the open.
4. **Sign-out.** The sign-out flow calls `NotesCache.clear()`, wired in `injection.dart`. Box opening goes in `main.dart` next to the others.
5. **Tests first.**
   - Cache: LRU eviction by bytes, cap boundary, per-user key isolation, and `clear`.
   - Repository: cached and allowed means no download call; cached and denied means evicted plus an error; a miss means download plus store; a cache failure still returns the bytes.
   - Cubit: an existing test still proves a cached open calls `mark_notes_opened`.

## Implementation and review loop
- **Who:** each PR goes to the `implementer` agent (Sonnet) in the background, with tests first and no commits.
- **Gates I run myself** in the worktree:
  - `dart format --output=none --set-exit-if-changed lib test`
  - `flutter analyze --fatal-infos`
  - the feature tests
  - the full `flutter test -j 2 --reporter failures-only`, where only the 15 known golden failures are allowed
  - for PR 2, also `scripts/db-reset.ps1` and `scripts/db-test.ps1`
- **Reviews:** `/flutter-code-review`, then the `code-reviewer` agent.
- **Shipping:** I commit, push and open the PR, and the owner merges once CI is green.

## Verification
- **PR 1, build proof.**
  - Run `flutter build web --release --dart-define-from-file=env/prod.example.json` on `origin/main` and on the branch, and record the `main.dart.js` size. The baseline is 5,129,135 bytes.
  - `grep` one teacher-only copy string (for example from `teacher_videos_copy.dart`): it must be absent from `main.dart.js` and present in a `main.dart.js_*.part.js`. Do the same for one mock-hub string.
- **PR 1, manual check.** In local Chrome, sign in as a teacher, open `/teacher`. The loading state shows briefly, then the course builder. Then navigate to questions, review and videos. As a student, open `/mock-exams`.
- **PR 2.**
  - Unit and repository tests.
  - In local Chrome, open the same notes twice. The second open must show no `storage/v1/object/notes` download in the network panel, only the access check. Sign out, sign in as a different student, and confirm the notes download again.
- **Docs.** Update the STATUS.md P5 line with the measured size after PR 1 merges.
