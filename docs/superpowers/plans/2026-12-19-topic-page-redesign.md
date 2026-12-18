# Topic page redesign (S-15), PR 1 of 2

## Context

The student topic page gives every step equal weight, so the next step is unclear; a passed topic is a
dead end. #168 fixed part of this, but done steps stay open, the current step shows twice, and labels
break DESIGN.md. The approved spec is
`docs/superpowers/specs/2026-12-19-topic-page-redesign-design.md` (already on the PR branch).
Outcome: one path, one open card for the current step, one primary button, and a way on after a pass.

**Where:** worktree `C:\Users\Lenovo\sat-wt-topic`, branch `feat/LRN-02-topic-page`, pushed to
`claude/project-thread-r7bsdz` (#168). `main` is already merged in.

**PR 2 (own plan, right after):** the review set screen (LRN-04). `start_review` has no client caller, so a
student who fails a quiz cannot finish the review that a retake requires.

**Who:** Sonnet `implementer` agents write code and tests, tests first. I review each diff, rerun the
gates and commit. Tasks run one after another because they share files. Every brief names the worktree,
points at this plan and the spec, and says "do not commit". Test names carry the requirement ID
(LRN-02, LRN-04, PRC-02, PRC-03).

## Task 0: Docs (first commit)

- **Spec corrections:**
  - `next_topic` is returned when the next topic is open **or completed**, so a student revisiting an old
    topic still gets the link. The spec says "open" only.
  - "Resume video" picks the first video not yet done. This also changes which video Home's Continue
    button opens, because Home shares `currentStepOf`.
  - An "open" step (available, but not the next one) looks like a done step without the word "Done".
- **Glossary, `docs/14`:** step state (done, current, open, locked) and the finished-student exemption
  (a step counts as done once the student finished practice or passed the quiz).
- **`docs/STATUS.md`, lane E:** a student who fails a quiz cannot finish the required review, because the
  client has no review screen; PR 2 fixes it.
- Copy this plan to `docs/superpowers/plans/2026-12-19-topic-page-redesign.md`.

## Task 1: Server

New migration `supabase/migrations/20261219120000_lrn02_topic_page.sql` (bump if taken), from
`supabase/templates/`. Copy the **latest** body of each function and change only this:

- `public.get_topic` (from `20261218110000_crs_staff_preview.sql`):
  - `next_topic`: `{id, title, sort_label}` of the topic at `pos + 1` from `private.topic_states`, only
    when its status lets the student in (`open` or `completed`); otherwise null. A topic needing access
    is null. The quiz report uses the same lookup in `20261105100000_crs06_free_preview.sql`, but for
    `open` only.
  - `pass_mark`: `private.setting_int('pass_mark')`.
  - `videos[].done`: `coalesce(p.pct,0) >= private.setting_int('video_done_pct')`.
- `private.staff_topic` (same file): `next_topic` null, `pass_mark`, `videos[].done` false.
- `private.homework_state` (from `20261102100000_p1_homework.sql`): when the quiz is passed, return
  `skipped` only if `homework_submitted_at` is null. This keeps `private.quiz_state` safe: it reads
  `homework_state` as a gate only when that column is null.

Keep the existing revokes and grants, and pass the review checklist in `docs/16` §2. Update the `get_topic` row in `docs/07`.

Tests: new `supabase/tests/78_topic_page.test.sql`:
- next topic: open, completed, locked, needing access, last in course
- `pass_mark` and `videos[].done` follow changed settings (below, at and above the threshold)
- passed with submitted homework gives `submitted` plus score and attempt; `start_quiz` still works
- passed without submitted homework stays `skipped`
- staff payload has the same keys

`43_homework.test.sql` must pass unchanged.

## Task 2: Domain and data

- `topic_video.dart`: add `done` (default false). New `topic_link.dart` entity `(id, title, sortLabel)`.
- `topic_detail.dart`: add `TopicLink? nextTopic`, `int? passMark`.
- `topic_model.dart`: parse the new keys with the existing strict helpers. A missing key is accepted
  (client and migration may deploy in either order); a malformed one throws.
- `current_step.dart`: resume the first video that is not `done` and is below 100%, so a video watched
  to 92% is no longer offered before an unwatched one.
- `topic_steps.dart`: keep. It already yields no current step after a pass.

Tests: extend `topic_model_test.dart`, `current_step_test.dart`, `topic_steps_test.dart`, including a
passed topic with submitted homework. Add a Home case for the new
resume order; Home's other tests stay green.

## Task 3: Layout

In `apps/client/lib/features/topic/presentation/`:

- `topic_step_tile.dart`: becomes the single path row, with three forms:
  - **current:** open card with the children and the one primary button
  - **done / open:** one-line summary and status word; a button of at least 48px that toggles the
    children. Use local `setState`, `Semantics(expanded:)`, `FocusRing`, and `AnimatedSize` through
    `AppMotion.resolve`. `ExpansionTile` does not fit the rail and badge.
  - **locked:** one line saying what unlocks it, not pressable
  - keep the rail, the hued `IconTile` and the corner badge
- New `topic_passed_card.dart`: icon and "Topic passed", best score, next topic title, primary button
  ("Go to next topic" or "Back to course"). It replaces `topic_next_step_card.dart`, which is deleted.
- `topic_header.dart`: title, then "Topic 1.1 · 2 of 5 steps done" and `StepSegments`. No eyebrow.
- `topic_content.dart`: compose the states table from the spec. Split each step's body into its own
  widget so the file only composes.
- `topic_video_step.dart`: status words; the bar shows only while partly watched.
- `topic_homework_step.dart`, `topic_notes_step.dart`: drop the `showAction` and lock branches the tile
  now owns.
- `topic_copy.dart`: sentence case; add the summaries ("1 of 3 watched", "11 questions answered",
  "Score 85%"), the pass mark line and the passed card copy; delete unused strings.
- `topic_screen.dart`: add `onNextTopic` and `onBackToCourse`, navigating the same way as
  `quiz_result_screen.dart` (same `go`/`push` choice and title `extra`).

Rules: tokens only (`AppSpace`, `AppRadius`, `context.appColors`), `AppIcons`, no new package, hues never
show status. The implementer reads DESIGN.md and impeccable's `craft-floor.md` first.

Widget tests:
- every row of the spec's States table, with at most one primary button in each
- done rows open and close by tap and by keyboard; locked rows do not respond
- next topic and back to course navigate
- no overflow at 360px with 2x text

## Task 4: Visual check

- Extend `test/goldens/features/topic_golden_test.dart`: midway, video first, quiz ready, cooldown,
  review needed, passed with and without a next topic, staff preview, and a done step opened. All at 360
  and 1280 in light; midway and passed also in dark; midway at 360 with 2x text.
- I inspect every PNG, and `impeccable-finish-reviewer` reviews them against the spec. One round of
  fixes, then one confirmation.
- `impeccable-documenter` records the step path pattern in DESIGN.md from the finished code.

## Verification

1. Server, with Docker running: `scripts/db-reset.ps1`, then `scripts/db-test.ps1`.
2. Client, from `apps/client`: format the changed files only, `flutter analyze --fatal-infos`, the topic,
   home and course map tests, then the full suite with `-j 2 --exclude-tags golden`, then the goldens.
   Run these one at a time: free memory was under 1 GB and the test compiler crashed once.
3. Run the app locally as a seeded student: video → practice → homework → quiz → passed → next topic, at
   360 and 1280. Also fail a quiz and confirm the review message.
   **If the machine cannot run Docker and Flutter:** CI's `db` job runs the pgTAP tests, and this student
   run moves to staging after the merge. I will say which checks moved.
4. `/flutter-code-quality:review-gate`, `/flutter-code-review`, then the `code-reviewer` agent.
5. Push, update the title and description of #168, and wait for CI. **You merge.** After the staging
   deploy I check the page from your screenshot again.
