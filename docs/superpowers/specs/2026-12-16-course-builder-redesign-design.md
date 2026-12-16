# Course builder redesign: tree + detail panel + content readiness (T-02, CRS-02/03/06)

Date: 2026-12-16 · Status: design approved (grill answers below), plan next.

## Problem

The teacher's Course builder (`features/teacher/course_builder`) is a flat table. Units, topics and
subtopics share one visual weight, every row carries both a drag handle and up/down arrows, the
`Free preview` / `Status` columns are empty on two of three row kinds, `Published` is styled louder
than `Draft`, and "+ Add subtopic" repeats under every topic. Most importantly, the teacher cannot
see whether a topic is *ready*: the locked path (Video → Notes → Practice → Homework → Quiz) means a
published topic with no quiz pool stops every student at that step, and nothing on this screen says so.

## Decisions (grill, 2026-12-16)

| Question | Decision |
|---|---|
| Layout at 1280 px | **Tree + detail panel.** Calm tree on the left; selecting a topic opens a right panel. At < 840 px the panel is its own `go_router` route. |
| Scope | **UI + content readiness.** Readiness counts come from the server; no bulk edit in this story. |
| Publishing an incomplete topic | **Warn, allow.** A dialog lists what's missing; the teacher can publish anyway. Client-side only (never blocks; no rule-2 concern because nothing is graded). |
| Reorder | **Drag + menu.** Drag handle shows on hover/focus on web; "Move up / Move down" live in the ⋮ menu (mobile + keyboard). Row arrows are removed. |

## Readiness definition (must mirror the student RPCs exactly)

Per topic, computed server-side, counts only (no keys, no question content):

| Step | Ready when | Source of truth |
|---|---|---|
| Video | ≥ 1 `topic_assets` row, `kind='video'`, `ready` | `get_topic` (`20261218110000_crs_staff_preview.sql`) |
| Notes | ≥ 1 `topic_assets` row, `kind='notes'`, `ready` | same |
| Practice | published `practice`-pool questions ≥ `settings.practice_min` | `get_practice_questions` |
| Homework | published `practice`-pool questions ≥ `settings.homework_size` (homework draws from the practice pool) | `20261102100000_p1_homework.sql` |
| Quiz | published `quiz`-pool questions ≥ `settings.quiz_size` | `20261017200100_prc03_quiz.sql` |

Thresholds are read from `settings` (rule 5) and returned with the counts so the client shows
`4 / 10` without hard-coding. A topic is **complete** when all five are ready.

**Three levels per step (added after the design review, 2026-12-16):** the student RPCs draw *up to*
the target, so a short pool does not stop a student. It gives them a shorter set (`start_quiz`
only raises `pool_exhausted` when it draws 0 rows). The UI therefore shows three levels:

- **Ready**: at or above the target.
- **Below target** (amber outline): 1 or more but under the target. The student gets a shorter set.
- **Blocks students** (solid amber): 0 published, so that RPC raises `pool_exhausted`.

Video/notes have no "below target": the topic either has a ready asset or it doesn't. Open question
for the plan: if practice has fewer than `practice_min` questions, does the quiz gate
(`practice_count >= practice_min`) still block? Read `get_topic` / `start_quiz` and, if so, count
that case as **Blocks students** too.

**Final direction (canvas "Final"):** tree + detail panel (A), with C's step columns on every topic
row, an attention banner only for *published* topics that are short or blocked, filters
All / Needs content / Drafts, a ⋮ menu with Rename / Move up / Move down / Delete, and per-step
actions that name the gap ("Add 6 more"). No KPI cards.

### API

Extend `teacher_get_course_tree` (already `jsonb`, additive, no second round-trip): each topic gains

```json
"readiness": {
  "videos": 1, "notes": 1,
  "practice": 4, "quiz": 0,
  "practice_min": 10, "homework_size": 20, "quiz_size": 12
}
```

New migration redefines the function from `supabase/templates/`, keeps `is_teacher()` check,
`revoke ... from public, anon` + `grant execute ... to authenticated`, pgTAP test in
`supabase/tests/` for counts (draft/approved/wrong-pool/not-ready rows excluded) and for
non-teacher → `forbidden`. `docs/07` row for `teacher_get_course_tree` updated.

## UI

Operate mode inside the existing DESIGN.md (no new visual world). Tokens only.

**Header:** page title, course selector, "Preview as a student", then a **summary strip**:
`40 topics · 32 published · 8 drafts · 3 incomplete` (counts are tappable filters).

**Filter chips:** All · Drafts · Incomplete.

**Tree (left, ~420 px at 1280):**
- Unit rows: section-weight title, collapse/expand chevron, topic count; "Collapse all" in the header.
- Topic rows: code + title, a 5-dot readiness meter (filled = ready, with a text label for
  semantics: "3 of 5 steps ready"; never colour alone), a quiet status: `Draft` is the loud chip,
  `Published` is plain secondary text. Free preview shows as a small "Free" tag only when on.
- Subtopic rows: indented, lighter text, no columns.
- "Add topic" / "Add subtopic" appear once at the end of each group (ghost row), not under every item.
- Selected topic is highlighted; `inUse` rows show "Students are on this topic" in the delete/rename confirm.

**Detail panel (right):** title (inline rename), the five steps as a checklist with counts and a link
to the existing videos / notes / question routes (`onVideos`, `onNotes`), Free preview switch with
its label, Publish / Unpublish button. Publishing with incomplete steps opens the warning dialog.
Empty state when nothing is selected: "Pick a topic to see what it still needs."

**Undo:** delete and reorder show a snackbar with Undo (re-applies the previous order / no delete
until the snackbar closes, whichever the cubit can do without a new RPC; delete-undo may be deferred
if it needs server support — decide in the plan).

**Copy fixes:** `1 subtopic` / `n subtopics` plural; English only, LTR.

## Out of scope

Bulk publish, duplicate topic, per-student progress in the builder, any change to grading or
unlocking.

## Testing

- pgTAP: readiness counts + filters + forbidden.
- Data: model parses `readiness` (and tolerates its absence for safety).
- Domain: `TopicReadiness.isComplete`, `stepsReady`.
- Cubit: select topic, filter, collapse, publish-with-warning path, reorder via menu.
- Widget: panel at 1280, route at 360, readiness semantics label, existing rename/delete keys kept.
- Update `course_builder_screen_test.dart` for removed arrows (menu-based move instead).

## Stories

1. **(a) Readiness in `teacher_get_course_tree`** — migration, pgTAP, docs/07, data model + entity.
2. **(b) Builder UI** — tree, panel, summary, filters, collapse, menu reorder, publish warning.
