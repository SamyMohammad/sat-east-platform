# 07 — Backend Logic & API Contracts

All RPCs are Postgres functions called with `supabase.rpc(name, params)`; Edge Functions (EF) are
`POST /functions/v1/<name>` with the user's JWT. Errors return `{ "error": { "code", "message" } }`.

## 1. API surface

### 1.1 RPCs (SECURITY DEFINER, validate `auth.uid()` inside)

| Name | Params | Returns | Notes |
|------|--------|---------|-------|
| `get_catalogue` | country? | published courses + topic count, free topic, price in the visitor's currency | S-01; callable by `anon` (PAY-01) |
| `get_course_page` | slug, country? | course + units → published topics (free flag) + `full` price | S-02; callable by `anon`; unknown/unpublished slug → `invalid_input` |
| `get_course_map` | slug? | `access: full / preview` + course + `continue` topic + units → published topics with `status` (`completed`/`open`/`locked`), `sort_label`, `locked_reason`/`after_title`, `best_score_pct` (caller's best quiz score as a rounded int, null when none and always null under preview); authenticated only | S-14, LRN-01/03; slug null → caller's latest enrolment; errors `not_authenticated`, `invalid_input`, `not_enrolled`, `access_expired` (slug supplied + no enrolment in that course returns preview; slugless without enrolment still not_enrolled; expired/inactive enrolment still access_expired); step status added with video/notes steps. **Staff preview:** a teacher with a slug gets `access: staff` for any course (published or not): every topic (drafts too, `is_draft`) `open`, `continue` null, no scores; `get_topic` for a teacher returns `preview: true`, nothing gated, no homework; `video_playback_grant` lets a teacher play any ready video; `save_video_progress` and `mark_notes_opened` record nothing for a teacher (spec 2026-12-16-staff-course-preview-design.md) |
| `save_video_progress` | p_asset_id uuid, p_from_s int, p_to_s int, p_position_s int, p_session_id uuid default null | `{pct,done}` | LRN-02 / SEC-11; ready video in accessible open/completed topic, allowed device; a non-null `p_session_id` must be the caller's current stream for that asset, checked and locked before any progress is written, else raises `playback_superseded` (a null session stays allowed for old builds; teachers are exempt); a current session updates `last_seen_at`; clamps seconds to 0..duration; rejects reversed spans or raw spans above 2 × settings.video_progress_interval_s + 5; merges ranges, floors covered seconds / duration × 100; done at settings.video_done_pct; no client pct |
| `video_playback_grant` | p_asset_id uuid, p_session_id uuid default null | `{ok:true,provider:'r2_hls',asset_id,user_id,session_id,watermark:{name,short_id},key_ttl_s,playlist_ttl_s,resume_s}` or `{ok:false,error:'rate_limited'}` or `{ok:false,error:'playback_superseded'}` | SEC-01 / SEC-11; one video at a time per account ("last device wins"): a null `p_session_id` takes the stream over with a new random session in `private.video_streams` (one row per student, upserted on the primary key), a value renews it and is valid only while it is still the current session for this user and asset (the row is locked; a failed renew changes nothing and returns `playback_superseded`, not raised, like `rate_limited`); the rate limit runs first, so a limited grant never takes or renews the stream; the caller device is the active `public.devices` row named by `x-device-id` (null when absent), and a switch is logged in `private.video_stream_switches` only when both devices are known and different and the old stream was seen within `settings.video_stream_active_s` (45); teachers are exempt: `session_id` null and no row; caller-context auth, ready video + has_access_topic, practice_access (open/completed; published free topic allowed only with no enrolment in that course), device, r2_hls only (YouTube removed, VID-01); unknown/unready/no-access raises forbidden; settings.rate_video_otp_per_min (30) per user, counted without raising; name from profiles.full_name, short_id is first 6 UID hex characters uppercase; EF signs token; no keys returned |
| `teacher_video_quota` | none | `{used_mb,cap_mb}` | C-2; teacher only; all video reservations count, including pending; cap from settings.video_storage_cap_mb (9216) |
| `teacher_video_upload_grant` | p_asset_id uuid | `{r2_prefix,ttl_s}` | C-2 / SEC-01; teacher only; pending kind=video, provider=r2_hls required, otherwise invalid_input; canonical videos/asset_id prefix; TTL from settings.video_upload_url_ttl_s (900); authenticated execute only |
| `service_video_stream_current` | p_user_id uuid, p_asset_id uuid, p_session_id uuid | boolean | SEC-11; service_role execute only; true when that session is the user's current stream for the asset, never null; the api Edge Function calls it on every key and playlist request, and a database error there fails closed |
| `service_video_key` | p_asset_id uuid | `{key_hex,r2_prefix}` or null when no row exists | SEC-01; service_role execute only; anon and authenticated denied; api Edge Function calls after verifying a playback token; security definer reads private.video_keys without granting API roles usage on private |
| `teacher_create_video_asset` | p_topic_id uuid, p_subtopic_id uuid, p_title text, p_duration_s int, p_size_mb int | `{ok:true,asset_id}` or `{ok:false,error:'quota_exceeded',used_mb,cap_mb}` | C-2; teacher only; locks cap setting before summing all videos; exactly at cap allowed; reserves ready=false r2_hls asset; trimmed title 1-120, positive duration, nonnegative size, optional subtopic in topic; audited |
| `teacher_confirm_video_asset` | p_asset_id uuid, p_key_hex text | `{ok:true}` | C-2 / SEC-01; teacher only; 32 hex characters decoded into private.video_keys, r2_prefix videos/asset_id; marks ready; same-key retry is a no-op, changed key rejected; audit contains asset metadata only |
| `teacher_update_video` | p_asset_id uuid, p_title text, p_subtopic_id uuid | `{ok:true}` | C-2; teacher only; rename and set/clear subtopic in same topic; audited |
| `teacher_reorder_videos` | p_topic_id uuid, p_ids uuid[] | `{ok:true}` | C-2; teacher only; all video IDs including pending, exactly once; atomic sort 1..n; audited |
| `teacher_list_videos` | p_topic_id uuid | `[{asset_id,title,subtopic_id,subtopic_title,duration_s,size_mb,provider,ready,sort}]` | C-2; teacher only; includes pending, sort/id order; no keys |
| `teacher_video_prefix` | p_asset_id uuid | `{provider,r2_prefix}` | C-2; teacher only; canonical videos/asset_id for r2_hls; works for pending reservations |
| `teacher_delete_video` | p_asset_id uuid | `{ok:true}` | C-2; teacher only; deletes progress, chapters, private key and asset; audited; EF removes R2 objects first |
| `get_practice_questions` | topic_id | `attempt_id`, `rep_target`, questions (`id`, `type`, `difficulty`, `stem_md`, `choices[label, body_md]`; no keys, explanations, hints or misconceptions) | PRC-01; creates a `practice` attempt; draws `settings.practice_min` published practice-pool questions, never-seen first then random (fewer if the pool is smaller); errors `not_authenticated`, `invalid_input`, `not_enrolled`, `access_expired`, `topic_locked`, `pool_exhausted`; subtopic/difficulty filters later; per-user quota `settings.rate_start_per_min` per minute; quota exceeded returns `rate_limited`; video_needed checked before notes_needed; both gates exempt finished students (practice_count >= settings.practice_min or quiz_passed_at set) |
| `start_review` | p_topic_id uuid | `attempt_id`, `rep_target`, `questions` (same safe shape as get_practice_questions), `answered` (final question ids) | LRN-04 (L-7); resumes the current review or draws settings.review_per_skill (default 2) published practice questions per missed skill, capped at settings.review_max (default 10), unseen first; fills shortages from the topic practice pool; untagged misses get one review_per_skill batch; a resumed review with an unanswered question that is no longer a published practice question of the topic is abandoned and a new set is drawn; errors `not_authenticated`, `invalid_input` (review not required), `not_enrolled`, `access_expired`, `topic_locked`, `pool_exhausted`, `rate_limited`; per-user quota `settings.rate_start_per_min` per minute |
| `check_practice_answer` | attempt_id, question_id, answer, time_ms | `is_correct`, `try`; correct or wrong try 2: `key` (`{choice}` / `{text}` = first accepted form) + `explanation_md`; wrong try 1: `hint_md`, `misconception_md` for the chosen MCQ choice (always null for SPR) | PRC-01/04, LRN-02/04; accepts own in-progress practice or review attempts; submitted reviews allow saved-answer replay only; review answers never increase practice_count; the last final answer (correct or try 2) submits a review; server decides reveal (no `reveal` param); tries stored in `attempt_answers.answer.tries`; an answer equal to the last try is replayed (nothing logged); a third try → `invalid_input`; `practice_count` +1 on try 1 of a question never answered in practice before; spec `2026-10-17-p1-practice-design.md` §1.4; question must belong to the attempt's topic; per-user quota `settings.rate_answer_per_min` per minute; quota exceeded returns `rate_limited`; video_needed checked before notes_needed; both gates exempt finished students (practice_count >= settings.practice_min or quiz_passed_at set) |
| `get_topic` | topic_id | `id`, `title`, `slug`, `sort_label`, `status` (`open`/`completed`), `notes: [{asset_id,title,subtopic_title,page_count}]`, `notes_done`, `videos: [{asset_id,title,subtopic_title,duration_s,provider,pct,last_position_s,done}]`, `video_done`, `next_topic: {id,title,sort_label}|null`, `pass_mark`, `practice: {count,min}`, `homework: {state,attempt_id?,score_pct?,total?,answered?}`, `quiz: {state,practice_count,practice_min,best_score_pct,passed,attempt_id?,available_at?,review:{required,attempt_id,answered,total}}` | PRC-03; quiz state priority: in_progress, practice_needed, homework_needed, review_needed, cooldown, available; homework states: locked_by_practice, available, in_progress, submitted, skipped (no published practice pool, or a quiz pass with no submitted homework; a passed student who did submit homework still gets `submitted` with `attempt_id`/`score_pct`, and the quiz gate is unchanged because `quiz_state` only reads this state while `homework_submitted_at` is null); `videos[].done` is `pct >= settings.video_done_pct` (always false in staff preview); `pass_mark` is `settings.pass_mark`; `next_topic` is the next topic in course order when its status is `open` or `completed` (so a revisited old topic keeps the link), null when it is locked, needs access, or this is the last topic, with `sort_label` numbered like the topic's own (LRN-02, spec 2026-12-19-topic-page-redesign-design.md); the staff preview payload carries the same keys (`next_topic` null, `done` false); review_needed includes available_at while cooldown runs; lazy expiry before active-access/lock check; ready notes only, ordered by sort/id; notes_done is true after any first open, when no ready notes exist, or for finished students; videos includes ready assets in sort/id order; video_done requires every ready video at settings.video_done_pct, no ready videos, or finished practice/quiz exemption |
| `start_homework` | p_topic_id uuid | `{attempt_id,title,questions:[{id,type,difficulty,stem_md,choices:[{label,body_md}]}],answers:[{question_id,answer,marked}],client_seq}` | PRC-02/05; one untimed attempt per student/topic, concurrent starts serialized; resumes saved answers and marks; practice_access (including published free preview with no course enrolment) and video/notes gates, then settings.practice_min; published practice pool, not answered in practice first, then oldest exposure, random ties; capped at settings.homework_size; no grading content; errors not_authenticated, invalid_input, not_enrolled, access_expired, topic_locked, video_needed, notes_needed, practice_needed, attempt_closed (already submitted), pool_exhausted (zero draw) |
| `start_quiz` | topic_id | `attempt_id`, `title`, `time_limit_s`, `deadline`, `server_now`, `warn_s`, `questions[{id,type,difficulty,stem_md,choices[{label,body_md}]}]`, `answers[{question_id,answer,marked}]`, `client_seq` | PRC-03; quiz entry point (generic start_attempt is deferred); resumes the same in-progress attempt; draws settings.quiz_size published quiz-pool questions, unseen first; practice_needed/homework_needed/review_needed/cooldown_active gates; review is required after a fail until completed, unless the topic quiz was passed; teacher unlock does not bypass review; no grading content; per-user quota `settings.rate_start_per_min` per minute; quota exceeded returns `rate_limited` |
| `save_answer` | attempt_id uuid, question_id uuid, answer text, time_ms int, marked boolean, eliminated text[], client_seq int | `{ok:true}` or `{ok:true,stale:true}` | PRC-03/04; own in-progress quiz or homework; homework has no deadline; null clears answer; >32 characters invalid; total time clamped to 0..3600000; sequence less than or equal to stored ignored; quiz-only lazy expiry before active-access check; quiz after deadline + settings.save_grace_s returns deadline_passed; no grading until submit; per-user quota `settings.rate_save_per_min` per minute; quota exceeded returns `rate_limited` |
| `submit_attempt` | attempt_id uuid | `{score_raw,score_total,score_pct,pass_mark,passed,skills:[{code,name,correct,total}],next_topic:{id,title} \| null,next_needs_access?:boolean,retake_at}` | PRC-02/03, LRN-03; accepts quiz and homework; homework returns `{attempt_id,kind:'homework',score_raw,score_total,score_pct}`, persists homework progress and meta.report, single submission with idempotent replay, no pass/fail, cooldown, unlock or practice_count change; quiz grades saved MCQ/SPR, unanswered wrong; quiz report includes per-skill counts (ANL-02) and next_needs_access when the next published topic is locked for missing course enrolment (omitted when false, preserving enrolled report payloads); stores report for idempotent replay; updates best/pass/failure timestamps; topic_states implicitly unlocks next topic; lazy expiry before active-access check; no keys or answer review; mastery later; per-user quota `settings.rate_submit_per_min` per minute; quota exceeded returns `rate_limited` |
| `get_my_skills` | p_course_id uuid | `{summary:{solved,total,graded_answers,trend_min_answers,recent_answers,recent_correct,recent_window_days,pass_mark,strong_at}, skills:[{code,name,domain,mastery,attempts,band,correct,accuracy,avg_time_ms,history:[{week_start,mastery}]}], domains:[{domain,mean,band,practised,total}], weak:[{code,name,mastery,topic_id,topic_title}], trend:[{week_start,mastery}], topics:[{topic_id,title,unit_title,solved,total,level}]}` | ANL-01 / S-24, charts fields ANL-01b (`strong_at` = pass_mark; `accuracy` 0–100 or null; `history` = weekly means, empty under 2 weeks; `domains` band via the same rule as `level`); aggregates only — no question ids, content, answers or keys; `recent_*` = graded answers in the last `recent_window_days` days (setting, default 7; a mock module counts only once its group has a `mock_results` row, so module 1 never shows during the gap or module 2), `pass_mark` = the setting; bands per §5; weak = up to 3 lowest `weak` skills, each with the course topic holding most of its practice questions; `summary.total`, `summary.solved`, `topics[].total` and `topics[].solved` exclude the `mock_reserve` pool (a topic holding only mock questions is not listed); `graded_answers`, `recent_*`, `skills`, `domains`, `weak`, `trend` and topic `level` still include mock answers (mastery); errors `not_authenticated`, `not_enrolled`, `access_expired`; executable by `authenticated`, not `anon` |
| `get_attempt_review` | p_attempt_id uuid | `{summary:{score_raw,score_total,score_pct,pass_mark,passed,keys_visible,skills:[{code,name,correct,total}],regraded:{from_raw,from_pct}|null}, questions:[{id,type,stem_md,choices:[{label,body_md}],my_answer,is_correct,time_ms,skills:[{code,name}],key?,explanation_md?}]}` | PRC-02/03; GRD-04: `summary.regraded` holds the marks before a key fix (`meta.regrade`, the first `from_raw`/`from_pct`) or null, nothing else of `meta`; own submitted quiz or homework, or (MCK-04) one module of an own finished mock: allowed only once the group has a `mock_results` row, `summary` takes `score_raw/total/pct` from the attempt, `pass_mark`/`passed` are null, `keys_visible` is true, `meta` (blueprint, route, gap_until) is never returned; an unfinished mock module answers `invalid_input` exactly like an unknown id; check order `not_authenticated` → `invalid_input` (null, unknown, unsupported kind) → `forbidden` → `invalid_input` (unfinished mock) → `attempt_not_submitted`; homework keys_visible is true after submission, pass_mark/passed are null; questions ordered by frozen position; summary uses the stored report plus live per-skill counts from attempt questions and answers (ANL-02); key (`{choice}` / `{text}` = first accepted SPR form) and explanation_md are absent unless it is submitted homework or the owner has passed this topic's quiz, including on earlier failed quiz attempts; teacher unlock is not a pass; errors `not_authenticated`, `invalid_input` (null/unknown/unsupported kind), `forbidden` (another owner's attempt), `attempt_not_submitted`; executable by `authenticated`, not `anon` |
| `log_capture_event` | p_kind text (`screenshot`/`recording`/`printscreen`), p_platform text (`android`/`ios`/`web`), p_route text (≤ 200 chars, nullable) | `{ok:true,logged:true}`; `{ok:true,logged:false}` for a teacher (no-op) | SEC-06; students only, inserts into `capture_events` (no client insert/select grant); errors `not_authenticated`, `invalid_input`, `rate_limited`; per-user quota `settings.capture_event_rate_limit` per `settings.capture_event_rate_window_s` seconds; no penalty, log only |
| `service_register_device` | p_user_id uuid, p_fingerprint text, p_platform text?, p_label text? | `ok` + device_id, or `limit_reached` + devices + changes_left | AUTH-04; `service_role` only, called by the `register-device` EF (§8) with the user id from the verified JWT; `p_platform` is `web`, `android`, `ios` or `windows` (SEC-13; `windows` since `20261226100000`, the Windows app counts towards the same device limit); errors `not_authenticated` (null or unknown user), `invalid_input` (malformed fingerprint, a label over 80 characters or any other platform). `log_capture_event` keeps `web`/`android`/`ios`: the Windows app reports no capture attempts, so it never sends `windows` there. Replaced the user-callable `register_device` (dropped in `20261219110000`) so the EF and App Check cannot be skipped |
| `remove_device` | device_id | changes_left | `device_limit` when the 30-day allowance is used (§8) |
| `list_my_devices` | p_fingerprint text | `{devices: [{id, label, platform, last_seen_at, created_at, is_current}], changes_left}` | AUTH-04; authenticated only; caller's non-revoked devices ordered by `last_seen_at desc nulls last`, then `created_at desc`; `is_current` matches the supplied fingerprint, which is never returned; allowance uses `device_changes_30d` minus the caller's changes strictly within the last 30 days, clamped to zero (same allowance as `remove_device`); errors `not_authenticated`, `invalid_input` (null/blank fingerprint) |
| `device_status` | fingerprint | `active` / `revoked` / `unknown` | polled every minute (§8) |
| `redeem_activation_code` | p_code text, p_target_test_date date | `{ok:true, course_id, course_slug, course_title, target_test_date, expires_at}` or `{ok:false, error}` | PAY-06/07; authenticated only; trims, uppercases and removes dashes/spaces; published courses only; locks the code and creates one active enrollment atomically; any existing enrollment status blocks reuse of the course; returned errors `code_invalid`, `code_used`, `already_enrolled` retain the quota increment; raised errors `not_authenticated`, `invalid_input`, `rate_limited`; per-user `settings.rate_redeem_per_min` (5) per minute; test date from yesterday through today + `settings.test_date_max_days` (548), inclusive; access window in §7 |
| `teacher_list_devices` / `teacher_revoke_device` / `teacher_reset_devices` | user_id / device_id / user_id | devices / ok / ok | teacher only, audited (AUTH-05) |
| `tag_error_type` | attempt_id, question_id, error_type | ok | |
| `teacher_unlock_topic` | p_student_id uuid, p_topic_id uuid | `{topic_id, unlocked_at, unlocked_by}` | LRN-05 (L-9); teacher only; target must be a student and topic must be published; preserves existing progress and the first unlock timestamp/teacher; audits `topic.unlock` only on the first unlock; errors `not_authenticated`, `forbidden`, `invalid_input`; executable by `authenticated`, not `anon` |
| `mark_notes_opened` | p_asset_id uuid | `{notes_opened_at}` | L-3; ready notes in an accessible open/completed topic only; idempotently preserves the first timestamp and other progress; errors invalid_input, not_enrolled, access_expired, topic_locked |
| `teacher_create_notes_asset` | p_topic_id uuid, p_subtopic_id uuid, p_title text, p_page_count int | `{asset_id,path}` | C-3; teacher only; pending notes asset appended to topic; optional subtopic must belong to topic; trimmed title 1-120 chars, positive page count; canonical path topic_id/asset_id.pdf |
| `notes_file_grant` | p_asset_id uuid | `{ok:true,path,stamp,name,short_id}` or `{ok:false,error:'rate_limited'}` | SEC-12; called by the `notes` Edge Function as the caller. A null, unknown or non-notes asset raises `invalid_input`; then `device_revoked` (`private.device_allowed()`, which needs a registered device, also for free-preview topics), then the per-user limit `settings.rate_notes_file_per_min` (20, counted without raising so a limited call keeps its increment and returns `rate_limited`), then, for a student, `private.notes_object_readable(path)` (ready note in an accessible open/completed topic, enrolled or free preview) else `forbidden`; an unready note is `forbidden` like a locked one. Teachers (staff preview) pass for any notes asset, confirmed or not, and get `stamp:false`; the device and rate checks apply to them too, as in `video_playback_grant`. `stamp` is true for students; `name` is `profiles.full_name`; `short_id` is the first 6 UID hex characters uppercase. Raises `not_authenticated` |
| `notes_access` | p_asset_id uuid | boolean | SEC-12; the same access rules as `notes_file_grant`, no rate limit, no writes. False (never an error) for no sign-in, null, unknown or non-notes asset, an unready note for a student, a locked, expired or other-course note, and a device that is not allowed (checked explicitly, because a free-preview topic skips `has_access`); true for a teacher on any notes asset. The app calls it before opening a cached copy (cache key: asset id); a false answer evicts the copy |
| `teacher_confirm_notes_asset` | p_asset_id uuid | `{ok:true}` | C-3; teacher only; notes object must exist in private notes bucket, else invalid_input; marks ready; repeated confirmation is a no-op |
| `teacher_update_notes_asset` | p_asset_id uuid, p_title text, p_subtopic_id uuid | `{ok:true}` | C-3; teacher only; rename and set/clear subtopic within the same topic |
| `teacher_reorder_notes` | p_topic_id uuid, p_ids uuid[] | `{ok:true}` | C-3; teacher only; IDs must match all notes assets, including pending ones, exactly once; atomic sort 1..n |
| `teacher_delete_notes_asset` | p_asset_id uuid | `{ok:true}` | C-3; teacher only; deletes notes metadata; client removes the Storage object first |
| `teacher_list_courses` | none | `[{id,code,title,slug,is_published}]` ordered by sort | C-1 / ADM-01; teacher only, includes unpublished courses |
| `teacher_get_course_tree` | p_course_id uuid | `{course:{id,title,code},units:[{id,title,sort,in_use,topics:[{id,title,slug,sort,is_published,is_free_preview,subtopic_count,in_use,readiness{videos,notes,practice,quiz,practice_min,homework_size,quiz_size},subtopics:[{id,title,sort,in_use}]}]}]}` | C-1 / ADM-01 / CRS-02; teacher only, includes drafts; `readiness` counts ready video/notes assets and published practice/quiz questions per topic with the same filters as `get_topic`, `get_practice_questions` and `start_quiz`, plus the `settings` thresholds; unknown course: `invalid_input`; each level ordered by sort |
| `teacher_upsert_unit` | p_id uuid, p_course_id uuid, p_title text | `{id}` | C-1 / ADM-01; teacher only; null id appends, otherwise renames within the same parent; trimmed title 1-120 chars |
| `teacher_upsert_topic` | p_id uuid, p_unit_id uuid, p_title text | `{id}` | C-1 / ADM-01; teacher only; null id appends a draft, otherwise renames within the same unit; course derived from unit; trimmed title 1-120 chars; unaccented ASCII slug unique per course with -2/-3 suffixes, unchanged on rename |
| `teacher_upsert_subtopic` | p_id uuid, p_topic_id uuid, p_title text | `{id}` | C-1 / ADM-01; teacher only; null id appends, otherwise renames within the same topic; trimmed title 1-120 chars |
| `teacher_reorder` | p_kind text, p_parent_id uuid, p_ids uuid[] | `{ok:true}` | C-1 / ADM-01; teacher only; kind is unit/topic/subtopic; locks parent; IDs must match all current children exactly (no duplicates or nulls), else `invalid_input`; atomic sort 1..n |
| `teacher_delete_node` | p_kind text, p_id uuid | `{ok:true}` | C-1 / ADM-01; teacher only; `in_use` for any child or FK reference, `invalid_input` for unknown kind/id |
| `teacher_set_topic_flags` | p_id uuid, p_is_published boolean, p_is_free_preview boolean | `{is_published,is_free_preview}` | C-1 / ADM-01; teacher only; null flag preserves its value; unknown id: `invalid_input` |
| `teacher_get_settings` | none | `[{key,group,label,unit,min,max,value}]` in server spec order | C-7 / ADM-06; teacher only; exposes only editable keys and server-owned integer bounds |
| `teacher_import_questions` | `p_items jsonb, p_commit boolean` | `{ok, rows, new, updated, errors, truncated}` | Teacher-only dry run or atomic import, keyed by external_ref; row problems returned, invalid commit rejected. |
| `teacher_list_questions` | p_filter jsonb, p_page int | `{total,page,page_size,rows}` | C-5 / QB-06; teacher only; one-based pages; page size from bank_page_size; literal ILIKE search; no answer fields |
| `teacher_get_question` | p_id uuid | Import-shaped row plus `{id,version,updated_at}`, including private key fields | C-5 / QB-06; teacher only; topic course first; unknown id: invalid_input |
| `teacher_save_question` | p_id uuid, p_row jsonb, p_expected_version int | `{id,version}` or `{ok:false,errors}` | C-5 / QB-06; teacher only; shared import validation, lifecycle guard, locked expected-version check; version_conflict on stale update; safe per-question audit |
| `teacher_regrade_preview` | p_question_id uuid | `{version,students,attempts,new_passes}` | GRD-04; teacher only (not assistant); counts only, nothing written; candidates = submitted quiz/homework/mock-module answers marked wrong, not blank, right under the current key; `new_passes` = students who would pass a topic quiz for the first time (one per student); check order `not_authenticated` → `forbidden` → `invalid_input` (null/unknown id) |
| `teacher_regrade_question` | p_question_id uuid, p_expected_version int | `{students,attempts,new_passes}` | GRD-04; teacher only; locks the question then its attempts by id, `version_conflict` on a stale or null version; marks only go up (wrong to right; score, best score, pass, mock range never lowered); quiz report, `quiz_best_score`, new pass sets `quiz_passed_at`, `next_topic`, clears `retake_at`; homework report and `homework_score`; mock module count, and `mock_results` counts/domains/range on the stored route (the route is never recomputed; a running mock gets its count only); skill `correct` +1; `meta.regrade` keeps the first marks; one `question.regrade` audit row with counts; a second call changes nothing |
| `teacher_list_topics_tree` | none | `[{course_code,topics:[{id,slug,title,subtopics}]}]` | C-5 / QB-06; teacher only; includes unpublished nodes; subtopic slug uses slugify(title) |
| `teacher_update_settings` | p_values jsonb | `{ok:true,updated:[keys]}` | C-7 / ADM-06; teacher only; object patch, numeric integers in the private allow-list ranges; warning must be strictly below proposed quiz duration; locks patch keys and the quiz triple before validation; all-or-nothing; per-key `settings.update` audit with before/after and updated_at; empty object is a no-op; errors `not_authenticated`, `forbidden`, `invalid_input`; authenticated execute only |
| `admin_delete_student` | p_email text | `{ok:true,deleted_user_id,counts}` | P3.7 / NFR-12; teacher only; trimmed case-insensitive match on `auth.users.email`; target must be a `student` (never a teacher, parent or the caller); hard delete of `auth.users` cascades to profile and all user data, `activation_codes.redeemed_by` becomes null; a student with orders is deleted too (A5: `private.delete_student_account` anonymises the orders; refuses with `account_has_open_payment` while one is under review); one `student_deleted` audit row with row counts only (no name, email or phone); rate limited by `settings.rate_delete_student_per_hour`; errors `not_authenticated`, `forbidden`, `invalid_input`, `student_not_found`, `account_has_open_payment`, `rate_limited`; authenticated execute only |
| `request_account_deletion` | p_password text | `{ok:true,scheduled_for}` or `{ok:false,error:'wrong_password'\|'account_has_open_payment'}` | A5 / AUTH-03; students only (`forbidden` otherwise); empty password `invalid_input`; password checked against `auth.users.encrypted_password` with `crypt` (no captcha needed); `settings.rate_account_deletion_per_hour` attempts per hour, wrong passwords are returned (not raised) so they count; idempotent while scheduled; cancels `awaiting_payment` / `rejected` orders; schedules `now() + account_deletion_grace_days` in `private.account_deletions`; audit `account_deletion_requested`. While scheduled, a trigger on `orders` refuses a new order or proof submission with `deletion_scheduled` |
| `get_my_account_deletion` | — | `{scheduled_for (null when none), grace_days}` | A5; any signed-in user |
| `cancel_account_deletion` | — | `{ok:true}` | A5; no password; no-op when nothing is scheduled; audit `account_deletion_cancelled` |
| `report_question` | p_question_id uuid, p_reason text, p_note text | `{ok:true,report_id,existing}` or `{ok:false,error:'rate_limited'}` | C-6 / QB-04; authenticated only; published question and has_access_topic required; one open report per student/question; existing reports are returned unchanged; settings.rate_report_per_min per minute, including duplicate and rejected-over-quota calls; invalid input/access raises invalid_input before counting |
| `teacher_list_review_queue` | p_section text, p_page int | `{total,page,page_size,rows:[{question_id,external_ref,stem_preview,status,open_count,oldest_report_at,reasons,latest_note}]}` | C-6 / QB-08 / T-08; teacher only; section reported or needs_review; one-based pages sized by bank_page_size; open count descending, oldest report ascending (nulls last), question id; first-line stem preview; reasons is a reason-to-count object; latest_note is the latest nonempty open-report note |
| `teacher_list_question_reports` | p_question_id uuid | `[{report_id,reason,note,created_at,full_name}]` | C-6 / T-08; teacher only; open reports only, oldest first then report id; full_name is the reporting student's profile name; unknown question raises invalid_input |
| `teacher_resolve_reports` | p_question_id uuid, p_outcome text, p_note text | `{closed:n}` | C-6 / T-08; teacher only; fixed or dismissed; closes all and only the question's open reports, records resolved_at/resolved_by/teacher_note; leaves question status unchanged; one question_reports.resolve audit row with only outcome and closed count |
| `teacher_review_counts` | none | `{reported,needs_review}` | C-6 / QB-08 / T-08; teacher only; reported counts questions with open reports; needs_review counts questions with that status, including those without reports; a question may appear in both tabs |
| `get_mock_hub` | p_course_id uuid | `{passed_topics,total_topics,forms:[{form_no,k,need,state,group_id}],active_group}` (`group_id` is the mock's group uuid when `state` is `finished`, else null: the student opens the report with it) (`total_topics` = published topics of the course; `need` equals it for every form while `mock_unlock_require_all_topics` is 1, else `first + (k − 1) × step`); `state` is `locked`/`available`/`in_progress`/`finished`, `active_group` null when nothing is unfinished | MCK-03 / MCK-09; authenticated; active enrolment (`not_enrolled`, `access_expired`) unless the caller has an unfinished mock of the course: then it answers normally (that form `in_progress`, `active_group` set) even after the enrolment expired or stopped being active; advances the caller's overdue mocks first; creates the SAT template on first use; `form_no` is the real number, `k` the 1-based rank among playable forms (08 §2.1); rate limited with `rate_start_per_min` |
| `start_mock` | p_course_id uuid | Session (below) | MCK-03; authenticated; resumes the unfinished mock (even after the enrolment expired), else starts the lowest unstarted unlocked form: M1 attempt, questions in slot order, exposure rows; `mock_locked` (forms exist but none unlocked), `mock_none_available` (no unstarted playable form), `not_enrolled`, `access_expired`, `invalid_input` (null or non-SAT course), `internal` (the form, blueprint, a scale table or `sat_scale_margin` is invalid or the longest test does not fit the scale tables: nothing is inserted; 08 §2.1); `rate_start_per_min` |
| `get_mock_session` | p_group_id uuid | Session | MCK-03; authenticated, own group only (else `invalid_input`); advances overdue mocks first; `rate_save_per_min` |
| `start_mock_module2` | p_group_id uuid | Session | MCK-03; authenticated; starts module 2 now during the gap; idempotent; M1 not yet submitted or foreign group: `invalid_input`; `rate_start_per_min` |
| `teacher_mock_overview` | p_course_id uuid | `{template:{id,name,blueprint},need_per_form:[{domain,difficulty,type,count}],forms:[{set_no,form_no,status,published_at}],next_form:{missing,no_domain}}` | MCK-03; teacher only; creates the course's SAT template on first call; `need_per_form` computed from the blueprint slots (08 §3); `missing` as in `teacher_assemble_mock_form`; non-SAT or null course: `invalid_input` |
| `teacher_assemble_mock_form` | p_course_id uuid, p_set_no int | `{ok:true,set_no,form_no}` or `{ok:false,missing:[{domain,difficulty,type,needed,available,modules}],no_domain}` | MCK-03; teacher only; builds a draft form (M1, M2E, M2H = 66 questions) from the template blueprint, random pick per cell, `form_no` = max in the set + 1; shortage is returned, nothing inserted; `no_domain` = published mock_reserve questions without exactly one blueprint domain; `p_set_no` null or < 1: `invalid_input`; per-template advisory lock |
| `teacher_get_mock_form` | p_course_id uuid, p_set_no int, p_form_no int | `{set_no,form_no,status,published_at,modules:[{module,questions:[{slot_no,id,external_ref,type,difficulty,domain,stem_md}]}]}` | MCK-03; teacher only; modules M1, M2E, M2H, questions in slot order; no key, explanation or choices (preview via `teacher_get_question`); unknown form: `invalid_input` |
| `teacher_mock_swap_candidates` | p_course_id uuid, p_set_no int, p_form_no int, p_question_id uuid | `[{id,external_ref,stem_md}]` | MCK-03; teacher only; unused eligible questions of the slot's cell (from the blueprint slot, not the question's current attributes), ordered by `external_ref`; question not in the form: `invalid_input` |
| `teacher_swap_mock_question` | p_course_id uuid, p_set_no int, p_form_no int, p_old_id uuid, p_new_id uuid | `{ok:true}` | MCK-03; teacher only; replaces `p_old_id` in the same module and slot; `p_new_id` must be an unused eligible question of the slot's cell else `invalid_input`; published form: `mock_form_published` |
| `teacher_delete_mock_draft` | p_course_id uuid, p_set_no int, p_form_no int | `{ok:true}` | MCK-03; teacher only; deletes the form's three rows, freeing its questions; unknown form: `invalid_input`; published form: `mock_form_published` |
| `teacher_publish_mock_form` | p_course_id uuid, p_set_no int, p_form_no int | `{ok:true}` or `{ok:false,stale:[question ids]}` | MCK-03; teacher only; re-checks all 66 questions (published mock_reserve, one blueprint domain, still in their slot's cell); stale ids in module then slot order, nothing changes; else status `published` and one `published_at` on the three rows; already published: `mock_form_published` |
| `create_order` | p_course_id uuid, p_method text (`instapay`/`wallet`), p_target_test_date date, p_coupon_code text default null | `{ok:true, order:{id,course_id,status,amount_minor,currency,payment_method,target_test_date,expires_at,coupon_code}, receiver}` or `{ok:false, error}` | PAY-02 / PAY-05; authenticated, web purchase flow; EGP only; the server computes the amount (price minus coupon) and locks it, `receiver` is `settings.payment_methods[method]`; one open order per student per course; coupon re-checked here, its `used_count` rises on approval; a coupon that would make the amount 0 is `invalid_coupon`; returned errors `course_not_found`, `already_enrolled` (active enrolment), `order_open_exists` (with `order_id`), `price_unavailable`, `invalid_coupon`; raised `not_authenticated`, `invalid_input` (method, test date range as `redeem_activation_code`), `rate_limited` (`settings.rate_order_per_hour`, 10); status `awaiting_payment` |
| `cancel_my_order` | p_order_id uuid | `{ok:true, order_id, status:'cancelled'}` or `{ok:false, error}` | PAY-02; authenticated only; own order in `awaiting_payment` only (before proof is sent); sets status `cancelled`, which is not an open status, so the student can start a new order at once (change method or coupon); returned errors `order_not_found`, `order_not_open`; raised `not_authenticated`, `rate_limited` (same rate key family as orders) |
| `submit_payment_proof` | p_order_id uuid, p_reference text (4-64), p_sender text (3-64), p_screenshot_path text | `{ok:true, order_id, status:'under_review'}` or `{ok:false, error}` | PAY-02; own order in `awaiting_payment` or `rejected` (resubmit clears the reject reason); the path must be `{uid}/{order_id}/{file}` of an object already in the `payment-proofs` bucket; reference unique per method, case-insensitive; returned errors `order_not_found`, `order_not_open`, `order_expired` (awaiting order past `expires_at`, or rejected order `order_expiry_hours` after the rejection), `proof_missing`, `duplicate_reference`; raised `not_authenticated`, `invalid_input`, `rate_limited` (`settings.rate_proof_per_hour`, 10) |
| `get_my_orders` | p_course_id uuid default null | `[{id,course_id,course_title,course_slug,status,amount_minor,currency,payment_method,target_test_date,expires_at,created_at,decided_at,reject_reason,receiver}]` | PAY-02; authenticated only; the caller's orders, newest first; `reject_reason` only while `rejected`, `receiver` only while `awaiting_payment` or `rejected` |
| `list_payment_requests` | p_status text default null, p_page int default 1 | `{total,page,page_size,rows:[{order_id,status,student_id,student_name,student_email,course_id,course_title,amount_minor,currency,payment_method,target_test_date,created_at,decided_at,reject_reason,proof:{reference,sender,screenshot_path,created_at} or null}]}` | PAY-03; `can_review_payments()` (teacher or assistant); newest proof per order, newest first; page size `settings.payment_page_size` (20); the reviewer reads the screenshot through a signed URL of `screenshot_path`; errors `not_authenticated`, `forbidden`, `invalid_input` |
| `approve_payment_request` | p_order_id uuid | `{ok:true, order_id, enrollment_id, expires_at}` | PAY-03; `can_review_payments()`; order must be `under_review`; locks the order and creates the enrolment in the same transaction with the PAY-07 window (a refunded or expired enrolment row is re-activated); increments the coupon `used_count`; records `reviewed_by` and `decided_at`; audit `payment.approve`; a reviewer cannot decide their own order (`forbidden`); errors `forbidden`, `invalid_input`, `order_not_found`, `invalid_state`, `already_enrolled` (active access exists) |
| `reject_payment_request` | p_order_id uuid, p_reason text (1-500) | `{ok:true, order_id}` | PAY-03; `can_review_payments()`; reason required; order `under_review` → `rejected`; the student may resubmit proof on the same order until `order_expiry_hours` after the rejection; not on the reviewer's own order; audit `payment.reject`; errors `forbidden`, `invalid_input`, `order_not_found`, `invalid_state` |
| `teacher_refund_order` | p_order_id uuid | `{ok:true, order_id}` | PAY-11; teacher only (not the assistant); order `approved` and within `settings.refund_window_hours` of `decided_at` else `refund_window_closed`; order → `refunded`, enrolment `refunded` (access revoked); coupon `used_count` is not restored; the money goes back outside the platform; audit `payment.refund`; errors `forbidden`, `invalid_input`, `order_not_found`, `invalid_state`, `refund_window_closed` |
| `teacher_set_assistant` | p_email text, p_enabled boolean | `{ok:true, user_id, role}` | ADM-08; teacher only; looks up an existing account by trimmed, case-insensitive email (`student_not_found`); sets role `assistant`, or back to `student` on removal; teachers and parents are `forbidden`; audit `role.assistant_set`; errors `forbidden`, `invalid_input`, `student_not_found` |
| `teacher_list_coupons` | none | `[{id, code, course_id, course_title, percent_off, amount_off_minor, currency, max_uses, used_count, expires_at, active, status, locked, created_at}]` | PAY-05 / ADM-05; teacher only (assistants get `forbidden`); newest first; `status` on the server clock, first match wins: `inactive`, `expired`, `used_up`, `active`; `locked` = an order uses the coupon |
| `teacher_save_coupon` | p_id uuid (null creates), p_code text, p_course_id uuid, p_percent_off int, p_amount_off_minor int, p_max_uses int, p_expires_at timestamptz, p_active boolean | `{ok:true, id}` | PAY-05; teacher only; exactly one of percent (1-100) / amount (> 0, stored as EGP); code trimmed, stored in capitals, 3-32 of `A-Z 0-9 - _` on create and never changes; `in_use` if discount or course change once an order uses the coupon; `coupon_covers_price` when an active coupon would make the price 0 (S4-4); one `payment.coupon_save` audit row; errors `invalid_input`, `coupon_not_found`, `coupon_code_taken`, `in_use`, `coupon_covers_price` |
| `teacher_generate_activation_codes` | p_course_id uuid, p_count int, p_note text | `{ok:true, batch_id, count}` | PAY-06; teacher only; count 1..`settings.code_batch_max` (100), label 1-120 characters (trimmed), draft courses allowed; `created_by` = the teacher; audit `codes.generate` holds the batch id, count and course id only, never a code (S4-9); errors `invalid_input`, `internal` (missing setting) |
| `teacher_list_code_batches` | p_page int default 1 | `{total, page, page_size, max_count, rows:[{batch_id, course_id, course_title, note, created_at, code_count, redeemed_count}]}` | PAY-06; teacher only; newest first; page size `settings.payment_page_size`; `max_count` = `settings.code_batch_max`; page below 1: `invalid_input` |
| `teacher_get_code_batch` | p_batch_id uuid | `{batch:{same fields as a row}, codes:[{id, code, redeemed_at, student_name, student_email}]}` | PAY-06; teacher only; redeemed first (latest first), then by code; redeemed means `redeemed_at is not null`, so a deleted student has a date and null name and email; null or unknown batch: `invalid_input` |
| `teacher_set_price` | p_course_id uuid, p_amount_minor int | `{ok:true, price_id, amount_minor}` | ADM-05; teacher only; updates (or inserts) the active EGP `full` price, existing orders keep their locked amount; audit `payment.price_set`; errors `forbidden`, `invalid_input` |
| `teacher_get_payment_settings`, `teacher_save_payment_settings` | none / `p_methods jsonb` | `{methods}` / `{ok:true, methods}` | ADM-05; teacher only; shape `{instapay:{ipa,receiver_name}, wallet:{number,provider,receiver_name}}`, string values up to 100 chars, no other keys (`invalid_input`); the student sees them on the checkout screen; save audits `payment.settings_save` |
| `teacher_list_prices` | none | `[{course_id,code,title,is_published,amount_minor,currency}]` ordered by course sort | ADM-05; teacher only; every course including drafts; `amount_minor`/`currency` are the active EGP `full` price (the row `teacher_set_price` writes) or null when none; errors `not_authenticated`, `forbidden` |
| `teacher_list_assistants` | none | `[{user_id,name,email,since}]` ordered by name | ADM-08; teacher only; profiles with role `assistant`; `email` from `auth.users`; `since` is the latest `role.assistant_set` audit time for that user; errors `not_authenticated`, `forbidden` |

Teacher-only `teacher_*` RPCs may read/write keys for the teacher only.

Question-report reasons are `answer_key`, `typo`, `math_display`, `other`. Student and teacher notes are optional plain text, trimmed, at most 500 characters; blank notes become null. Direct student inserts are denied; the existing select-own policy remains. Quota errors are returned without raising, retaining the private counter increment, including over-quota calls. Statuses are `open`, `resolved_fixed`, `resolved_dismissed`.

Course-builder RPCs require authentication (`not_authenticated`) and teacher role (`forbidden`).
Only `authenticated` has execute permission; `anon` has none. Every successful builder write
records actor, action, entity, entity_id and before/after diff in `audit_log`.
| `teacher_matrix` | course_id, filters | rows | completion matrix (ANL-05) |
| `teacher_class_insights` | course_id, topic_id? | stats | ANL-06 |

Quiz RPCs run lazy expiry before checking access. A later raised error (including
`access_expired`, `cooldown_active` or `deadline_passed`) rolls those expiry writes back with
the request. Durable cleanup after a rejected request requires a separate successful transaction.

### 1.2 Edge Functions

Deployed as three functions (16 §8): `api` (Hono router for the routes below), `notes` (SEC-12, kept apart so a memory spike while stamping cannot take down video or payments), `ai-tutor`. `payment-webhook` is dropped (no gateway, ADR-003).
Sensitive routes (`video-otp`, `notes/file`, `notes/check`, `register-device`, `ai-tutor`) verify a Firebase App Check token (ADR-008).

| Name | Purpose |
|------|---------|
| `register-device` | Validate device fingerprint against limit; insert/revoke; returns `ok` or `limit_reached` + device list. `platform` (`web`/`android`/`ios`/`windows`) is passed on unchecked; the database refuses any other value. **Release order (SEC-13):** the migration that accepts `windows` goes to a server before a Windows app that sends it is released against that server |
| `cron/purge-proofs` | `POST /api/cron/purge-proofs`, called only by pg_cron (`private.request_proof_purge()` via pg_net) with header `x-cron-secret` = Vault `cron_secret`, checked in the database by `service_cron_secret_ok` (service role only, hashed compare; else `forbidden`). The secret has no copy outside Vault. Lists due screenshots with `service_due_payment_proofs` (service role only, at most `proof_purge_batch`), deletes them through the Storage API, then `service_mark_purged_proofs`. Returns `{ok, deleted, marked}`; failures are reported with fixed text (object names carry user ids). Missing service key: `internal` and reported; nothing is deleted |
| `cron/analytics` | `POST /api/cron/analytics`, called only by pg_cron (`private.request_analytics_flush()`, job `send-analytics-events`, every 10 minutes, only while unsent rows exist) with header `x-cron-secret`, checked as for `cron/purge-proofs`. Reads up to `analytics_batch_size` (500) rows with `service_due_analytics_events`, posts them to PostHog `POST {POSTHOG_HOST}/batch/` (`distinct_id` = user id, event `uuid` for dedup, `$geoip_disable`), then `service_mark_analytics_sent`; at most 5 batches per call. Both RPCs are service role only. Returns `{ok, sent}`. A PostHog error leaves the rows unsent and is reported with the status only. Missing `POSTHOG_KEY` / `POSTHOG_HOST`: `{ok:true, sent:0}`, reported once per isolate |
| `notify-payment` | `POST /api/notify-payment` body `{order_id, event}`, `event` = `requested` / `approved` / `rejected`. Sends the payment emails through Brevo (secrets `BREVO_API_KEY`, `BREVO_SENDER_EMAIL`). New request → teacher; approved → student (this email is the receipt, PAY-10); rejected → student with the reason. The client calls it best-effort after the action commits; it never grants access. Runs `claim_payment_email` as the caller (checks the caller and the order state, makes each email once per order, event and round via `private.order_emails`; a resubmitted proof or a new decision starts a new round, returns only `{send}`), then reads recipients and facts with the service role (`get_payment_email_facts`, only for a live claim) and sends after responding (`EdgeRuntime.waitUntil`). On a failure it calls `release_payment_email` (service role only) so a retry can send, at most 3 sends per order, event and round. Missing secrets: responds `{ok:true, sent:false}` and reports; the payment flow is unaffected |
| ~~`create-checkout`~~, ~~`payment-webhook`~~ | Dropped (2026-12-07): they belonged to the Paymob design. Order creation and approval are RPCs (§1.1) |
| `health` | GET /api/health, uptime-monitor target. No JWT, no App Check, no data: `{ok:true}` 200 when an anon PostgREST read (`courses?select=id&limit=1`) succeeds, else `{ok:false}` 503. `cache-control: no-store`; the ping result is cached 10 s per isolate |
| `video-otp` | Planned L-2a EF: POST /api/video-otp {asset_id, session_id?}; JWT → App Check → caller video_playback_grant; `session_id` is optional (absent = take the stream over, a uuid = renew, anything else `invalid_input`); returns provider/hls_url/expires_at/watermark {name,short_id}/resume_s/session_id (a uuid, null for staff; the client sends it back to renew); a renew that lost the stream answers 409 `playback_superseded`. URL uses SUPABASE_URL; token carries iat, playlist TTL settings.video_playlist_ttl_s and the stream session `s` (null only for staff) |
| `v/*` | Planned L-2a EF: GET /api/v/:token/master.m3u8, /:name.m3u8 and /key; signed path token; playlists/segments use playlist TTL, key also enforces settings.video_key_ttl_s since iat; after token verification, service-role-only public.service_video_key returns key_hex/r2_prefix for server-side hex decoding; key and playlists no-store; segment GETs presigned; restricted filenames and CORS; SEC-11: a token without `s` is refused, a non-null `s` is checked through `service_video_stream_current` after the token and TTL checks and before the key or storage is read, and a superseded session gets 409 `playback_superseded` (null `s`, staff only, skips the check) |
| `teacher/video-delete` | Planned L-2a EF: POST /api/teacher/video-delete {asset_id}; JWT → caller teacher_video_prefix → R2 list/delete under prefix → caller teacher_delete_video; R2 failure returns internal and preserves DB row for retry; CORS |
| `teacher/video-upload-urls` | POST /api/teacher/video-upload-urls {asset_id,files}; JWT, UUID and 1-2000 unique file names validated before caller teacher_video_upload_grant; names match `^[A-Za-z0-9_-]{1,64}\.(m3u8\|ts)$` and include master.m3u8; returns `{urls:{file:url},expires_in}` with presigned PUT URLs beneath the granted prefix and configured TTL; teacher CORS, no-store; storage secrets remain server-side |
| `notes/file` | SEC-12: `POST /functions/v1/notes/file {asset_id}`, function `notes` (not `api`); JWT, then App Check, then `notes_file_grant` as the caller (it applies the device, rate-limit and access rules, §1.1); the object is read with the service role through a short-lived signed URL (size-capped, a missing object is `invalid_input`). A student gets a copy with the name and short id stamped on every page (a light diagonal line and a footer line, placed from the crop box and `/Rotate`; a long name is shrunk to fit the page; a name the PDF font cannot draw, such as an Arabic one, or one that would need a diagonal under 8 pt or a footer under 5 pt on that page, is left out and the short id alone is printed there); a teacher gets the original. The file is fully rewritten (never an incremental update), an encrypted or damaged file is refused (`internal`, no bytes), and the clean file is never sent instead. Response 200, `content-type: application/octet-stream` (the Dart `functions_client` decodes any other binary type as text), `cache-control: no-store`. Errors `{error:{code,message}}` with `not_authenticated`, `invalid_input`, `device_revoked`, `rate_limited`, `forbidden`, `internal`; logs and Sentry never carry the path, name or token. CORS: the `VIDEO_ALLOWED_ORIGINS` list, on error responses too. **Memory:** the read and the stamp (also a teacher's unstamped read, and `notes/check`) run one request at a time per worker through a small in-worker queue; auth and the grant stay outside it. More than 8 requests already waiting get `rate_limited` at once instead of queueing (a worker holds one PDF at a time, 256 MB). Students have no `select` on the `notes` bucket: this function, which reads with the service role, is the only way to a student's copy |
| `notes/check` | SEC-12: `POST /functions/v1/notes/check {asset_id}`, teachers only (a student gets `forbidden` before any object is read). The upload check: after the PDF is uploaded and before `teacher_confirm_notes_asset`, it does a trial stamp and returns `{ok:true}`, or `notes_invalid_pdf` for a file that cannot be stamped (encrypted, damaged, no pages, too large). Same auth, device, rate-limit, queue and error rules as `notes/file`; the app calls it between the upload and `teacher_confirm_notes_asset` and, on any failure (including a platform error such as the worker being killed), stops and removes the draft |
| `assemble-mock` | Planned (MCK-04): pick the student's next unseen published form. Teacher assembly is the `teacher_*_mock_*` RPCs in §1.1 |
| `ai-tutor` | Grounded LLM answer (see §6) |
| `import-questions` | Validate and upsert pipeline JSON (teacher) |
| `send-email` | Templates via Resend |
| `cron-*` | Every minute: `expire-attempts` → `private.expire_overdue_attempts()` (submit overdue quizzes at their deadline after `save_grace_s`). Daily at 02:00 UTC: `nightly-cleanup` → `private.nightly_cleanup()` (abandon practice inactive for `practice_stale_h`, default 24 hours; purge rate-limit windows older than one day; delete `cron.job_run_details` rows older than `cron_history_keep_days`, default 7). Hourly at :05: `account-deletions` → `private.run_account_deletions()` (A5: deletes accounts past `scheduled_for`, at most `account_deletion_batch`; one that fails, such as an order under review, waits for the next run). Daily at 03:30 UTC: `purge-payment-proofs` → `private.request_proof_purge()` (payment proof screenshots past `proof_retention_days`, see Payments). Planned: expire enrollments, inactivity nudges, mastery decay, live reminders |

**Mock Session** (`start_mock`, `get_mock_session`, `start_mock_module2`; no answer keys, route or score ever):
`{stage:'module', group_id, module_no, attempt_id, title, time_limit_s, deadline, server_now, warn_s (`settings.mock_warn_s`), questions:[{id,type,stem_md,choices}] (no difficulty: it would reveal the route), answers:[{question_id,answer,marked,eliminated}], client_seq}`
(same shape as the `start_quiz` payload) · `{stage:'gap', group_id, gap_until, server_now}` · `{stage:'finished', group_id, result_id}`.
The `mock_results` row (read under RLS) can have null `est_low`/`est_high` when the estimate could not be computed at
finish; show the scores without a range. After the finish the client reads its two module attempt ids with a direct `attempts` select (`id, module_no` where `mock_attempt_group` = the group and `kind = 'mock_module'`; RLS shows them only once the group has a result) and calls `get_attempt_review` once per module (MCK-04). `warn_s` in a module payload is `least(mock_warn_s, time_limit_s)`.

**`save_answer` / `submit_attempt` for `kind='mock_module'`:** `save_answer` takes the same arguments (including
`p_eliminated`) and has no enrolment or topic check — a started mock always ends — only the deadline (`started_at +
time_limit_s + save_grace_s`, else `deadline_passed`). `submit_attempt` closes the module at `least(now, deadline)` and
returns **only** `{stage, group_id, …}` (`gap` after M1 with `gap_until`; `finished` with `result_id` after M2; `module` if M2 is
already running): no score, route or key before module 2 ends. Quiz and homework behaviour is unchanged.

**Internal (no grants):** `private.mock_tick(uid)` (finish overdue modules at their deadline, auto-start M2 at `gap_until`; every
mock RPC and the cron call it, under advisory lock `private.mock_lock_key(uid)`), `private.finish_mock_module`, and
`private.has_active_exam(uid) → boolean` — true during an in-progress quiz, an in-progress mock module, or the gap between
modules; used by the `ai-tutor` Edge Function to refuse during an exam (§6, AI-03). `private.expire_overdue_attempts()` (cron,
every minute) now also advances students with an overdue mock module or an ended gap, skipping any student whose lock is busy.

## 2. Unlock state machine

`get_course_map` is the read side of this state machine. With an active enrolment it
returns `access: "full"` and applies the normal unlock rules below. With a slug and
**no enrolment row in that course**, it returns `access: "preview"`: completed topics
stay completed, free topics are open, and other topics are locked with
`locked_reason: "needs_access"` (`after_title: null`). First position, a previous
quiz pass and teacher unlocks do not open non-free preview topics. A course with no
free topics returns its map with every unfinished topic locked. Enrolled locks use
`previous_quiz`. Expired or inactive enrolments raise `access_expired`, including
on free topics; slugless calls without any enrolment still raise `not_enrolled`.
Preview progress is stored in the existing `topic_progress` row and carries over
when the student activates. `get_topic` validates topic access before selecting
asset lists; locked non-free assets are never exposed to preview users.

```
Topic t for user u:
  LOCKED     → UNLOCKED      when: t is first topic of course
                                   OR previous topic quiz_passed
                                   OR teacher_unlock
                                   OR t.is_free_preview
  Steps inside an UNLOCKED topic (each requires the previous):
    video      done when video_pct ≥ settings.video_done_pct (80)
    notes      done when notes_opened_at not null
    practice   done when practice_count ≥ settings.practice_min (10)
    homework   done when homework_submitted_at not null
    quiz       done when quiz_best_score ≥ settings.pass_mark (75)
  UNLOCKED → COMPLETED when quiz done
```
`private.topic_states(u, course)` derives unlocks from stored quiz progress and teacher unlocks.
Enrollment must be active when an enrolment row exists; expired → read-only access to nothing (Proposed:
keep analytics visible).

Notes (L-3): the private `notes` Storage bucket accepts PDFs only, limited by
`settings.notes_max_mb` (20 MB, applied to the bucket at migration time). Paths are
`<topic_id>/<asset_id>.pdf`; Storage RLS uses `has_access_topic` and requires active course access or a free preview
with no course enrolment row, an open/completed
topic and a ready asset, or the teacher role. Pending notes are hidden from students.
The client keeps opened PDFs in a device cache capped by `settings.notes_cache_max_mb`
(50 MB, least recently used dropped first, cleared on sign-out); a cache hit is served only
after a Storage `exists` check passes the same RLS.
Opening any ready notes once completes the notes step; topics without ready notes skip it.
Teacher notes writes are audited as `notes.create`, `notes.confirm`, `notes.update`,
`notes.reorder` and `notes.delete`. All six new RPCs require authentication; the five
teacher RPCs also enforce teacher role. Only `authenticated` can execute them.

Homework (PRC-02): after the practice minimum, one untimed, autosaved set is available.
Submission completes the step regardless of score and is required before the quiz. Skip
homework when the topic has no published practice questions or the student already passed
its quiz. Answers do not increase practice_count. Submit returns scores only; full keys and
explanations are available only through get_attempt_review after submission. Homework has
no retakes, cooldown, deadline or topic unlock.

## 3. Question drawing rules

| Kind | Pool | Count | Selection |
|------|------|-------|-----------|
| practice | practice | on demand | filter subtopic/difficulty; unseen first, then oldest-seen |
| homework | published practice | up to `settings.homework_size` (20), fewer if pool is smaller | not answered in practice first, then oldest exposure (`question_exposure.first_seen_at`, unseen first), random ties; frozen at start_homework; E/M/H blueprint and subtopic coverage deferred |
| quiz | quiz | 12 + 3 spiral | 25% E / 50% M / 25% H; spiral = 3 from quiz pools of previously passed topics, prefer user's weak skills; never repeat a quiz question the user has seen |
| review (after failed quiz) | practice | 8 | weighted to skills missed in the failed quiz |
| drill (after mock) | practice | 10–15 | weakest skills in the mock |
| mock | mock_reserve | per form | see 08 |

All counts/mixes in `settings`. The draw is frozen into `attempt_questions` at `start_attempt`.
If a pool is too small to honour "no repeats", fall back to least-recently-seen and log a
`pool_exhausted` warning for the teacher.

## 4. Grading
- MCQ: `answer.choice == key.choice`.
- SPR: normalise → compare to every accepted value (rules in 08 §6).
- Score = correct / total. Practice answers do not affect quiz/homework scores but **do** update mastery.

## 5. Skill mastery (ANL-01)

Exponentially-weighted moving average per (user, skill), updated on every graded answer:

```
w(kind):  practice 0.5 · homework 1.0 · quiz 1.2 · mock 1.5
d(diff):  E 0.8 · M 1.0 · H 1.2
x = 100 if correct else 0
alpha = 0.15 * w * d
mastery_new = mastery_old + alpha * (x - mastery_old)      (start at 50 after first answer)
```
- Implemented in `private.apply_mastery` (one function, so it can be tuned). Every number is a `settings` key: `mastery_alpha`, `mastery_weights` (by attempt kind; `review` uses the practice weight, `mock_module` the mock weight), `mastery_difficulty`, `mastery_start`, `mastery_weak_below`, `mastery_min_attempts`, `mastery_trend_min_answers`.
- Counted once per graded answer: practice/review on the **first try only** (trigger on the `attempt_answers` insert; the second try and a reveal do not move mastery); quiz/homework when the attempt moves to `submitted` (unanswered = incorrect). A one-off backfill replayed earlier answers.
- Bands (ANL-01 Skills screen): **thin** = fewer than `mastery_min_attempts` answers; **weak** < `mastery_weak_below` (50); **strong** ≥ `pass_mark` (75); otherwise **building**.
- Each update also upserts `skill_mastery_daily` for the trend (weekly mean, last 8 weeks; empty below `mastery_trend_min_answers` graded answers or with fewer than 2 weeks).
- Not built yet: "slow" flags (avg_time_ms > 1.5 × skill median) and the optional nightly decay toward 50 for skills untouched > 30 days.

## 6. AI tutor (ADR-005)

```
Client: ask(question_id, attempt_id?, message)
EF ai-tutor:
  1. Auth; check attempt is submitted (or practice answered); refuse if an active quiz/mock exists
  2. Rate limit: settings.ai_daily_cap (default 20 msgs/day)
  3. Load: stem, choices, key, explanation_md, student's answer, subtopic notes excerpt
  4. System prompt: "You are the teacher's assistant. Explain ONLY using the provided solution.
     If the student's question goes beyond it or you are unsure, say so and offer to escalate.
     Never invent a different final answer. Answer in English only; the product targets international schools."
  5. Call LLM, store message + token usage
  6. Return reply; client shows "Still confused? Ask the teacher" → creates escalation
```
Guardrails: refuse non-math/off-course, never reveal keys of unsubmitted items (enforced by step 1),
log everything for teacher review.

## 7. Payments (ADR-003)
No payment gateway. The student pays by InstaPay or a mobile wallet outside the app; a teacher or an
`assistant` approves the request. Design: `docs/superpowers/specs/2026-12-07-pay-manual-transfer-design.md`.
- **Currency (PAY-04):** EGP is the default for every visitor. `private.currency_for(country)` maps through
  `settings.currency_by_country`, with the same fallbacks as before. Checkout accepts EGP only:
  `create_order` refuses a non-EGP price until an international option exists (ADR-003).
- **Amount:** prices are minor units. `create_order` computes price minus coupon on the server and locks it on
  the order. The client never sends an amount.
- **Lifecycle** (`orders.status`):
  ```
  awaiting_payment -> under_review   student submits proof
  awaiting_payment -> expired        no proof within order_expiry_hours (48), pg_cron
  awaiting_payment -> cancelled      student cancels with cancel_my_order (before proof)
  rejected         -> expired        no resubmission within order_expiry_hours of the rejection, pg_cron
  under_review     -> approved       reviewer approves; enrolment created in the same transaction
  under_review     -> rejected       reviewer rejects, reason required
  rejected         -> under_review   student resubmits proof on the same order
  approved         -> refunded       teacher refunds within refund_window_hours (24); enrolment revoked
  ```
- **Rules:** one open order (`awaiting_payment` / `under_review` / `rejected`) per student per course; no new
  order while the student has an active enrolment in that course. The reference is unique per method.
  An expired or cancelled order frees the slot. `expire-orders` (pg_cron, every 10 minutes, `private.expire_open_orders()`)
  does the expiry; a proof submitted after the window returns `order_expired`.
- **Approval (PAY-03):** only `approve_payment_request` creates the enrolment, with the PAY-07 window (same rule
  as code redemption, `private.access_expires_at`); a refunded or expired enrolment row of the same student is
  re-activated, not duplicated. A reviewer cannot approve or reject their own order. Reviewers are `teacher` and `assistant` (`can_review_payments()`); who and when are
  recorded. The reviewer screen warns to check the transfer in the bank or wallet app first.
- **Proof:** reference, sender and a receipt screenshot in the private proof bucket (path
  `{user_id}/{order_id}/...`, `settings.proof_max_mb`, jpeg/png/webp). Reviewers read it through a signed URL.
  `list_payment_requests` keeps anonymised orders: `student_id`, `student_name` and `student_email` are null and
  the Sales screens show "Deleted account".
  `purge-payment-proofs` (pg_cron, daily 03:30 UTC, `private.request_proof_purge()`) deletes screenshots
  `proof_retention_days` (90) after the decision: approved (`decided_at`), refunded (`refunded_at`), expired (the
  rejection, else the payment deadline). Open and rejected orders keep them; replaced screenshots go with their
  order; objects of a deleted order go `proof_retention_days` after upload, and those of an anonymised order (`user_id` null after an account deletion, A5) are due at once. SQL cannot delete Storage files, so the
  job posts to `POST /api/cron/purge-proofs` (pg_net, header `x-cron-secret`), which deletes through the Storage
  API with the service role and sets `payment_proofs.screenshot_purged_at`. The reviewer then sees "Screenshot no
  longer available". Needs Vault secrets `project_url` and `cron_secret` (docs/setup/prod.md §4); without them the job
  does nothing.
- **Refund (PAY-11):** teacher only, within `refund_window_hours` of approval; later refunds are done by hand
  in SQL. The money goes back outside the platform. The coupon `used_count` is not restored.
- **Coupons (PAY-05):** re-checked at order creation; `used_count` rises on approval; the locked amount is
  honoured at approval. The teacher creates and edits coupons in the Sales area (`teacher_save_coupon`); the code
  never changes, discount and course lock once an order uses the coupon (S4-3), and an active coupon can't make
  the price 0 (S4-4, `coupon_covers_price`). A coupon can end above `max_uses` because use is counted on approval.
- **Rate limits:** order creation and cancellation (`create_order`, `cancel_my_order`; both on `rate_order_per_hour`) and proof submission (`rate_proof_per_hour`) use the `private` rate-limit table. `rate_limited` is raised (a Postgres exception from `private.hit_rate_limit`), not returned; business errors are returned as `{ok:false,error}`.
- **Notifications:** in-app (pending-count badge, request status) and email through Brevo (`notify-payment`).
- Deferred: renewal (PAY-08), bundle (PAY-09), USD, any gateway. The gateway columns on `orders` stay
  nullable and unused ("reserved for a future gateway", `docs/06`).
- **Activation codes (PAY-06):** call `redeem_activation_code` directly as an RPC; no Edge
  Function or third-party secret is needed. Business failures are returned as `{ok:false,error}`
  so wrong guesses count toward the quota; the sixth attempt in one minute raises `rate_limited`.
  An existing enrollment in any status returns `already_enrolled` and leaves the code unused.
  The teacher generates codes by batch in the Sales area (`teacher_generate_activation_codes`, S4-6);
  the SQL-editor path (`private.generate_activation_codes`) stays for builds with the flag off:
  [activation-code setup](setup/activation-codes.md).
- **Access window (PAY-07):** activation uses `greatest((target_test_date +
  settings.access_grace_days + 1)::timestamp at time zone 'UTC', now() +
  make_interval(days => settings.access_min_days))`. Defaults are 14 grace days and a 60-day
  minimum: access lasts through the end of the grace day, with expiration at the following
  midnight UTC, or the minimum window if later. The server computes and stores the window.
  Test date is read-only for students after activation; teacher changes and paid renewals follow later.

## 8. Device limit (AUTH-04, AUTH-05)
- The app makes a random install id (16–128 chars `[A-Za-z0-9_-]`) on first launch and keeps it in
  secure storage. On web it goes in localStorage + IndexedDB, which is a weaker guarantee we accept.
  Every request sends it as `x-device-id`: `main.dart` passes it to `Supabase.initialize(headers: ...)`
  (`DeviceIdStore.requestHeaders`), so rest, storage and function calls all carry it. It is the same value
  `register-device` stores as the fingerprint.
- After login, the client calls `register-device` (EF: App Check → `service_register_device` with the
  verified user id; users cannot call the RPC themselves). Local login therefore needs the Edge
  runtime (`scripts/db-up.ps1 -Functions`). Outcomes:
  - **known, active device** → `ok`, and `last_seen_at` is updated;
  - **known but revoked, or new** → `ok` while there are fewer than `settings.device_limit` active
    devices, otherwise `limit_reached`. A revoked device that comes back is re-activated, so it uses a
    slot like any new device;
  - **`limit_reached`** returns the active devices plus `changes_left`, and the client shows S-11.
  Teachers have no limit.
- `remove_device(device_id)` (S-11) revokes one of the caller's own active devices. Each removal is
  one change. Once there have been `settings.device_changes_30d` changes in the last 30 days it
  raises `device_limit`, and the client shows "contact your teacher".
- **Revoked sessions:**
  - The client calls `device_status(fingerprint)` (`active | revoked | unknown`) on app resume and
    every minute, and signs out on `revoked`.
  - `has_access` is false when `x-device-id` names a revoked or unknown device for the caller.
  - These question paths also raise `device_revoked` (via `private.device_allowed()`): everything that
    calls `private.practice_access` (`get_practice_questions`, `check_practice_answer`, `start_quiz`,
    `start_homework`, `get_topic`, notes and the review set; free-preview topics included),
    `private.mock_session` (`start_mock`, `get_mock_session`, `start_mock_module2`) and
    `get_attempt_review`. The mock branches of `save_answer` and `submit_attempt` are not checked on
    purpose: a started mock always ends.
  - A **missing** header is refused: `settings.device_header_required` is true (migration
    `20261223110000_auth04_require_device_header.sql`). The client sends the header. Setting it to
    false is the off switch: a missing header is then allowed again.
  - Clients cannot read `devices.device_fingerprint`: authenticated has column-level select on every
    other column. The fingerprint is only compared inside the `security definer` RPCs and the
    `register-device` Edge Function.
- **One video at a time (SEC-11):** `video_playback_grant` also resolves `x-device-id` to the caller's own
  active `devices` row (null when the header is absent or names no active device) and keeps it on the
  student's stream row. A different device taking a stream seen within `settings.video_stream_active_s`
  is logged in `private.video_stream_switches`. The rule itself is per playback and does not depend on
  the header being enforced.
- **Teacher (AUTH-05):**
  - `teacher_list_devices(user_id)` lists all devices plus the changes used;
  - `teacher_revoke_device(device_id)` revokes one device;
  - `teacher_reset_devices(user_id)` revokes every device and clears the change counter.
  Each action is written to `audit_log`.
- Registration and removal lock the caller's `profiles` row, so parallel calls cannot overshoot the limit.

## 9. Error codes
`version_conflict` (question changed since loading; reload before saving),
`mock_form_published` (swap, delete or publish on an already published mock form),
`mock_locked` (start_mock: playable forms exist but the student has not passed enough topics for the next one),
`mock_none_available` (start_mock: no unstarted playable form left in the student's set),
`mock_settings_invalid` (a mock setting — unlock numbers, margin or scale table — is malformed; a content/config error, not expected in production),
`in_use` (course-builder deletion blocked by children or FK references; teacher_save_coupon: an order already uses the coupon),
`coupon_not_found` (teacher_save_coupon: unknown id), `coupon_code_taken` (teacher_save_coupon: another coupon has the code), `coupon_covers_price` (teacher_save_coupon: an active coupon would make the price 0),
`student_not_found` (admin_delete_student: no account has that email), `student_has_orders` (no longer raised since A5), `wrong_password` (request_account_deletion), `account_has_open_payment` (account deletion while an order is under review), `deletion_scheduled` (new order or proof while the account is scheduled for deletion),
`not_authenticated`, `forbidden`, `invalid_input`, `not_enrolled`, `access_expired`, `topic_locked`,
`playback_superseded` (SEC-11: another player took the account's single video stream; raised by `save_video_progress`, returned by `video_playback_grant` and the key and playlist routes as 409; expected, never reported to Sentry),
`notes_invalid_pdf` (SEC-12: the `notes/check` upload check could not stamp the file: encrypted, damaged, no pages or too large; also a client-only code for an unreadable PDF),
`video_needed` (a ready video is below settings.video_done_pct; exempt when practice_count >= settings.practice_min or quiz_passed_at is set; checked before notes_needed),
`notes_needed` (ready notes exist but notes_opened_at is null; exempt when practice_count >= settings.practice_min or quiz_passed_at is set, which also makes get_topic.notes_done true),
`practice_needed` (practice_count below settings.practice_min), `homework_needed` (submit homework before starting the quiz; exempt when no published practice questions or quiz already passed), `review_needed` (finish the review set before a quiz retake), `attempt_not_submitted` (quiz/homework review requires a submitted attempt), `attempt_closed`, `deadline_passed`, `device_limit`, `device_revoked`, `cooldown_active`, `pool_exhausted`,
`quota_exceeded` (video reservation exceeds settings.video_storage_cap_mb; returned with used_mb and cap_mb, never raised),
`rate_limited`, `payment_invalid` (old gateway code, unused now), `code_invalid` (unknown code or unpublished course),
`code_used` (already redeemed), `already_enrolled` (any existing enrollment for the course; also returned by `create_order`),
`order_open_exists` (create_order: the student already has an open order for the course),
`course_not_found` (create_order: unknown or unpublished course), `price_unavailable` (create_order: no active EGP price), `invalid_coupon` (create_order: unknown, inactive, expired, used up, out of scope, or the discount covers the whole price),
`order_not_found` (no such order, or not the caller's), `order_not_open` (submit_payment_proof: the order takes no proof now; cancel_my_order: the order is not in `awaiting_payment`), `proof_missing` (submit_payment_proof: the screenshot object is not in storage), `invalid_state` (approve, reject or refund: the order is not in the required status), `order_expired` (submit_payment_proof: the order passed `order_expiry_hours` without proof, or since its rejection),
`duplicate_reference` (submit_payment_proof: that transaction reference was already used for the method), `refund_window_closed` (teacher_refund_order: past `refund_window_hours` since approval),
`invalid_key` (malformed answer key — content error), `internal` (unexpected failure: an Edge Function error, or an RPC that found invalid server data such as a broken mock blueprint or scale table).
`mock_route_invalid` and `mock_raw_invalid` are raised only by `private.mock_score` on impossible input; no client call can pass them, so treat them as `internal`.

`redeem_activation_code` returns `code_invalid`, `code_used` and `already_enrolled` inside
`{ok:false,error}`; these are successful SQL transactions that retain the rate-limit increment.
Its authentication, input-validation and rate-limit errors are raised with the code as the message.

Client-only codes (GoTrue / transport; never returned by an RPC or Edge Function):
`invalid_credentials`, `email_not_confirmed`, `email_taken`, `weak_password`, `captcha_failed` (GoTrue rejected the Turnstile token), `network`. `rate_limited` is reused for GoTrue rate limits.
Video upload (browser transcode, VID-01): `video_too_large`, `video_too_long` (source over settings.video_upload_max_source_mb / video_upload_max_duration_s), `video_transcode_failed`, `video_engine_load_failed` (ffmpeg core could not be fetched from the CDN or failed its pinned SHA-256 check), `video_upload_failed`, `video_cleanup_failed` (reservation could not be deleted after a failed upload).
