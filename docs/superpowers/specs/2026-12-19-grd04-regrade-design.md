# Regrade after a key fix (GRD-04)

Status: design answers from the owner 2026-12-19. Lane B. Ships before the first real student.

## Problem

When a teacher corrects an answer key, new answers are graded with the new key but submitted quizzes,
homework and mocks keep the old marks. A student can stay failed, and locked out of the next topic,
because of our mistake.

## Decisions

Owner:

1. **The teacher confirms.** Saving a question never regrades by itself. The editor shows how many
   students would gain marks, and the teacher presses Regrade. Answers are stored by choice letter, so an
   automatic regrade after reordering choices or rewriting the question would give wrong marks.
2. **In the student's favour only** (2026-11-12). An answer can go from wrong to right, never back. A pass,
   an unlocked topic or a best score is never taken away.
3. **The attempt report says so:** one line with the old and the new score. No email.
4. **A mock keeps the route the student sat.** Only the counts and the estimated range change.

Router:

5. **Practice and review answers are not regraded.** They carry no score, and the practice count counts
   answers, not correct ones.
6. **Skills:** the correct count goes up, so accuracy is right. The mastery level is not replayed: a replay
   would use today's skills, difficulty and settings and could lower a student. It recovers with new answers.
7. **In-progress attempts are left alone.** They are graded with the current key when submitted. Module 1 of
   a running mock is already submitted, so its count is corrected; its route is not.
8. The pass mark is the one stored in that attempt's report, not today's setting.

## Server

One migration, no new table. Teacher only (not the assistant role).

- `private.regrade_candidates(p_question_id)`: submitted quiz, homework and mock-module answers to the
  question that are marked wrong, are not blank, and are right under the current key.
- `teacher_regrade_preview(p_question_id)` returns `{version, students, attempts, new_passes}`. Counts only.
- `teacher_regrade_question(p_question_id, p_expected_version)` returns `{students, attempts, new_passes}`.
  It raises `version_conflict` if the question changed after the preview. One transaction; it locks the
  question, then the attempts in id order. A second call finds no candidates and changes nothing.

For each affected attempt:

| Kind | Updated |
|---|---|
| All | `is_correct`, `score_raw`, `score_pct`, `meta.regrade` (first `from_raw` / `from_pct`, last `at`), skill `correct` counts |
| Quiz | stored report; `quiz_best_score` (greatest). On a new pass: `quiz_passed_at` if empty, report `passed`, `next_topic`, no `retake_at`; `quiz_last_failed_at` moves to the latest attempt still failed, or null |
| Homework | stored report; `homework_score` when it is the topic's attempt |
| Mock, finished | `mock_results` raw counts, domain breakdown, range on the stored route (never lower) |

The audit log gets one `question.regrade` row with the counts, no answers.
`get_attempt_review` adds `summary.regraded` (`{from_raw, from_pct}` or null). Nothing else from `meta`
is returned for a mock. The next topic opens by itself, because `topic_states` reads `quiz_passed_at`.

## Client

- **Question editor:** after loading or saving an existing question, it reads the preview. With candidates,
  a banner says "3 students would gain marks with this key. 1 would pass the quiz." and has a Regrade button
  and a confirm dialog that warns about reordered choices. Unsaved edits hide the banner. A failed preview
  does not block editing and offers a retry.
- **Attempt report:** "Your score went up from 60% to 70% after a question was corrected."

## Tests

- pgTAP: each row of the table; never lowers; blank answers; practice untouched; second call is a no-op;
  version conflict; MCQ changed to SPR; new pass opens the next topic; two failed attempts with one now
  passed; running mock; student, assistant and anon refused; students cannot see the counts.
- Cubit: preview after load and save, regrade success, conflict and failure, stale responses dropped.
- Widget: banner states, confirm and cancel, report line present and absent, 360 and 1280.

## Out of scope

Undoing a regrade, regrading many questions at once, replaying mastery, notifying by email, changing a route.
