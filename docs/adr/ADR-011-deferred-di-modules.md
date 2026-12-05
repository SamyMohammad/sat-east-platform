# ADR-011: Deferred DI modules for the teacher area and the mock hub

**Status:** Accepted · **Date:** 2026-12-04 · **Deciders:** Developer

## Context
P5 (prod readiness) asks to defer the teacher area and the mock routes so students download less on first load (NFR-03). The web `main.dart.js` is 5.13 MB after wave 1 (#123).

Deferring only the screen imports in `app_router.dart` barely helps. `lib/core/di/injection.dart` imports and registers every teacher and mock cubit, repository and data source, plus `http`, `video_picker` and `video_transcoder`, and `main.dart` calls it at startup. dart2js keeps anything reachable from `main` in `main.dart.js`, so those classes stay in the first download whatever the router does.

CLAUDE.md B.6 says registrations live only in `lib/core/di/injection.dart`.

## Decision
1. Teacher registrations, and the student mock hub registrations, move into their own libraries under `lib/core/di/` (for example `teacher_module.dart`, `mock_module.dart`). Each exports one `register…(GetIt)` function that is idempotent: it returns early when its sentinel type is already registered.
2. `injection.dart` imports these modules `deferred as` and exposes `Future<void> ensureTeacher()` / `ensureMock()`: `loadLibrary()`, then register. It stays the single entry point for DI.
3. The router builds the teacher subtree (`TeacherShell` and its screens) and the mock screens from deferred barrel libraries, through one shared deferred-route wrapper that awaits the matching `ensure…()` and shows loading, error and retry states.
4. Code reachable from `main` never names a type from a deferred module, not even as a `getIt<T>()` type argument. Otherwise dart2js pulls the class back into `main`.
5. The split is verified with a release web build, not a test: the size before and after, plus one teacher-only string that must be absent from `main.dart.js` and present in a `*.part.js`.

This is an approved exception to CLAUDE.md B.6: registrations may live in deferred modules under `lib/core/di/`, loaded only through `injection.dart`.

## Options considered
| Option | Pros | Cons |
|---|---|---|
| Deferred DI modules under `core/di/` (chosen) | Real split; DI still has one entry point | Exception to B.6; type-naming discipline needed |
| Defer only the screen imports | No rule change | Near-zero saving: cubits, repos and packages stay in `main` |
| Register teacher DI lazily inside each screen | Simple | Spreads DI across features; breaks B.6 far more |
| Separate teacher web app | Biggest split | Second build, deploy and auth surface; out of scope for the beta |

## Consequences
- First visit to a teacher or mock page shows a short loading state while its part downloads.
- Router tests that pre-register fakes keep working because the register functions are idempotent.
- Test fakes for a deferred module must include its sentinel (`ReviewCountsCubit` / `MockHubCubit`), and a future `/mock-exams/run` route must go through `mockRoute`.
- Widget tests call the `@visibleForTesting` `preloadDeferredModules()` (injection) and `preloadDeferredRoutes()` (router) in `setUpAll`: a `loadLibrary()` inside the tester's fake-async zone can hang, and deferred prefixes belong to the importing library, so tests can't load them directly.
- Measured (P5 PR 1): `main.dart.js` 5,129,135 → 4,730,701 bytes (−398 KB); teacher and mock hub code sits in `*.part.js`.
- Later candidates for the same pattern (only if measured): `VideoPlayerCubit`, `NotesViewerCubit` and the HLS web engine, whose screens are already deferred but whose DI is not.
