# Topic page redesign (S-15)

Status: approved 2026-12-19. Requirements: LRN-02, LRN-04, PRC-02, PRC-03. Builds on #168, which keeps
its step logic (`topicStepsOf`) and tests; the layout below replaces its next-step card and open rows.

## Problem

The page gives every step the same weight, so a student cannot see what to do next. Finished steps stay
fully open and push the current one down, a passed topic is a dead end, and some lines contradict
themselves ("11 of 10 practice questions done", a 0% video inside a finished step).

## Decisions

1. **One path.** Header (title, "Topic 1.1 · 2 of 5 steps done"), then the steps on a single rail.
   There is no separate next-step card.
2. **The current step is the only open card.** It holds the page's single primary button and says what
   finishes the step.
3. **Done steps are one line** with a summary and the word "Done". Pressing one opens it for review;
   its actions are secondary buttons.
   A step that is open but not next looks the same,
   without the word "Done".
4. **Locked steps are one line** that names what unlocks them. They do not open and show no button.
5. **After the quiz is passed** no step is current. A "Topic passed" card sits above the path with the
   best score and "Go to next topic". With no next topic, or one that needs access, the button is
   "Back to course".
6. **Videos show words, not a bare percentage:** "Not watched yet", "66% watched" or "Watched". The step
   can be Done with unwatched videos, because the server exempts students who finished practice or passed
   the quiz. The summary then says "1 of 3 watched".
7. **Submitted homework stays visible after the quiz is passed**, with its score and "View report".
   Homework that was never submitted stays hidden after a pass, as today.
8. **A failed quiz leads to the review set.** This ships in a second PR (see Delivery).

## States

| Situation | Current card | Action |
|---|---|---|
| Video not done | Video, with its list | Watch video / Resume video |
| Notes not opened | Notes, with the list | Open notes |
| Practice below the minimum | "Answer 6 more questions", progress 4 of 10 | Start / Continue practice |
| Homework available or in progress | Homework, answered count when started | Start / Continue homework |
| Quiz available or in progress | Quiz, pass mark, best score if any | Start / Resume quiz |
| Quiz in cooldown | Quiz, local time it reopens | None |
| Review needed | Quiz, pass mark, why a review is needed | PR 1: none. PR 2: Start / Continue review |
| Passed | "Topic passed" card, no current step | Go to next topic / Back to course |
| Passed, retake in progress | "Topic passed" card | As above; "Resume quiz" is secondary in the Quiz step |
| Staff preview | Video and notes only, not gated | One line says the rest is for students |

A topic without videos, notes or homework leaves that step out, and the step count follows.
Loading keeps the skeleton and errors keep the retry view.

"Resume video" opens the first video that is not done, so one watched to 92% is not offered before an
unwatched one. Home's Continue button shares this rule (`currentStepOf`) and changes with it.

## Layout and accessibility

- One 680px column at every width, no side panel. Check 360 and 1280, light and dark.
- Sentence case everywhere: no uppercase labels (DESIGN.md).
- Every status is an icon and a word. Step hues identify the step and never show status.
- Opening and closing a step is the only motion. It goes through `AppMotion.resolve`.
- A done step's line is a button of at least 48px with its expanded state exposed to screen readers,
  and it works from the keyboard.

## Server

One migration, starting from the latest definitions of each function:

- `get_topic` adds:
  - `next_topic`: `{id, title, sort_label}` for the next topic when it is open or completed,
    otherwise null. A student revisiting an old topic still gets the link.
  - `pass_mark`: from `settings.pass_mark`.
  - `videos[].done`: `pct >= settings.video_done_pct`, so the client holds no threshold.
- `private.staff_topic` returns the same keys (`next_topic` null, `done` false).
- `private.homework_state` returns `submitted` for a passed student whose
  `topic_progress.homework_submitted_at` is set. `private.quiz_state` reads this function as a gate only
  when `homework_submitted_at` is null, so a retake stays open. A test must prove it.
- The client accepts payloads without the new keys, so it can deploy before or after the migration.

`docs/07` (`get_topic`) changes in the same PR as the migration.

## Delivery

1. **PR 1 (#168):** the migration, the new layout and states, goldens for the states above.
2. **PR 2:** the review set (LRN-04). `start_review` exists on the server but the client never calls it,
   so a student who fails a quiz has no way to finish the review that a retake requires. PR 2 adds the
   review route on the shared `QuestionView` and the action in the Quiz card.

## Tests

- pgTAP: each new key; next topic open, locked, needing access and absent; homework after a pass,
  submitted and not; a quiz retake after a pass is not blocked by homework.
- Unit: parsing with and without the new keys; step states, including a passed topic.
- Widget: each row of the States table, one primary button at most, done steps open and close by tap
  and keyboard, large text at 360.

## Out of scope

The video player, the notes viewer, the practice and quiz screens, and the course map.
