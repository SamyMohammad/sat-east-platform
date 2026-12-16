# NFR-18 product events from the server (lane C, part 1)

Story: lane C in `docs/STATUS.md`, NFR-18 in `docs/10`. Roadmap: `2026-11-12-pre-beta-roadmap-design.md`
("the NFR-18 list as written, no PII"). Updates ADR-008.

## Decision (owner, 2026-12-16)

The events are recorded **in Postgres** and sent to PostHog by a cron job, not by the app.

Why not the app (ADR-008 as first written):
- A transfer purchase is approved in the teacher's or assistant's app, so the student's app never sees the moment.
- Video, notes and practice completion are decided by the server; the app would have to guess transitions,
  and two devices would send duplicates.
- Web ad blockers drop most requests to PostHog, and the beta is web first.

The client `AnalyticsService` stays (no-op without `POSTHOG_KEY`) for future app-only events.

## Events

Only students are tracked (`profiles.role = 'student'` at the time of the event). Properties are ids and
numbers only. `distinct_id` is the Supabase user id.

| Event | Fires when | Properties |
|-------|-----------|------------|
| `signup` | a profile row is created (every new auth user) | `method` (auth provider, `email`) |
| `purchase` | an order turns `approved`; an activation code is redeemed | `source` (`order` / `activation_code`), `course_id`; orders also `order_id`, `currency`, `amount_minor`, `method`, `coupon` |
| `step_complete` | the first time a topic step is done: last ready video reaches `video_done_pct`; notes opened; `practice_count` reaches `practice_min`; homework submitted; quiz passed | `step`, `topic_id`, `course_id` |
| `quiz_pass` / `quiz_fail` | every submitted quiz attempt, from `meta.report.passed` (the server's verdict) | `attempt_id`, `topic_id`, `course_id`, `score_pct` |
| `mock_complete` | a `mock_results` row is written | `mock_id` (template), `mock_group_id`, `route`, `est_low`, `est_high` |

A refund is not an event in this list; add it when the funnel needs it.

## Design

- **Outbox:** `private.analytics_events` (RLS, deny-all policy, no grants). Triggers on `profiles`, `orders`,
  `activation_codes`, `topic_progress`, `video_progress`, `attempts` and `mock_results` call
  `private.track_event`, which never fails the student's action (a failure only raises a warning).
  No existing RPC is changed.
- **Sending:** pg_cron job `send-analytics-events` every 10 minutes runs `private.request_analytics_flush()`:
  it drops rows older than `analytics_keep_days` (14, sent or not), and while unsent rows exist posts to
  `POST /api/cron/analytics` through pg_net with `x-cron-secret` (Vault `project_url`, `cron_secret`, as the
  proof purge). The route checks the secret in the database, reads up to `analytics_batch_size` (500) rows,
  posts them to PostHog's `/batch/` endpoint and marks them sent; at most 5 batches per call.
- **Retries:** rows are marked only after PostHog accepts the batch. Each row has a fixed `event_uuid`, sent
  as the PostHog event `uuid`, so a resend after a lost response is deduplicated.
- **Secrets:** Edge Function `POSTHOG_KEY` and `POSTHOG_HOST`. Missing → the route returns `{ok:true, sent:0}`
  and reports once per isolate; rows age out after 14 days.
- **Privacy:** `$geoip_disable` is set (the server IP says nothing about the student). Account deletion
  cascades the outbox rows; events already in PostHog carry only the account id (Privacy policy and Play Data
  safety already list PostHog with the account id).

## Tests

- pgTAP `75_nfr18_analytics_events`: permissions, each trigger (and its once-only rule), staff not tracked,
  batch size, mark sent, cron request with and without Vault secrets, retention, schedule.
- Deno `api/analytics_test.ts`: request shape, mark after success, 5-batch cap, cron secret, PostHog error,
  malformed rows, missing secrets.

## Owner setup

`supabase secrets set POSTHOG_KEY=phc_… POSTHOG_HOST=https://eu.i.posthog.com` on staging and prod
(`docs/setup/observability.md` §2, `docs/setup/prod.md` §4). The Vault secrets already exist on both projects.
