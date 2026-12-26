# 06 — Data Model (Postgres / Supabase)

Conventions: `uuid` PKs (`gen_random_uuid()`), `created_at timestamptz default now()`,
snake_case, enums as Postgres enums, soft-delete via `status`/`retired` not row deletion.
This is the **starting schema** — the first migration should implement it close to verbatim.

Rules the first migration applies where the sketches below leave them open (F-2, docs/15 §1 row 2b):
- **Foreign keys:** a FK to `profiles` for the user's own data is `on delete cascade`; a FK to
  content or catalogue rows (`courses`, `topics`, `questions` …) is `on delete restrict`,
  because content is retired via `status`, not deleted. Authorship references (`owner_id`,
  `created_by`, `redeemed_by`, `unlocked_by`, `actor`) are `on delete set null`. `orders.user_id`
  is nullable and `on delete set null` (A5): payment records outlive the account, anonymised.
  **Student deletion (P3.7, NFR-12):** `admin_delete_student` (teacher only) deletes the `auth.users` row; the
  cascade removes the profile and every own-data table, `activation_codes.redeemed_by` becomes null (the
  code stays used), and one `audit_log` row (`student_deleted`, counts only, no name/email/phone) remains.
  Since A5 both this and the self-service path go through `private.delete_student_account`: it refuses
  while an order is `under_review` (`account_has_open_payment`), cancels unpaid orders, blanks
  `payment_proofs.sender`, nulls `orders.raw_payload`, and the proof screenshots become due for the purge
  job at once. **Self-service (A5):** `request_account_deletion` adds a `private.account_deletions` row;
  pg_cron `account-deletions` (hourly) deletes accounts past `scheduled_for`.
  `attempt_answers (attempt_id, question_id)` references `attempt_questions`, so only questions
  in the frozen draw can be answered.
- **Not null:** FKs, enums, `created_at` and every column the sketch marks `not null` or uses as a
  key are `not null`. Optional columns (marked `null`, profile details, scores) stay nullable.
- **`updated_at`:** every table that has it gets a `before update` trigger
  (`private.set_updated_at()`).
- **Sign-up:** an `after insert` trigger on `auth.users` creates the `profiles` row. `full_name`
  comes from the sign-up metadata `full_name`, falling back to the e-mail's local part, then to 'Student' (phone sign-up). `role` is
  always the default `student`; it is never read from client metadata.
- **Locked until row 3:** row 2b ships tables only. RLS is on (hardening Layer 2) but there are no
  grants or policies yet, so the API sees nothing until the RLS baseline (row 3) adds them. Only `service_role` (Edge
  Functions) gets table grants now.

## 1. ERD (simplified)

```
profiles 1─* devices
profiles 1─* enrollments *─1 courses 1─* units 1─* topics 1─* subtopics
                                    courses 1─* prices
topics 1─* topic_assets (video | notes)          subtopics *─* skills
questions *─* question_courses           questions *─1 topics / subtopics
questions 1─* question_choices           questions *─* question_skills *─1 skills
profiles 1─* attempts 1─* attempt_answers *─1 questions
profiles 1─* topic_progress *─1 topics
profiles 1─* skill_mastery *─1 skills
mock_templates 1─* mock_forms (M1, M2E, M2H) ; attempts(kind=mock_module) ─ mock_forms
profiles 1─* ai_threads 1─* ai_messages ; ai_threads ─ escalations
orders 1─1 enrollments ; orders 1─* payment_proofs ; coupons ; activation_codes
live_sessions ; announcements ; notifications ; settings ; question_reports ; audit_log
```

## 2. Enums

```sql
create type user_role        as enum ('student','teacher','parent','assistant');  -- assistant: reviews payment requests only; not is_teacher()
create type course_code      as enum ('SAT','EST');
create type question_type    as enum ('mcq','spr');
create type difficulty       as enum ('E','M','H');
create type question_status  as enum ('draft','solved','needs_review','approved','published','retired');
create type question_pool    as enum ('practice','quiz','mock_reserve');
create type attempt_kind     as enum ('practice','homework','quiz','review','mock_module','drill','diagnostic');
create type attempt_status   as enum ('in_progress','submitted','expired','abandoned');
create type step_kind        as enum ('video','notes','practice','homework','quiz');
create type enrollment_status as enum ('active','expired','refunded','suspended');
create type order_status     as enum ('awaiting_payment','under_review','approved','rejected','expired','cancelled','refunded');
-- lifecycle in docs/07 §7. `cancelled` = the student cancelled in awaiting_payment (cancel_my_order); not an open status. The old gateway values (pending/paid/failed) were replaced (mapped pending→awaiting_payment, paid→approved, failed→rejected).
create type error_type       as enum ('concept','careless','time');
```

## 3. Tables

### Identity & access
```sql
profiles(            -- 1:1 with auth.users
  id uuid pk references auth.users,
  role user_role not null default 'student',
  full_name text not null,          -- used in watermark
  phone text, country char(2), school text, grade text,
  timezone text, created_at timestamptz)

devices(
  id uuid pk, user_id uuid fk profiles,
  device_fingerprint text not null,  -- app-generated install id, stored in secure storage
  platform text, label text,   -- platform: web | android | ios | windows (SEC-13; check in register_device_for)
  last_seen_at timestamptz, revoked_at timestamptz,
  unique(user_id, device_fingerprint))

device_changes(user_id uuid, changed_at timestamptz)   -- enforces N changes / 30 days
```

### Catalogue & commerce
```sql
courses(id uuid pk, code course_code unique, title text, slug text unique,
  description text, owner_id uuid fk profiles, is_published bool, sort int)

prices(id uuid pk, course_id fk, currency char(3), amount_minor int,
  kind text check (kind in ('full','renewal','bundle')), active bool)

coupons(id uuid pk, code text unique, course_id uuid null, percent_off int null,
  amount_off_minor int null, currency char(3) null, max_uses int, used_count int,
  expires_at timestamptz, active bool)

orders(id uuid pk, user_id fk null, course_id fk, price_id fk, coupon_id fk null,
  amount_minor int, currency char(3), status order_status,
  gateway text, gateway_order_id text, gateway_txn_id text unique,
  raw_payload jsonb, created_at, paid_at)
  -- pay-manual-transfer: the gateway columns (gateway, gateway_order_id, gateway_txn_id,
  --   raw_payload, paid_at) stay but become nullable — "reserved for a future gateway", unused now;
  --   new columns: payment_method text check in ('instapay','wallet'), target_test_date date, expires_at timestamptz,
  --   reviewed_by uuid fk profiles null, decided_at timestamptz null, reject_reason text null, refunded_at timestamptz null,
  --   refunded_by uuid fk profiles null.
  --   amount_minor is locked server-side at creation (price minus coupon). Default status 'awaiting_payment'.
  --   One open order (awaiting_payment / under_review / rejected) per user per course (partial unique index). Students read every column except `raw_payload`, `reviewed_by`, `refunded_by`.

payment_proofs(id uuid pk, order_id fk orders, method text, reference text not null,
  sender text not null, screenshot_path text not null, screenshot_purged_at timestamptz null, created_at,
  unique(method, lower(reference)))              -- a resubmit after a reject adds a row (same reference on the same order updates it)
  -- screenshot_path points into the private `payment-proofs` bucket, path {user_id}/{order_id}/...;
  -- `settings.proof_max_mb`, jpeg/png/webp. Deleted `proof_retention_days` after the decision (pg_cron
  -- `purge-payment-proofs`, docs/07 §4); the path stays as history and screenshot_purged_at is set.

activation_codes(id uuid pk, code text unique, course_id fk, created_by fk,
  redeemed_by uuid null, redeemed_at timestamptz null, note text, created_at timestamptz,
  batch_id uuid not null default gen_random_uuid())   -- one generator call = one batch (PAY-06, S4-6)

enrollments(id uuid pk, user_id fk, course_id fk, order_id uuid null,
  activation_code_id uuid null, status enrollment_status,
  target_test_date date, starts_at timestamptz, expires_at timestamptz,
  mock_set_no int default 1,         -- renewal increments → fresh mocks
  unique(user_id, course_id))
```

### Course structure & content
```sql
units(id uuid pk, course_id fk, title text, sort int)
topics(id uuid pk, course_id fk, unit_id fk null, title text, slug text,
  sort int, is_free_preview bool, is_published bool)
subtopics(id uuid pk, topic_id fk, title text, sort int)

topic_assets(id uuid pk, topic_id fk, subtopic_id uuid null,
  kind text check (kind in ('video','notes','book')),
  title text, sort int,
  video_provider_id text null, duration_s int null,  -- R2 prefix now; VdoCipher id after upgrade
  storage_path text null, page_count int null)

video_chapters(id uuid pk, asset_id fk, subtopic_id fk, start_s int, label text)
private.video_keys(asset_id uuid pk fk topic_assets, key bytea not null,  -- AES-128 HLS key (ADR-002)
  r2_prefix text not null, created_at timestamptz)                  -- served only via video-otp
private.video_streams(user_id uuid pk fk profiles cascade, session_id uuid, asset_id fk topic_assets cascade,
  device_id fk devices set null, started_at, last_seen_at)  -- SEC-11: the one live stream per student; RPC access only
private.video_stream_switches(id bigint identity pk, user_id fk profiles cascade, from_device_id fk devices set null,
  to_device_id fk devices set null, created_at)  -- SEC-11: a different device took a live stream; teacher view is SEC-09

skills(id uuid pk, code text unique,  -- e.g. ALG.LIN.PARALLEL_PERP
  name text, domain text,              -- Algebra | Advanced Math | PSDA | Geometry & Trig
  course_scope course_code[])
subtopic_skills(subtopic_id fk, skill_id fk, primary key(subtopic_id, skill_id))
```

### Question bank
```sql
questions(
  id uuid pk, external_ref text unique,     -- e.g. SAT-T05-0123 from pipeline
  topic_id fk, subtopic_id fk,
  type question_type, difficulty difficulty,
  stem_md text not null,                    -- Markdown + $LaTeX$
  image_paths text[],
  hint_md text,
  desmos_friendly bool default false,
  pool question_pool, status question_status,
  source text, source_page int,
  version int default 1, created_at, updated_at)

private.question_keys(                      -- non-exposed schema; NO student access at all
  question_id uuid pk fk questions,
  correct_answer jsonb not null,            -- mcq: {"choice":"B"}; spr: {"accepted":["1/2","0.5"],"tolerance":0}
  explanation_md text,                      -- teacher-approved worked solution (also AI tutor grounding)
  misconceptions jsonb,                     -- {"A":"sign error","C":"solved for 2x"}  (P1)
  solved_by text,                           -- 'teacher' | 'ai_double_agree' | 'ai_teacher_fixed'
  updated_at timestamptz)

question_courses(question_id fk, course_id fk, primary key(...))
question_choices(id uuid pk, question_id fk, label char(1), body_md text)
question_skills(question_id fk, skill_id fk, primary key(...))
question_reports(id uuid pk, question_id fk, user_id fk, reason text,
  status text, created_at)
```

> **Security:** answer keys, explanations and misconceptions live only in `private.question_keys`.
> The `private` schema is not exposed by the API, so no policy mistake can leak it (16 §1). They reach students only through `SECURITY DEFINER` RPCs:
> `check_practice_answer` (practice) and `submit_attempt` / `get_attempt_review` (after submission).

### Progress, attempts, analytics
```sql
topic_progress(user_id fk, topic_id fk,
  video_pct int, notes_opened_at timestamptz, practice_count int,
  homework_attempt_id uuid null, homework_score numeric null, homework_submitted_at timestamptz,
  quiz_best_score numeric, quiz_passed_at timestamptz, quiz_last_failed_at timestamptz,
  unlocked_at timestamptz, unlocked_by uuid null,     -- teacher override
  primary key(user_id, topic_id))

video_progress(user_id fk, asset_id fk, watched_ranges int4range[], pct int,
  last_position_s int, updated_at, primary key(user_id, asset_id))

attempts(id uuid pk, user_id fk, kind attempt_kind, course_id fk, topic_id uuid null,
  mock_attempt_group uuid null, mock_form_id uuid null, module_no int null,
  status attempt_status, started_at, submitted_at, time_limit_s int null,
  score_raw int, score_total int, score_pct numeric, meta jsonb)

attempt_questions(attempt_id fk, question_id fk, position int,
  primary key(attempt_id, question_id))       -- frozen draw

attempt_answers(attempt_id fk, question_id fk,
  answer jsonb, is_correct bool null, time_ms int, marked_for_review bool,
  client_seq int,                               -- outbox ordering; older writes ignored (16 §3)
  eliminated jsonb, error_type error_type null, answered_at,
  primary key(attempt_id, question_id))

question_exposure(user_id fk, question_id fk, first_seen_at,
  primary key(user_id, question_id))          -- drives "never repeat" for quizzes/mocks

skill_mastery(user_id fk, skill_id fk, mastery numeric,  -- 0..100, EWMA
  attempts int, correct int, avg_time_ms int, updated_at,
  primary key(user_id, skill_id))
skill_mastery_daily(user_id fk, skill_id fk, day date,     -- trend history; written only by private.apply_mastery
  mastery numeric, primary key(user_id, skill_id, day))
  -- quiz attempts.meta.report.skills = [{code,name,correct,total}] (ANL-02)

mistake_notebook(user_id fk, question_id fk, added_at, correct_streak int,
  cleared_at timestamptz null, primary key(user_id, question_id))
```

### Mocks
```sql
mock_templates(id uuid pk, course_id fk, name text, adaptive bool,
  blueprint jsonb)            -- see 08 §3
mock_forms(id uuid pk, template_id fk, set_no int, form_no int,
  module text check (module in ('M1','M2E','M2H','EST1','EST2')),
  question_ids uuid[], created_at,
  status text default 'draft' check (status in ('draft','published')),  -- same on a form's three rows
  published_at timestamptz)   -- set once, identical on the three rows; published forms are frozen
mock_results(id uuid pk, user_id fk, template_id fk, group_id uuid,
  route text, raw_m1 int, raw_m2 int, est_low int, est_high int,
  domain_breakdown jsonb, created_at)
official_scores(id uuid pk, user_id fk, course_id fk, source text, score int, taken_on date)
```

How a mock is stored (MCK-03):
- A mock is one **group**: `attempts.mock_attempt_group` (a uuid) shared by two rows of `kind='mock_module'`:
  `module_no = 1` (form's M1) and `module_no = 2` (the M2E or M2H form of the same `form_no`, picked by the route).
  `mock_form_id` points at the module's `mock_forms` row; `attempt_questions` are the form's `question_ids` in slot order.
- M1 `meta` holds `route` (`M2E`/`M2H`) and `gap_until` (M1 `submitted_at` + `settings.mock_gap_s`), both written when M1 is
  graded. M2 starts at `gap_until` (auto) or at the early-start time.
- Unique indexes: one M1 per `(user_id, mock_form_id)`; one row per `(mock_attempt_group, module_no)`; one `mock_results`
  row per `group_id`. Partial index `attempts_mock_in_progress_idx` serves the cron scan.
- `mock_results` is written once, when M2 is graded: `route`, `raw_m1`, `raw_m2`, `est_low`/`est_high` from
  `private.mock_score`, and `domain_breakdown` = `[{domain, correct, total}]` ordered by domain over both modules.
  `est_low`/`est_high` are **null** when the estimate could not be computed at finish (scale table or margin edited
  mid-run); the mock still finishes and the client shows the scores without a range.
- **RLS hides a mock until it is finished:** for `kind='mock_module'`, the student `select` policies on `attempts` and
  `attempt_answers` (and the skills answer feed) require a `mock_results` row for the group. Before that the route, scores and
  module-1 answers are only reachable through the RPCs, which return nothing of the kind.

### AI, comms, ops
```sql
ai_threads(id uuid pk, user_id fk, question_id fk, attempt_id uuid null, created_at)
ai_messages(id uuid pk, thread_id fk, role text, content text, tokens_in int,
  tokens_out int, created_at)
escalations(id uuid pk, thread_id fk, status text, teacher_reply text,
  live_session_id uuid null, created_at, resolved_at)
live_sessions(id uuid pk, course_id fk, title text, starts_at timestamptz,
  duration_min int, join_url text, recording_asset_id uuid null)
announcements(id uuid pk, course_id fk, title text, body_md text, created_at)
notifications(id uuid pk, user_id fk, kind text, payload jsonb, read_at, created_at)
push_tokens(user_id fk, token text, platform text, primary key(user_id, token))
settings(key text pk, value jsonb, updated_at)   -- pass_mark, cooldown_h, device_limit, rate limits, ...
private.rate_limits(key text, window_start timestamptz, count int,
  primary key(key, window_start))                -- anti-scraping / AI cost caps (16 §5)
private.account_deletions(user_id uuid pk fk profiles cascade, requested_at, scheduled_for)
                                                 -- A5 pending self-service deletions; RPC access only
private.analytics_events(id bigint identity pk, event_uuid uuid unique, user_id fk profiles cascade,
  event text check in (signup, purchase, step_complete, quiz_pass, quiz_fail, mock_complete),
  properties jsonb, occurred_at, sent_at)        -- NFR-18 outbox, filled by triggers, students only
audit_log(id bigserial, actor uuid, action text, entity text, entity_id uuid,
  diff jsonb, created_at)
capture_events(id uuid pk, user_id fk, kind text check in (screenshot, recording, printscreen),
  platform text check in (android, ios, web), route text ≤ 200 chars, created_at)  -- SEC-06
```

## 4. RLS policy matrix

Teacher: **all** on every table (one `for all … is_teacher()` policy), except `audit_log` (select
only; rows are written by `security definer` functions). Grants: `anon` gets select on the catalogue tables
only. `authenticated` and `anon` are **read-only** on `public` (P3.4, 2026-11-25): RLS gates reads, and every write
goes through a `security definer` RPC or an Edge Function (`service_role`). New tables get no write grant by default;
the write policies below stay as defense in depth. Column grants narrow `orders` (select) and `topic_assets` (select),
and `audit_log` is select-only. These column limits apply to the teacher too:
`orders.raw_payload`, `topic_assets` paths and `profiles.role` are read or changed only from the
dashboard or an Edge Function. Agreed in row 3 (docs/15 §1, 2026-10-07).

| Table | Anon | Student |
|-------|------|---------|
| courses, units, topics, subtopics | select published (PAY-01 public catalogue) | same |
| prices | select active, course published | same |
| profiles | — | select own; update own `full_name, phone, country, school, grade, timezone` only |
| devices | — | select own, every column except `device_fingerprint` (column grant; writes: `register-device` EF) |
| topic_assets, video_chapters | — | select metadata if `has_access_topic`; `storage_path` and `video_provider_id` are not granted (URLs via EF) |
| skills, subtopic_skills | — | select all (taxonomy) |
| enrollments | — | select own |
| orders | — | select own, every column except `raw_payload` reviewers — teacher and `assistant` — select all through `can_review_payments()`; writes by RPC only; hidden from students: `reviewed_by`, `refunded_by`) |
| payment_proofs | — | select own (via own order); insert by `submit_payment_proof` RPC only; reviewers select all |
| storage `payment-proofs` bucket (private) | — | student reads their own `{user_id}/{order_id}/` objects and uploads only while the order takes a proof (awaiting payment, or rejected within `order_expiry_hours`); no client update or delete; reviewers read through a signed URL |
| attempts | — | select own; `mock_module` rows only once their group has a `mock_results` row |
| attempt_answers | — | select own, only when the attempt is no longer `in_progress` (rule 1); `mock_module` answers also only once the group has a `mock_results` row |
| topic_progress, video_progress, skill_mastery, skill_mastery_daily, mistake_notebook, mock_results | — | select own |
| official_scores, question_reports | — | select + insert own |
| ai_threads, ai_messages, escalations | — | select own (writes: `ai-tutor` EF, so cost caps hold) |
| live_sessions, announcements | — | select if `has_access(course_id)` |
| notifications | — | select own; update `read_at` only |
| push_tokens | — | select + insert + delete own |
| settings | — | select |
| capture_events | — | **none** for students (written by `log_capture_event`); teacher select policy, no API grant yet (read story later) |
| questions, question_choices, question_courses, question_skills, attempt_questions, question_exposure, mock_templates, mock_forms, coupons, activation_codes, device_changes, audit_log | — | **none** — RPC / EF only |
| private.* | — | **none** (schema not exposed) |

Helpers (in `public`, `security definer`, `stable`, `grant execute … to authenticated` — policies
run as the caller, 16 §1):
- `is_teacher()` — the caller's `profiles.role = 'teacher'`. The `assistant` role does not pass it.
- `can_review_payments()` — true for `teacher` and `assistant`. The assistant gets only the
  payment-request list, approve and reject; nothing else (no refunds, codes, coupons, prices, transfer
  details, content).
- `has_access(course_id)` — the caller has an enrollment with `status = 'active'` and
  `now() < expires_at`. The device check (`x-device-id`, 07 §8) is added by the device story (S1).
- `has_access_topic(topic_id)` — the topic and its course are published, and either `has_access`
  of the course or the topic is `is_free_preview`.

`private.topic_states(user_id, course_id)` derives published topic order and status
from `topic_progress`; it stores no additional state. Its trailing `locked_reason text`
column is null unless locked: `previous_quiz` for enrolled students, `needs_access`
when no enrolment row exists in that course. In preview, completed topics remain
completed, free topics are open and all other unfinished topics are locked, regardless
of position or teacher unlock. `after_title` is null for preview locks. Access entry
points reject expired/inactive enrolments rather than treating them as preview.
Free-topic progress, including `quiz_passed_at`, survives activation unchanged.
Notes Storage additionally checks that an existing enrolment is active; its free
preview branch applies only when no enrolment row exists.

Traps closed by row 3 (from the row 2b review), each with a pgTAP test:
- `profiles.role` cannot be self-updated (no `update` grant on `profiles` at all since P3.4).
- `attempt_answers` is unreadable while the attempt is `in_progress`.
- `orders.raw_payload` is not granted; `mock_forms` has no student access.
- Every `user_id` / `thread_id` FK used by a "select own" policy has an index.

## 5. Indexes (minimum)
- `attempt_answers(question_id)` for class insights
- `attempts(user_id, kind, topic_id)`
- `questions(topic_id, subtopic_id, pool, status, difficulty)`
- `question_exposure(user_id)` — covered by its primary key `(user_id, question_id)`
- `orders(gateway_txn_id)` unique
- `enrollments(user_id, course_id)` unique

## 6. `settings` defaults (seed)

Seeded with `on conflict (key) do nothing`, so a value the teacher has changed is never
overwritten. Defaults come from `13` Q-11 / Q-14 and `07`; the teacher can change them later.

| Key | Default | Source | Used by |
|-----|---------|--------|---------|
| `pass_mark` | 75 | Q-11 | quiz done (07 §2) |
| `homework_size` | 20 | Q-11 | homework draw (07 §3) |
| `practice_min` | 10 | Q-11 | practice done (07 §2) |
| `cooldown_h` | 12 | Q-11 | retry after a failed quiz (`cooldown_active`) |
| `video_done_pct` | 80 | 07 §2 | video done |
| `video_stream_active_s` | 45 | SEC-11, 07 §2 | a stream seen this recently counts as live for the device-switch log; hidden, not in the settings screen |
| `rate_notes_file_per_min` | 20 | SEC-12, 07 §1.1 | `notes_file_grant` calls per user per minute (a limited call is returned as `rate_limited`, not raised, so the count is kept); hidden, not in the settings screen |
| `save_grace_s` | 30 | 07 §1 | `save_answer` after the deadline |
| `ai_daily_cap` | 20 | 07 §6 | AI tutor messages per day |
| `device_limit` | 2 | Q-14 | `register-device` (07 §8) |
| `device_changes_30d` | 2 | Q-14 | `remove_device` |
| `capture_event_rate_limit` | 20 | SEC-06 | `log_capture_event` calls per user per window (hidden, not teacher-editable) |
| `capture_event_rate_window_s` | 60 | SEC-06 | `log_capture_event` window length in seconds |
| `currency_by_country` | `{"EG":"EGP","default":"EGP"}` | PAY-04 | `get_catalogue`, `get_course_page`, `create_order` (07 §7) |
| `device_header_required` | true | 07 §8 | `has_access` and the question paths: a missing `x-device-id` is denied when true; false is the off switch |
| `payment_methods` | `{"instapay":{"ipa":"","receiver_name":""},"wallet":{"number":"","provider":"","receiver_name":""}}` | PAY-02 | receiver details on the checkout screen; teacher edits in the Sales area |
| `order_expiry_hours` | 48 | PAY-02 | `awaiting_payment` → `expired` (a student can also cancel it), and `rejected` → `expired` that long after the rejection (pg_cron `expire-orders`); teacher-editable |
| `proof_retention_days` | 90 | PAY-02 | proof screenshots deleted that long after the decision (pg_cron `purge-payment-proofs`); teacher-editable |
| `proof_purge_batch` | 200 | PAY-02 | screenshots deleted per daily purge run |
| `account_deletion_grace_days` | 7 | A5 | days between `request_account_deletion` and the deletion; published on `/delete-account`, not teacher-editable |
| `rate_account_deletion_per_hour` | 5 | A5 | `request_account_deletion` attempts per user per hour (wrong passwords count) |
| `account_deletion_batch` | 50 | A5 | accounts deleted per hourly run |
| `refund_window_hours` | 24 | PAY-11 | `teacher_refund_order`; teacher-editable |
| `rate_order_per_hour` | 10 | PAY-02 | `create_order` quota per user per hour |
| `rate_proof_per_hour` | 10 | PAY-03 | `submit_payment_proof` quota per user per hour |
| `payment_page_size` | 20 | ADM-08 | `list_payment_requests` and `teacher_list_code_batches` page size |
| `code_batch_max` | 100 | PAY-06 | most codes in one batch (`teacher_generate_activation_codes`); hidden, not in the settings screen |
| `proof_max_mb` | 5 | PAY-03 | `payment-proofs` bucket size limit |

Other tunables (quiz/review/drill sizes and mixes, rate limits, mock blueprints) are seeded by the
story that first reads them.
