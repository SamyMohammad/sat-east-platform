# شاشة المراجعة بعد السقوط في الـ quiz (LRN-04)

## Context

الطالب اللي يسقط في الـ `quiz` السيرفر بيطلب منه يخلّص أسئلة مراجعة قبل الإعادة، بس التطبيق مفيهوش شاشة ليها. النتيجة إنه بيشوف `Review needed` من غير زرار ويقف. دي الجزء التاني المعتمد من الـ `spec` بتاعة صفحة الـ `topic` (2026-12-19).

**اللي الطالب هيشوفه:**

1. كارت الـ `quiz` فيه زرار `Start review`، أو `Continue review` مع عدد الأسئلة اللي خلصت.
2. الأسئلة بنفس شاشة التدريب: محاولتين، تلميح، ثم الحل. لو خرج ورجع، يكمّل من أول سؤال ناقص.
3. في الآخر شاشة `Review complete` وزرار واحد يرجّعه للـ `topic`، وهناك يلاقي زرار الإعادة أو ميعاد فتحها.

**مشكلة لقيتها في السيرفر وهتتصلح معاها:** لو المدرس سحب سؤال (`retired`) والطالب في نص المراجعة، السيرفر بيرفض إجابة السؤال ده ويرجّع نفس المجموعة كل مرة، فالطالب يقف للأبد. الحل `migration` صغيرة: المجموعة دي تتقفل ويتسحب له مجموعة جديدة. عيبها إنه يعيد الأسئلة اللي حلّها، وده نادر.

**برّه الشغل ده:** شاشة نتيجة الـ `quiz` هتفضل زي ما هي. بتقول ميعاد الإعادة من غير ما تذكر المراجعة، وزرارها بيودّي للـ `topic` اللي فيه زرار المراجعة.

---

# Implementation detail (for the implementer)

New worktree from `origin/main` (`2d6f960` or later), branch `feat/LRN-04-review-set`. One PR. Tests first; the implementer does not commit.

## Task 1: server

New migration `supabase/migrations/20261222100000_lrn04_review_stale_questions.sql`, from the **latest** definition of `public.start_review` (`20261018200000_lrn04_review_set.sql`; confirm nothing later redefines it).

- After the in-progress review attempt is found and locked: if any non-final question in it is no longer answerable (same test as `check_practice_answer`: `pool = 'practice'`, `status = 'published'`, same `topic_id`), set that attempt to `abandoned` and fall through to the existing draw.
- Everything else stays identical, including the revoke/grant.
- pgTAP in `supabase/tests/21_review_set.test.sql`: retiring an unanswered question gives a new attempt without it; retiring an already final question keeps the attempt; finishing the new set clears `review_needed`; still no grading content in the payload.
- `docs/07` `start_review` row: one sentence on this.

## Task 2: practice feature, data and cubit

In `apps/client/lib/features/practice/`:

- `PracticeSet` gets `answered` (`Set<String>`, default empty). `practiceSetFromJson` parses optional `answered`; a non-string item throws `FormatException`.
- New `startReview(topicId)` on data source (`start_review`), repository and cubit. Separate from `start`, so existing mocks and behaviour do not change.
- The cubit remembers whether it runs a review:
  - start at the first question not in `answered`; `next()` skips answered ones, also when they are not contiguous; none left goes to the summary.
  - `invalid_input` from `check` during a review reloads with `startReview`. Practice keeps its current banner.
- `RepOutcome` (`lib/shared/widgets/question_view/rep_outcome.dart`) gets `answeredEarlier`. Outcomes stay positional: earlier answers fill their slot with it. `_Segments` in `question_header.dart` paints it `scheme.primary`; the semantics label mentions it when present.

## Task 3: review screen and route

- `AppRoutes.review(id)` = `/courses/topics/$id/review`, a sibling of the practice route; title from `extra` when it is a String.
- `ReviewScreen` in the practice feature: calls `startReview`, reuses `PracticeQuestionView` (add an `onBack` parameter; the review goes back to the topic, practice is unchanged) and the shared status layout.
- Every exit and error action goes to the topic. Retry calls `startReview`.
- States: `invalid_input` from start → "Nothing left to review"; `pool_exhausted` → "No review questions yet. Ask your teacher."; locked, expired, not enrolled and network as in practice.
- Summary: "Review complete", "You answered all N questions.", "The topic page shows when you can retake the quiz.", one primary button "Back to topic". No score: after a resume the client does not know earlier results.
- English copy only, in a `ReviewCopy` class.

## Task 4: topic page

- `QuizReviewNeeded` gets `started`, `answered`, `total`, parsed from `quiz.review` (`attempt_id`, `answered`, `total`); a missing object means not started.
- `onReview` through `TopicScreen` → `TopicContent` → `TopicQuizStep`. Button "Start review" / "Continue review", primary only while current; "N of M questions answered" when started. `RouteRefreshListener` already reloads the topic on return.
- Fix the `TopicQuizStep` doc comment. Change on purpose the test "LRN-04 review needed explains and has no button" in `topic_states_test.dart`.
- Add `ErrorCodes.reviewNeeded` (known-codes set too) and its `QuizCopy.errorBody` line, because `start_quiz` raises it.

## Task 5: goldens and docs (mine)

- Goldens: topic `review_needed` (not started, started), review question after a resume, review summary; 360 and 1280, light and dark.
- Docs: `docs/04` S-23, `docs/STATUS.md` (close the LRN-04 gap, record #175, #177, #178).

## Verification

- Named tests: resume mid-set; non-contiguous `answered`; retry calls `startReview`; `invalid_input` on start and on check; summary after a resume; Start vs Continue; back goes to the topic; practice behaviour unchanged; no overflow at 360 with 2x text.
- `dart format` on changed files, `flutter analyze --fatal-infos`, targeted tests at low concurrency (low RAM). Full suite and pgTAP in CI.
- `/flutter-code-quality:review-gate`, `/flutter-code-review`, then `code-reviewer`.
- PR, green CI, ask before merging. After the staging deploy: fail a quiz with a test student, start the review, leave, resume, finish, and check that the topic shows the retake or its time.
