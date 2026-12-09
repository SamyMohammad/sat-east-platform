# MCK-01 — Student mock exam screen (`/mock-exams/run/:groupId`) + basic finished screen

## Context
PR #92 merged the mock data layer, `MockExamCubit` (+ tests), the hub and the pre-exam page, but the exam screen itself was never built. Start/Resume navigate to `AppRoutes.mockRun(groupId)`, which has no route, so students land on an error page (STATUS lane A gap, found 2026-12-04). This story finishes Tasks 4–5 of `docs/superpowers/plans/2026-11-17-mock-student-screens.md`. Brainstorm decisions (2026-12-06, recorded in `docs/STATUS.md`): build the basic finished screen in the same PR; port the old WIP and drop the old worktree (done).

Worktree: `C:/Users/Lenovo/sat-wt-mock-exam`, branch `feat/MCK-01-mock-exam-screen` from `origin/main`. Already staged there: the old WIP's `mock_copy.dart` exam strings + `QuestionView.submitLabel` / `onReview` hooks (applied cleanly on the restyled `QuestionView`), and the STATUS edit.

## Carried decisions (from the Nov 17 plan, unchanged)
- No calculator (Desmos on hold). Own reference sheet via `MathText`.
- Eliminator: per-choice strike-through, persisted through the outbox.
- Leaving is allowed with a notice that the clock keeps running; Resume from the hub.
- End-of-module review page → confirm → submit. Gap view with countdown + "Start module 2 now". No way back to module 1.
- Server owns time, route and score; the client only renders the cubit's state.

## What already exists (reuse, don't rebuild)
- `MockExamCubit` API: `start, select, sprChanged, toggleMark, toggleEliminate, goTo, next, prev, toggleTimer, openReview, closeReview, timeUp, submitModule, startModule2, retryResult` — `features/mock/presentation/cubit/mock_exam_cubit.dart`. States: Loading / Failed / Module / Gap / Finished — `mock_exam_state.dart`. DI: `getIt<MockExamCubit>(param1: groupId)` — `core/di/mock_module.dart:35`.
- `QuestionView` already supports elimination via `AnswerState.eliminated` + `onEliminate` / `onRestore` (homework uses it: `features/homework/presentation/widgets/homework_question.dart:84-91`). Pass `cubit.toggleEliminate` to both. No new eliminator code in shared widgets.
- `QuestionView.submitLabel` (default `'Submit quiz'`, keep — quiz tests/goldens depend on it) and `onReview` (opens the caller's review page instead of the built-in navigator/dialog).
- Screen pattern to copy: `features/quiz/presentation/screens/quiz_screen.dart`, `widgets/quiz_question.dart`, `widgets/quiz_notices.dart` (save/submit banners).
- Deferred routing: `mockRoute(() => ...)` helper in `core/router/app_router.dart:119-132`, library `core/router/mock_routes.dart`; top-level route style = teacher routes (`app_router.dart:178-303`); leave guard via GoRoute `onExit` (`app_router.dart:262,276,389`).
- Shared: `MathText` (`core/math_render/math_text.dart`), `showAppDialog` / `AppDialog`, `showSubmitConfirmDialog` (`question_view/parts/submit_dialog.dart`), `ErrorRetry`, `AppSkeleton`, `AppBanner`, `EmptyState`, `LoadingButton`.

## Tasks (implementer, Sonnet; tests first; one after another — they share files)

### Task A — route + screen shell + module view
- `core/router/mock_routes.dart`: `Widget mockRun({required String groupId}) => MockExamScreen(groupId: groupId);`
- `app_router.dart`: top-level `GoRoute('/mock-exams/run/:groupId')` (outside the student shell, so no nav), `child: mockRoute(() => mock_routes.mockRun(groupId: ...))`, with `onExit` → leave dialog (`MockCopy.leaveTitle/leaveBody/keepGoing/leaveButton`) only while the state is `MockExamModule` and not submitting. Signed-in only (existing redirect suffices).
- `features/mock/presentation/screens/mock_exam_screen.dart`: `BlocProvider(create: getIt<MockExamCubit>(param1: groupId)..start())`; `BlocBuilder` with `buildWhen` on state *type* switching Loading → `AppSkeleton`, Failed → `ErrorRetry` (+ back to hub), Module → `MockModuleView` (or `MockReviewPage` when `reviewOpen`), Gap → `MockGapView`, Finished → `MockFinishedView`. Error copy via `MockCopy.errorTitle/…`, never raw text.
- `widgets/mock_module_view.dart`: `QuestionView` in `QuizMode` (title `module.title`, `warnAt = warnS`, `timeBudget = timeLimitS`, answered/marked index sets), `AnswerState(selected/sprText/marked/eliminated)`, callbacks null while `submitting`, `onEliminate/onRestore: toggleEliminate`, `submitLabel: MockCopy.submitModuleN(n)`, `onReview: cubit.openReview`, `onBack` → `context.go(AppRoutes.mockExams)` (triggers `onExit` dialog). `widgets/mock_notices.dart`: save error / submit error + retry (`submitModule`) / submitting banners, modelled on `quiz_notices.dart`.
- Tests (`MCK-01: …`): screen creates/starts/closes one cubit; state → view mapping; QuestionView receives the right mode/answers and its callbacks call the cubit (incl. eliminate); callbacks disabled while submitting; save/submit banners; router test: run route opens cold, no shell nav, leave dialog on back during a module; quiz still says "Submit quiz".

### Task B — review page, reference sheet, gap view
- `widgets/mock_review_page.dart`: `MockCopy.reviewTitle(n)`, `answeredOf`, `reviewIntro`; grid of question numbers with answered / unanswered / marked states (reuse navigator cell look from `question_view/parts/` if a public cell widget exists, else small local cell); tap → `goTo(i)` + `closeReview`; "Back to questions"; "Submit module N" → confirm dialog (`MockCopy.confirmBody(unanswered)`) → `submitModule`. Timer stays visible.
- Reference sheet: add an optional `trailing` widget slot to `ExamBar` (`question_view/parts/exam_bar.dart`, replacing the end spacer in both layouts) and a matching `examBarTrailing` pass-through on `QuestionView` (default null → existing goldens byte-identical). Mock passes a "Reference" button opening `widgets/mock_reference_sheet.dart` (bottom sheet on compact, dialog on wide) with our own formulas in `MathText`: circle area/circumference, rectangle, triangle, Pythagorean theorem, special right triangles (30-60-90, 45-45-90), box/cylinder/sphere/cone/pyramid volumes, 360° / 2π radians, 180° triangle sum, arc length and sector area.
- `widgets/mock_gap_view.dart`: `gapTitle(1)`, `gapBody`, countdown `mm:ss` from `remaining`, `LoadingButton(gapStart)` busy while `startingModule2`, error banner + retry when `error != null`. No score/route text.
- Tests: review counts + jump + confirm text for 0/1/n unanswered; reference opens/closes; ExamBar trailing absent by default; gap countdown, button calls `startModule2`, no score text.

### Task C — basic finished view
- `widgets/mock_finished_view.dart` for `MockExamFinished`: loading → skeleton; `resultError` → `ErrorRetry(onRetry: retryResult)`; result → estimated range "est_low–est_high" (or raw scores only when null), route label (copy for each route value), correct per module (`rawM1`, `rawM2`), per-domain table (`correct / total`), note "Estimate — official scoring uses a different, unpublished model", button back to the hub. Add copy to `mock_copy.dart`. Remove the unused `finishedBody` string if superseded.
- Tests: null range, read failure → retry calls `retryResult`, domain rows, back button.

### Goldens (after A–C)
`test/goldens/features/mock_student_golden_test.dart` (tag `golden`, pinned `MockCubit` states, not the real ticker): module MCQ with an eliminated choice, module SPR, warning state, review page, gap, reference sheet, finished (with and without range) — light/dark × 360/1280 where meaningful. Confirm no existing `qv_quiz_*` / question_view baseline changes.

## Docs (router, before PR)
`docs/04` rows S-29/S-30/S-31 note what exists (basic S-31; full report part 4); `docs/STATUS.md` lane A → merged state after merge.

## Verification
- From `apps/client/`: `dart format .`, `flutter analyze --fatal-infos`, `flutter test -j 2 --exclude-tags golden`, then only the new golden file. I run the gates myself and read the diff hunks.
- `/flutter-code-quality:review-gate` → `/flutter-code-review` → `code-reviewer` (focus: leave/onExit flow, double submit, timer/gap UI, no shell on run route) → git (branch exists; commit, push, PR `feat(mock): MCK-01 student mock exam screen`).
- Local run in Chrome at 360 and 1280 against local Supabase with a seeded mock: start → answer/eliminate/mark → review → submit → gap → module 2 → finished; reload mid-module resumes. Staging check after merge per the Nov 17 plan (with owner's OK for cleanup).

## Out of scope
Part 4 question review / drill set, Desmos, EST mock, mobile builds, skills-total pool filter.
