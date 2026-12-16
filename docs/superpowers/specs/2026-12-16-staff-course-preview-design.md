# Staff course preview (lane C, part 2)

Roadmap (`2026-11-12-pre-beta-roadmap-design.md`, lane C, router's call): "teachers and admins open any
course read-only without an enrolment and without recording progress."

## Decisions

1. **Who:** the `teacher` role (the admin). Assistants work in Sales only and get no preview.
2. **Entry:** "Preview as a student" on the Course builder opens `/courses?course=<slug>`, the student
   course map. A banner says it is a staff preview and links back to the teacher area. Web only, like the
   whole teacher area.
3. **What is open:** every topic of the course, published or not. Draft topics carry a "Draft" chip.
   No topic is current, no scores. Videos and notes open as for a student; ready assets only.
4. **What stays student-only:** practice, homework, the quiz and the mock. Their start RPCs check the
   enrolment and write attempts and question exposure. In preview the topic page replaces those steps
   with one line pointing to the Question bank, where the teacher already reviews every question.
5. **Nothing recorded:** `save_video_progress` and `mark_notes_opened` return without writing for a
   teacher, so the app needs no preview branch in the player or the notes viewer. Teachers are not
   tracked by the NFR-18 events either.
6. **Server shape:** the existing RPCs get a teacher branch at the top (`get_course_map` with a slug,
   `get_topic`, `video_playback_grant`), so the student screens are reused unchanged. Without a slug a
   teacher still gets `not_enrolled` on the Courses tab.

## Server

Migration `20261218110000_crs_staff_preview.sql`: `private.staff_topic_order`, `private.staff_course_map`,
`private.staff_topic`, and the five RPCs copied from their latest migrations with the teacher branch.

## Client

- `CourseAccess.staff`, `MapTopic.isDraft`, `TopicDetail.staffPreview` (parsed from `preview`).
- Course map: staff banner, Draft chip; no current-step read for a non-full map.
- Topic page: practice, homework and quiz rows replaced by one line in preview.
- Course builder: "Preview as a student" button.

## Tests

pgTAP `76_staff_course_preview` (teacher sees drafts open, nothing recorded; student and assistant
unchanged). Client: model, overview, course map view, topic content and course builder tests.
