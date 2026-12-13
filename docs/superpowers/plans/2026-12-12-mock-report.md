# MCK-04 (basic) — Mock score report (S-31) + mock bank out of the skill totals

## Context
Parts 1–3 of the SAT mock are merged: assembly (#87), teacher screen (#88), engine (#89, #91, #93), hub (#92), exam screen (#137). After module 2 the student sees only `MockFinishedView`: range, route, correct per module, accuracy per domain. They can't see accuracy per skill or any question, and they can't reopen the result later, because a finished form on the hub has no button.

This story finishes Part 4 of `docs/superpowers/specs/2026-11-12-mock-sat-design.md` and settles STATUS "Open: Mock bank in skill totals".

Worktree: `C:/Users/Lenovo/sat-wt-mck4`, branch `feat/MCK-04-mock-report` from `origin/main` (`a6a4649`). Work only there; other checkouts are stale.

Reserved for this lane: migrations `20261212100000`..`20261212100900`, pgTAP files `67`–`69`. This plan uses two migrations and tests `67`, `68`; `69` stays free.

## Goal
1. The finished mock shows the full basic report: estimated range with the "estimate" note, route, correct per module, accuracy per domain **and per skill**, then **every question** with the student's answer, the key and the explanation, wrong ones first.
2. The student reopens a report from the hub ("View report" on a finished form).
3. "X of Y questions solved" on the Skills page no longer counts the mock bank. Mock answers still feed mastery.

## Out of scope
- Ask AI entry points (lane B).
- Rest of MCK-04: drill set, time-per-question chart, marked-question list. Also MCK-05/06/07/08 (score history included).
- The `QuestionView` per-second rebuild: separate PR, see the last section.
- Regrading, teacher view of a student's report, a `mock_complete` analytics event.
- Any change to the quiz / homework report behaviour.

## Decisions (defaults chosen here; the spec left them to the builder)
| # | Decision |
|---|---|
| R-1 | **No new RPC returns keys.** `get_attempt_review` accepts `mock_module` attempts, one module per call. CLAUDE.md rule 1 already lists it, and docs/08 §2.1 promises exactly this. |
| R-2 | The two attempt ids come from a direct RLS read of `attempts`, like the existing `mock_results` read. No extra RPC. |
| R-3 | The report lives on the existing run route `/mock-exams/run/:groupId`. That route already resolves a finished group to `MockFinishedView`, also on a cold open. No new route. |
| R-4 | The score shows first, as today. Skills and questions load below it in their own `MockReportCubit`, with their own skeleton and retry. A failed question load never hides the score. `MockExamCubit` is not touched. |
| R-5 | Wrong-first order: incorrect and unanswered questions, then correct ones; inside each group by module, then by position. Two headings with counts. Each card is labelled "Module 1 · Question 5" (original position). |
| R-6 | Per-skill numbers = both modules' `summary.skills` summed by skill code, ordered by name then code (the server's order). A question with two skills counts under both, as in quiz and homework. |
| R-7 | Keys and explanations are visible for both modules as soon as the group has a `mock_results` row, and never before. Like quiz review, no enrolment check: the owner can read their own finished attempt. |
| R-8 | An unfinished mock module answers `invalid_input`, the same as an unknown id, so nothing is revealed. Tests 54 L150 and L160 already pin this. |
| R-9 | The hub adds `group_id` per form, set only for `finished` forms. An unfinished one keeps using `active_group`. |
| R-10 | Skill totals: `mock_reserve` is excluded from `summary.total`, `summary.solved`, `topics[].total` and `topics[].solved`. It stays in `graded_answers`, `recent_*`, `skills`, `domains`, `weak`, `trend` and topic `level`, because those describe mastery. A published topic that holds only mock questions drops out of `topics[]`. |
| R-11 | The report body is wrapped in `ProtectedContent(watermark: true)`, as `QuestionView` is. It shows the frozen mock bank with its keys. |

Known limit, accepted: the hub lists forms of the student's current `mock_set_no` and needs an active enrolment. After a renewal to a new set, or after expiry, an old report is reachable only by its URL. Score history (MCK-06) is the fix.

## Facts found in the code (verified at `a6a4649`)
**Server**
- Latest `get_attempt_review`: `supabase/migrations/20261104100000_anl02_review_skills.sql`.
  - L25 allows only `quiz` and `homework`.
  - L35–37 derives key visibility from `topic_progress` by `topic_id`, which is null on mock attempts.
  - L54–58 builds the summary from `meta -> 'report'`. Mock attempts have no `report`; module 1 `meta` holds `blueprint`, `route`, `gap_until`. Without a change the client parser throws.
- `private.finish_mock_module` (`20261116100000_mck03_mock_hardening.sql` L274–390) writes `score_raw`, `score_total`, `score_pct` on both attempts, one `mock_results` row per group, and an answer row for every unanswered question (`{"value": null}`, `is_correct` false).
- RLS (`20261113100100_mck03_mock_engine.sql` L18–34) shows `attempts` rows of a mock only once the group has a `mock_results` row. `20261125100000_p3_revoke_dml_grants.sql` kept `select`. Test 52 proves both rows are readable after module 2.
- Latest `get_mock_hub`: `20261120100000_mck09_unlock_all_topics.sql` L93–143. It returns no group id per form.
- Latest `get_my_skills`: `20261203100000_anl01b_skills_charts.sql`.
  - L57 total, L58–60 solved and graded, L63–72 recent, L154–160 topic counts.
  - `private.course_questions` (`20261103100200` L7) returns `pool`. `private.course_graded_answers` joins it, so filtering inside `course_questions` would also drop mock answers from mastery. **Don't change the helper.**
- Mastery already follows the spec: `private.apply_mastery` (`20261103100000_anl01_mastery.sql` L65–70) maps `mock_module` to the `mock` weight (1.5 in `mastery_weights`). Don't touch it.
- **Bug found, fixed here:** the `recent_*` query (L63–72) counts a `mock_module` as soon as it is submitted. `course_graded_answers` requires a `mock_results` row; this copy doesn't. During the gap or module 2, `recent_correct` therefore reveals the module-1 score, and with it the route (the threshold is readable in `settings.mock_blueprint_sat`). Home shows this number. The spec forbids that. It needs the mock questions to sit in a **published** topic, because `course_questions` filters on `t.is_published`; the demo bank is in an unpublished topic, so staging may not show it.

**Client** (under `apps/client/`)
- `MockFinishedView` (`lib/features/mock/presentation/widgets/mock_finished_view.dart`) renders `MockExamFinished.result`. The back button is at the bottom.
- `MockExamScreen` (`.../screens/mock_exam_screen.dart` L36–49) provides `MockExamCubit` and knows `groupId`.
- `MockHubScreen._action` (`mock_hub_screen.dart` L102) returns null for finished forms. `MockFormCard` L35 knows only Start / Resume.
- `MockRemoteDataSource` takes a `readResult` table reader (`mock_remote_data_source.dart` L14–31), wired in `lib/core/di/mock_module.dart` L23.
- `ReviewQuestionCard` lives in `lib/features/attempt_review/presentation/widgets/` and takes an `index`. `SkillBreakdown` is already in `lib/shared/widgets/`. `AttemptReviewRepository` is registered in the main `injection.dart` L272.
- ADR-011: mock code is deferred. Mock code may name main types. Code reachable from `main` must never name a mock type.
- `MockPageColumn` is a `ListView`, so its children mount lazily **only if each card is a direct child**. Don't wrap the cards in a `Column`.

## Server contract
Errors stay the docs/07 §9 codes; nothing new. No new table or policy. All three functions keep their signature, `security definer`, `set search_path = ''`, `revoke ... from public, anon` and `grant execute ... to authenticated`.

| RPC | Change |
|---|---|
| `get_attempt_review(p_attempt_id uuid)` | Also accepts an own `mock_module` attempt whose group is finished. Same JSON shape. `summary`: `score_raw/total/pct` from the attempt columns, `pass_mark` and `passed` null, `keys_visible` true, `skills` for that module. Checks in order: `not_authenticated` → null, unknown or unsupported kind: `invalid_input` → other owner: `forbidden` → mock not finished: `invalid_input` → `attempt_not_submitted`. `meta` is never returned. |
| `get_mock_hub(p_course_id uuid)` | Each form gains `group_id`: uuid when `state = 'finished'`, else null. |
| `get_my_skills(p_course_id uuid)` | Same shape. Values change per R-10, plus the `recent_*` fix. |

Table read added on the client: `attempts` → `id, module_no` where `mock_attempt_group = groupId` and `kind = 'mock_module'` (RLS: own, finished mocks only).

## Tasks
Tests first in every task. The implementer never commits. Order: 1 and 2 are SQL only and can run in parallel with 3. Then 4 → 5 → 6 (they share files).

### Task 1 — Server: mock report
Files:
- new `supabase/migrations/20261212100000_mck04_mock_report.sql`
- new `supabase/tests/67_mock_report.test.sql`

Migration (header comment, then two `create or replace` functions with their revoke/grant lines):
1. `get_attempt_review`: copy the whole body of `20261104100000` and change only this:
   - the kind check allows `('quiz', 'homework', 'mock_module')`;
   - straight after the `forbidden` check:
     ```sql
     if v_att.kind = 'mock_module' and not exists (
       select 1 from public.mock_results r
       where r.group_id = v_att.mock_attempt_group and r.user_id = v_uid) then
       raise exception 'invalid_input';  -- unfinished mock: same answer as an unknown attempt
     end if;
     ```
   - key visibility: `v_att.kind in ('homework', 'mock_module') or exists (...)`;
   - the report source:
     ```sql
     v_report := case when v_att.kind = 'mock_module'
       then pg_catalog.jsonb_build_object('score_raw', v_att.score_raw,
              'score_total', v_att.score_total, 'score_pct', v_att.score_pct)
       else v_att.meta -> 'report' end;
     ```
2. `get_mock_hub`: copy the body of `20261120100000` L93–143 and add to each form object:
   `'group_id', case when r.id is not null then m1.mock_attempt_group end`.

pgTAP `67` (reuse the fixture approach of `52_mock_engine.test.sql` L1–88: SAT course, template, M1/M2E/M2H of 4 questions, first/step unlock rule; ids prefixed `67000000-`). Give one question two skills and leave one unanswered. Cases, named `MCK-04: ...`:
- module 1 in progress, in the gap, and while module 2 runs: `get_attempt_review` on each existing module → `invalid_input`;
- another student, before and after the finish → `forbidden`;
- after module 2: both modules return `keys_visible` true, the right `score_raw/total/pct`, null `pass_mark` and `passed`, and questions in form order;
- mcq key is `{choice}`, spr key is `{text}`, `explanation_md` present on every question, the unanswered one has `my_answer` null and `is_correct` false;
- `summary.skills` counts per module, with the two-skill question under both skills;
- the payload text contains none of `blueprint`, `gap_until`, `route`;
- a finished mock stays readable after the enrolment expired;
- hub: `group_id` is null while locked, available or in progress, and equals the group once finished;
- grants: `authenticated` yes, `anon` no, for both functions.

Acceptance: tests `22`, `43`, `47`, `52`, `53`, `54` pass unedited.

### Task 2 — Server: mock bank out of the skill totals
Files:
- new `supabase/migrations/20261212100100_anl01_skills_mock_pool.sql`
- new `supabase/tests/68_skills_mock_pool.test.sql`

Migration: `create or replace function public.get_my_skills`, copied whole from `20261203100000`, with four edits:
1. `v_total`: add `cq where cq.pool <> 'mock_reserve'`.
2. `v_solved` and `v_graded`:
   ```sql
   select (count(distinct g.question_id) filter (where g.is_correct and cq.pool <> 'mock_reserve'))::int,
          count(*)::int
     into v_solved, v_graded
   from private.course_graded_answers(v_uid, p_course_id) g
   join private.course_questions(p_course_id) cq on cq.question_id = g.question_id;
   ```
3. `recent_*`: use the same kind rule as `private.course_graded_answers`:
   ```sql
   and (a.kind in ('practice', 'review')
        or (a.kind in ('quiz', 'homework') and a.status = 'submitted')
        or (a.kind = 'mock_module' and a.status = 'submitted'
            and exists (select 1 from public.mock_results r
                        where r.group_id = a.mock_attempt_group and r.user_id = a.user_id)))
   ```
4. Topic `counts` CTE: `from cq where cq.pool <> 'mock_reserve' group by cq.topic_id`. Leave `topic_skills` unfiltered.

The header comment states why the filter is here and not in `private.course_questions`.

pgTAP `68` (fixture style of `46_get_my_skills.test.sql`). Topic 1, published: 2 practice, 1 quiz, 2 `mock_reserve`. Topic 2, published: only `mock_reserve`, with a skill used nowhere else. One submitted mock group inserted as rows, first without and then with its `mock_results` row. Cases, named `ANL-01: ...`:
- `summary.total` is 3 and topic 1 `total` is 3; topic 2 is not in `topics`;
- a correct mock answer does not raise `summary.solved` or topic `solved`; a correct practice answer does;
- before the `mock_results` row: `graded_answers`, `recent_answers`, `recent_correct` ignore the mock (the leak regression; it fails on the old function);
- after it: all three include the mock answers;
- the mock-only skill is still in `skills` with its `skill_mastery` values and counts in `domains[].total`;
- grants unchanged.

Acceptance: tests `46`, `52`, `58` pass unedited (52 expects `graded_answers` 8 after a mock).

### Task 3 — Client: share the review card (pure refactor)
CLAUDE.md A.2: a second feature now uses the card.

Files:
- new `lib/core/attempts/review_question.dart`: move the `ReviewQuestion` class here;
- `lib/features/attempt_review/domain/entities/attempt_review.dart`: import it and `export ... show ReviewQuestion`;
- move `lib/features/attempt_review/presentation/widgets/review_question_card.dart` → `lib/shared/widgets/review_question_card.dart`;
- `lib/features/attempt_review/presentation/attempt_review_copy.dart` and `.../screens/attempt_review_screen.dart`;
- new `test/shared/widgets/review_question_card_test.dart`.

Behaviour:
- The card takes `required String label` instead of `index`. `AttemptReviewScreen` passes `AttemptReviewCopy.question(i)`.
- The strings only the card uses (`myAnswer`, `correctAnswer`, `explanation`, `unanswered`, `correct`, `incorrect`) become private constants in the card file and leave `AttemptReviewCopy`. `lib/shared` must not import a feature.

Tests: the card shows the given label; unanswered shows "Unanswered" and "Incorrect"; key and explanation are hidden when `keysVisible` is false, even if set.

Acceptance: `test/features/attempt_review/` passes unedited; quiz and homework reports look the same.

### Task 4 — Client: data, domain, cubit
Files:
- `lib/features/mock/domain/entities/mock_entities.dart`: `MockHubForm.groupId` (`String?`, optional, in `props`); new `MockModuleAttempt({moduleNo, attemptId})`.
- new `lib/features/mock/domain/entities/mock_report.dart`:
  - `MockReportQuestion({moduleNo, number, question})`, `number` 1-based;
  - `MockReport({skills, missed, correct, keysVisible})`;
  - pure `MockReport buildMockReport(List<({int moduleNo, AttemptReview review})> modules)` implementing R-5 and R-6. `keysVisible` is true only if every module's is.
- `lib/features/mock/domain/repositories/mock_repository.dart`: `Future<Result<List<MockModuleAttempt>>> moduleAttempts(String groupId)`.
- new `lib/features/mock/domain/usecases/load_mock_report.dart`: `LoadMockReport(MockRepository, AttemptReviewRepository)`; `call(groupId)` → `Result<MockReport>`. A use case, because it joins two repositories. It loads the attempts, requires exactly modules 1 and 2 (else `Failure(AppError(ErrorCodes.internal))`), loads both reviews in parallel, and returns the first failure in module order.
- `lib/features/mock/data/datasources/mock_remote_data_source.dart`: `MockAttemptsReader` typedef, `supabaseMockAttemptsReader(client)`, a required `readAttempts` constructor parameter, and `moduleAttempts` with the same catch blocks as `result`.
- `lib/features/mock/data/models/mock_models.dart`: parse `form.group_id` (missing or null → null; blank or not a string → `FormatException`); `mockModuleAttemptFromJson` (reuse `_moduleNo`).
- `lib/features/mock/data/repositories/mock_repository_impl.dart`.
- new `lib/features/mock/presentation/cubit/mock_report_cubit.dart` and `mock_report_state.dart`: `MockReportCubit(LoadMockReport, String groupId)`; sealed `Loading / Loaded(report) / Failed(error)`; `load()` emits Loading then the result, with the generation guard and `isClosed` check of `AttemptReviewCubit`. Retry calls `load()`.
- `lib/core/di/mock_module.dart`: `readAttempts: supabaseMockAttemptsReader(...)`, lazy singleton `LoadMockReport`, `registerFactoryParam<MockReportCubit, String, void>`.

Existing tests to extend:
- `test/features/mock/mock_fakes.dart`: `FakeMockRepository.moduleAttempts`; `groupId` on the finished form in `MockHubFixtures.allStates`.
- `test/features/mock/data/`: `mock_fixtures.dart`, `mock_remote_data_source_test.dart` (constructor calls at L14 and L383), `mock_repository_impl_test.dart` (L26).
- `test/core/di/mock_module_test.dart`: `MockReportCubit` is registered.

New tests (`MCK-04: ...`):
- `test/features/mock/domain/build_mock_report_test.dart`: order across modules; numbers keep the original position; skills merged by code and sorted; a skill in one module only; all correct → `missed` empty; all wrong → `correct` empty.
- `test/features/mock/domain/load_mock_report_test.dart`: success; attempts failure; one module missing → `internal`; a review failure from either module.
- `test/features/mock/presentation/cubit/mock_report_cubit_test.dart`: success, failure, retry after failure, no emit after close, a stale load is dropped.
- Data source: rows parsed; a bad `module_no` or blank id → `internal`; `PostgrestException` mapped; hub `group_id` present, null, missing and malformed.

Acceptance: `flutter analyze` is clean; no file reachable from `main` imports `features/mock` (except the deferred imports already there).

### Task 5 — Client: report UI and hub entry
Files:
- `lib/features/mock/presentation/screens/mock_exam_screen.dart`: replace the `BlocProvider` with a `MultiBlocProvider` (same `ValueKey(groupId)`) that also provides a **lazy** `MockReportCubit` from `getIt<MockReportCubit>(param1: groupId)` and calls `load()` on create. Only the report reads it, so nothing loads before the mock is finished.
- `lib/features/mock/presentation/widgets/mock_finished_view.dart`:
  - the "Back to mock exams" action moves to the top of the page as a `TextButton`, styled as in `AttemptReviewView`, because the page is now long; it appears once;
  - the title becomes `MockCopy.reportTitle` ("Mock exam report"); remove `finishedTitle` and update its two tests (`mock_finished_view_test.dart` L88, `mock_exam_screen_test.dart` L402);
  - the score block, domains and estimate note stay as they are;
  - below it, from `MockReportCubit`:
    - Loading → `AppSkeleton(label: MockCopy.reportLoading)`;
    - Failed → `ErrorRetry` with `MockCopy.errorTitle/errorBody`, retry → `load()`;
    - Loaded → `SkillBreakdown(skills)` if not empty, then "Incorrect or unanswered (n)" with its cards, then "Correct (n)" with its cards; a group with no questions has no heading;
  - the `BlocBuilder<MockReportCubit>` sits **above** `MockPageColumn` and only in the branch where `result != null`, so every card is a direct child of the list (lazy mounting) and the cubit isn't created earlier;
  - wrap the page in `ProtectedContent(watermark: true)`.
- `lib/features/mock/presentation/mock_copy.dart`: `reportTitle`, `reportLoading`, `viewReport` ("View report"), `missedHeading(n)`, `correctHeading(n)`, `reportQuestion(moduleNo, number)` → "Module 1 · Question 5".
- `lib/features/mock/presentation/widgets/mock_form_card.dart`: action label by state (in progress → Resume, finished → View report, else Start); update the doc comment.
- `lib/features/mock/presentation/screens/mock_hub_screen.dart`: `_action` returns `context.go(AppRoutes.mockRun(groupId))` for a finished form with a `groupId`, also while another run is active.

Tests (`MCK-04: ...`), at 360 and 1280 px where layout matters:
- `mock_finished_view_test.dart`: provide a fake `MockReportCubit`; skeleton, error + retry and loaded states; the score stays visible when the report fails; wrong cards before correct ones with the right labels; key and explanation shown; an all-correct report has no "Incorrect" heading; the back button appears once and works; a 44-question report at 360 px has no overflow and mounts fewer than 44 cards.
- `mock_exam_screen_test.dart`: the report cubit is not created during a module or the gap; it loads once, with the route's group id, when the result is shown. Provide the fake where a finished state with a result is pumped (L399).
- `mock_hub_screen_test.dart`: "View report" opens `/mock-exams/run/<groupId>`; a finished form without `group_id` has no button; Start and Resume unchanged.
- `test/core/router/mock_run_router_test.dart`: a finished run still leaves without the dialog. Trap: `registerFakeMockHubCubit` registers the sentinel type, so `registerMock` returns early and `MockReportCubit` is missing from `getIt`. A test that reaches a finished state **with** a result must register a fake one.
- `test/features/nfr07_no_answer_keys_test.dart` passes unedited.

Acceptance: submit module 2 → score at once, then skills and questions on the same page. A reload shows the same report. No Ask AI control, and no score, route or key before module 2 ends.

### Task 6 — Goldens and docs
- `test/goldens/features/mock_student_golden_test.dart`: provide a fixed `MockReportCubit` state. Regenerate only `mock_exam_finished_*` and `mock_hub_loaded_*`; add `mock_report_questions` scrolled to the first wrong card (light 360, dark 1280). Confirm no other baseline changes.
- Docs:
  - `docs/07-backend-logic-and-api.md`: rows `get_attempt_review` (mock rule, check order), `get_mock_hub` (`group_id`), `get_my_skills` (which numbers exclude `mock_reserve`); in "Mock Session", the direct `attempts` read.
  - `docs/08-exam-engine-spec.md`: §2.1 "Nothing before M2 ends" now says what `get_attempt_review` does for mocks; §5 marks which report contents are built and which wait (time chart, marked list, drill set).
  - `docs/04-user-flows-and-screens.md`: S-31 = basic report built, on the run route; S-27 = "View report".
  - `docs/02-prd.md` MCK-04: basic part built, drill set and time analysis open, following the file's convention.
  - `docs/STATUS.md`, by the router after the merge: lane A part 4 done (that row also has a duplicated cell to clean up); remove "Open: Mock bank in skill totals"; add "Open: `QuestionView` rebuilds every second" and "Open: quiz / homework report has no capture protection".

## Follow-up verdict: "QuestionView rebuilds every second with the clock (quiz too)"
**Separate PR.** Reasons:
- Cause: each tick emits a new state with `remaining` (`mock_exam_cubit.dart`, `_tick`). `MockModuleView` (L29–31) and `QuizQuestionView` (`quiz_question.dart` L29–30) rebuild on every state and pass `remaining` inside `QuizMode`, so the whole `QuestionView` rebuilds.
- The fix changes the shared `QuestionView` / `QuizMode` contract, the quiz and the exam-bar tests. The report uses neither `QuestionView` nor a clock, so the two changes share no code (CLAUDE.md A.4).
- It is a cost, not a wrong result, and should be measured with a profile build first.

Direction for that PR (`perf(question-view)`): only `ExamBar`, the warning banner and the time-up gate listen to the clock (for example a `ValueListenable<Duration>`); `buildWhen` / `BlocSelector` ignores changes that only touch `remaining`. Add a test that counts `QuestionBody` builds over several ticks.

## Gates
From `apps/client/`:
- `dart format <changed files>` only. A repo-wide format rewrites about 170 files.
- `flutter analyze --fatal-infos`
- `flutter test -j 1 --exclude-tags golden test/features/mock test/features/attempt_review test/features/skills test/shared/widgets test/core/router test/core/di test/features/nfr07_no_answer_keys_test.dart`
- `flutter test -j 1 test/goldens/features/mock_student_golden_test.dart` (add `--update-goldens` only for the files named in Task 6)
- `flutter test -j 1 test/goldens/features/student_screens_golden_test.dart test/goldens/features/student_screens_layout_test.dart`: never with `--update-goldens`. They render the attempt report, so they prove Task 3 changed nothing visually.

Server: local `supabase start` fails on this machine, so pgTAP, `supabase db lint` and `scripts/api-private-check.ps1` run **only in CI**. Open a draft PR after Tasks 1–2 to get results early. Never report pgTAP as passed from a local run.

Before the PR: `/flutter-code-quality:review-gate` → `/flutter-code-review` → `code-reviewer` (focus: key visibility before the finish, check order in `get_attempt_review`, `recent_*` leak, deferred boundary). PR title: `feat(mock): MCK-04 mock score report; ANL-01 mock bank out of skill totals`.

## Manual check on staging after the merge
1. Finish a mock with wrong, unanswered and correct questions. The score shows first, then skills and questions, wrong first, with keys and explanations.
2. Back to the hub → "View report" → same report. Reload the page → same report.
3. During the break, call `get_attempt_review` with the module-1 attempt id → `invalid_input`.
4. The Skills page total doesn't count mock questions, and mastery moves after the mock.
5. Check 360 px and 1280 px, light and dark.

## Risks
- **Merge before the coupons / codes PR** (`feat/PAY-05-coupons-codes`, migrations `20261212110000` and `20261212110100`). CI runs `supabase db push` without `--include-all`, which refuses a local migration older than the newest one on the remote. If that PR lands first, rename both migrations here to later timestamps before merging, or the staging deploy on `main` fails.
- `get_attempt_review`, `get_mock_hub` and `get_my_skills` are replaced whole. If another lane redefines one first (lane B's review set or regrade is the likely one), rebase onto the newest body instead of the one named here.
- The server and web deploy in the same CI run, but a cached old client ignores `group_id`, and the new client treats a missing `group_id` as "no button". Both orders are safe.
- Students who share a form can pass its keys on after finishing. The spec accepts this (keys and explanations are part of the report); R-11 adds the watermark.
