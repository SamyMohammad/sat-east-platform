-- NFR-18: product events are recorded on the server and sent to PostHog by cron
-- (spec 2026-12-16-nfr18-server-analytics-design.md). From templates/test.sql.
begin;
create extension if not exists pgtap with schema extensions;
select plan(33);

select tests.create_supabase_user('an75_s', 'an75_s@example.test');
select tests.create_supabase_user('an75_t', 'an75_t@example.test');
update public.profiles set role = 'teacher' where id = tests.get_supabase_uid('an75_t');

create or replace function pg_temp.events(p_user text)
returns table (event text, properties jsonb) language sql as $$
  select e.event, e.properties from private.analytics_events e
  where e.user_id = tests.get_supabase_uid(p_user) order by e.id;
$$;
create or replace function pg_temp.steps()
returns setof text language sql as $$
  select e.properties ->> 'step' from private.analytics_events e
  where e.user_id = tests.get_supabase_uid('an75_s') and e.event = 'step_complete' order by e.id;
$$;

insert into public.courses (id, code, title, slug, is_published) values
  ('00000000-0000-0000-0000-0000000075c1', 'SAT', 'An75 SAT', 'an75-sat', true);
insert into public.prices (id, course_id, currency, amount_minor, kind) values
  ('00000000-0000-0000-0000-0000000075a1', '00000000-0000-0000-0000-0000000075c1', 'EGP', 100000, 'full');
insert into public.topics (id, course_id, title, slug, is_published) values
  ('00000000-0000-0000-0000-0000000075d1', '00000000-0000-0000-0000-0000000075c1', 'T1', 'an75-t1', true);
insert into public.topic_assets (id, topic_id, kind, title, duration_s, ready) values
  ('00000000-0000-0000-0000-0000000075e1', '00000000-0000-0000-0000-0000000075d1', 'video', 'V1', 600, true),
  ('00000000-0000-0000-0000-0000000075e2', '00000000-0000-0000-0000-0000000075d1', 'video', 'V2', 600, true),
  ('00000000-0000-0000-0000-0000000075e3', '00000000-0000-0000-0000-0000000075d1', 'video', 'Draft', 600, false);

-- Permissions ------------------------------------------------------------------------------------
select ok(not has_function_privilege('authenticated', 'public.service_due_analytics_events()', 'execute')
  and not has_function_privilege('anon', 'public.service_due_analytics_events()', 'execute')
  and has_function_privilege('service_role', 'public.service_due_analytics_events()', 'execute'),
  'NFR-18: only the service role reads the analytics outbox');
select ok(not has_function_privilege('authenticated', 'public.service_mark_analytics_sent(bigint[])', 'execute')
  and not has_function_privilege('anon', 'public.service_mark_analytics_sent(bigint[])', 'execute')
  and has_function_privilege('service_role', 'public.service_mark_analytics_sent(bigint[])', 'execute'),
  'NFR-18: only the service role marks events sent');
select ok(not has_function_privilege('authenticated', 'private.track_event(uuid,text,jsonb)', 'execute')
  and not has_function_privilege('service_role', 'private.track_event(uuid,text,jsonb)', 'execute')
  and not has_function_privilege('authenticated', 'private.request_analytics_flush()', 'execute')
  and not has_function_privilege('service_role', 'private.request_analytics_flush()', 'execute'),
  'NFR-18: the analytics helpers are not callable by API roles');
select ok((select relrowsecurity from pg_class where oid = 'private.analytics_events'::regclass)
  and not has_table_privilege('authenticated', 'private.analytics_events', 'select')
  and not has_table_privilege('service_role', 'private.analytics_events', 'select'),
  'NFR-18: the outbox has RLS and no table grants');

select tests.authenticate_as('an75_s');
select throws_ok($$ select public.service_due_analytics_events() $$, '42501', null,
  'NFR-18: a student cannot read the outbox');
select throws_ok($$ select public.service_mark_analytics_sent(array[1::bigint]) $$, '42501', null,
  'NFR-18: a student cannot mark events sent');
select tests.clear_authentication();
reset role;

-- signup ---------------------------------------------------------------------------------------
select results_eq($$ select event, properties from pg_temp.events('an75_s') $$,
  $$ values ('signup'::text, '{"method": "email"}'::jsonb) $$,
  'NFR-18: a new student records signup with the method only');
select is_empty($$ select 1 from pg_temp.events('an75_t') where event <> 'signup' $$,
  'NFR-18: staff record nothing after their role changes');

-- purchase -------------------------------------------------------------------------------------
insert into public.orders (id, user_id, course_id, price_id, amount_minor, currency, status, payment_method,
                           target_test_date, created_at, expires_at) values
  ('00000000-0000-0000-0000-0000000075b1', tests.get_supabase_uid('an75_s'), '00000000-0000-0000-0000-0000000075c1',
   '00000000-0000-0000-0000-0000000075a1', 90000, 'EGP', 'under_review', 'instapay', current_date + 60,
   now(), now() + interval '2 days');
select is((select count(*)::int from pg_temp.events('an75_s') where event = 'purchase'), 0,
  'NFR-18: an order under review is not a purchase');
update public.orders set status = 'approved', decided_at = now() where id = '00000000-0000-0000-0000-0000000075b1';
select is((select properties from pg_temp.events('an75_s') where event = 'purchase'),
  '{"source": "order", "order_id": "00000000-0000-0000-0000-0000000075b1",
    "course_id": "00000000-0000-0000-0000-0000000075c1", "currency": "EGP", "amount_minor": 90000,
    "method": "instapay", "coupon": false}'::jsonb,
  'NFR-18: approving an order records purchase with ids and amounts only');
update public.orders set status = 'approved' where id = '00000000-0000-0000-0000-0000000075b1';
select is((select count(*)::int from pg_temp.events('an75_s') where event = 'purchase'), 1,
  'NFR-18: an order is a purchase once');

insert into public.activation_codes (id, code, course_id) values
  ('00000000-0000-0000-0000-0000000075f1', 'AN75-CODE', '00000000-0000-0000-0000-0000000075c1');
update public.activation_codes set redeemed_by = tests.get_supabase_uid('an75_s'), redeemed_at = now()
where id = '00000000-0000-0000-0000-0000000075f1';
select is((select properties from pg_temp.events('an75_s') where event = 'purchase' order by properties ->> 'source' limit 1),
  '{"source": "activation_code", "course_id": "00000000-0000-0000-0000-0000000075c1"}'::jsonb,
  'NFR-18: redeeming an activation code records purchase');

-- step_complete --------------------------------------------------------------------------------
insert into public.video_progress (user_id, asset_id, pct) values
  (tests.get_supabase_uid('an75_s'), '00000000-0000-0000-0000-0000000075e1', 90);
select is_empty($$ select * from pg_temp.steps() $$,
  'NFR-18: one of two videos done is not the video step');
insert into public.video_progress (user_id, asset_id, pct) values
  (tests.get_supabase_uid('an75_s'), '00000000-0000-0000-0000-0000000075e2', 50);
update public.video_progress set pct = 85
where user_id = tests.get_supabase_uid('an75_s') and asset_id = '00000000-0000-0000-0000-0000000075e2';
select results_eq($$ select * from pg_temp.steps() $$, $$ values ('video') $$,
  'NFR-18: the last ready video reaching video_done_pct records the video step (drafts ignored)');
update public.video_progress set pct = 100
where user_id = tests.get_supabase_uid('an75_s') and asset_id = '00000000-0000-0000-0000-0000000075e2';
select is((select count(*)::int from pg_temp.steps()), 1, 'NFR-18: watching more does not repeat the video step');
select is((select properties from pg_temp.events('an75_s') where event = 'step_complete'),
  '{"step": "video", "topic_id": "00000000-0000-0000-0000-0000000075d1",
    "course_id": "00000000-0000-0000-0000-0000000075c1"}'::jsonb,
  'NFR-18: step_complete carries step, topic and course ids');

insert into public.topic_progress (user_id, topic_id, notes_opened_at) values
  (tests.get_supabase_uid('an75_s'), '00000000-0000-0000-0000-0000000075d1', now());
select results_eq($$ select * from pg_temp.steps() $$, $$ values ('video'), ('notes') $$,
  'NFR-18: opening the notes records the notes step');
update public.topic_progress set notes_opened_at = now(), practice_count = private.setting_int('practice_min') - 1
where user_id = tests.get_supabase_uid('an75_s');
select is((select count(*)::int from pg_temp.steps()), 2, 'NFR-18: practice below practice_min is not a step; notes once');
update public.topic_progress set practice_count = private.setting_int('practice_min')
where user_id = tests.get_supabase_uid('an75_s');
update public.topic_progress set practice_count = private.setting_int('practice_min') + 3
where user_id = tests.get_supabase_uid('an75_s');
select results_eq($$ select * from pg_temp.steps() $$, $$ values ('video'), ('notes'), ('practice') $$,
  'NFR-18: reaching practice_min records the practice step once');
update public.topic_progress set homework_submitted_at = now(), quiz_passed_at = now()
where user_id = tests.get_supabase_uid('an75_s');
select results_eq($$ select * from pg_temp.steps() $$,
  $$ values ('video'), ('notes'), ('practice'), ('homework'), ('quiz') $$,
  'NFR-18: homework submitted and quiz passed record their steps');

-- quiz_pass / quiz_fail ------------------------------------------------------------------------
insert into public.attempts (id, user_id, kind, course_id, topic_id) values
  ('00000000-0000-0000-0000-000000007501', tests.get_supabase_uid('an75_s'), 'quiz',
   '00000000-0000-0000-0000-0000000075c1', '00000000-0000-0000-0000-0000000075d1'),
  ('00000000-0000-0000-0000-000000007502', tests.get_supabase_uid('an75_s'), 'quiz',
   '00000000-0000-0000-0000-0000000075c1', '00000000-0000-0000-0000-0000000075d1'),
  ('00000000-0000-0000-0000-000000007503', tests.get_supabase_uid('an75_s'), 'homework',
   '00000000-0000-0000-0000-0000000075c1', '00000000-0000-0000-0000-0000000075d1');
update public.attempts set status = 'submitted', score_pct = 50, meta = '{"report": {"passed": false}}'
where id = '00000000-0000-0000-0000-000000007501';
update public.attempts set status = 'submitted', score_pct = 80, meta = '{"report": {"passed": true}}'
where id = '00000000-0000-0000-0000-000000007502';
update public.attempts set status = 'submitted', score_pct = 80, meta = '{"report": {"passed": true}}'
where id = '00000000-0000-0000-0000-000000007503';
select results_eq($$ select event, (properties ->> 'score_pct')::int from pg_temp.events('an75_s')
                     where event like 'quiz_%' $$,
  $$ values ('quiz_fail'::text, 50), ('quiz_pass'::text, 80) $$,
  'NFR-18: each submitted quiz records quiz_pass or quiz_fail from the server verdict');
update public.attempts set meta = meta || '{"x": 1}' where id = '00000000-0000-0000-0000-000000007502';
select is((select count(*)::int from pg_temp.events('an75_s') where event like 'quiz_%'), 2,
  'NFR-18: a quiz result is recorded once; homework attempts are not quiz events');

-- mock_complete --------------------------------------------------------------------------------
insert into public.mock_templates (id, course_id, name, blueprint) values
  ('00000000-0000-0000-0000-0000000075a9', '00000000-0000-0000-0000-0000000075c1', 'M', '{}');
insert into public.mock_results (user_id, template_id, group_id, route, est_low, est_high) values
  (tests.get_supabase_uid('an75_s'), '00000000-0000-0000-0000-0000000075a9',
   '00000000-0000-0000-0000-0000000075aa', 'hard', 650, 700);
select is((select properties from pg_temp.events('an75_s') where event = 'mock_complete'),
  '{"mock_id": "00000000-0000-0000-0000-0000000075a9", "mock_group_id": "00000000-0000-0000-0000-0000000075aa",
    "route": "hard", "est_low": 650, "est_high": 700}'::jsonb,
  'NFR-18: a mock report records mock_complete with the score range');

-- Outbox and sending ---------------------------------------------------------------------------
select is(jsonb_array_length(public.service_due_analytics_events()),
  (select count(*)::int from private.analytics_events where sent_at is null),
  'NFR-18: every unsent event is due');
select ok((select bool_and(e ? 'uuid' and e ? 'distinct_id' and e ? 'timestamp' and not e ? 'email')
           from jsonb_array_elements(public.service_due_analytics_events()) e),
  'NFR-18: due events carry uuid, distinct_id and timestamp, nothing else about the person');
update public.settings set value = '2'::jsonb where key = 'analytics_batch_size';
select is(jsonb_array_length(public.service_due_analytics_events()), 2, 'NFR-18: one batch holds at most analytics_batch_size');
select is(public.service_mark_analytics_sent(
  array(select (e ->> 'id')::bigint from jsonb_array_elements(public.service_due_analytics_events()) e)) ->> 'marked', '2',
  'NFR-18: marking sets sent_at on the batch');
update public.settings set value = '500'::jsonb where key = 'analytics_batch_size';

select is(private.request_analytics_flush(), null::bigint, 'NFR-18: without the vault secrets the job sends nothing');
select vault.create_secret('http://api.example.test/', 'project_url');
select vault.create_secret('an75-cron-secret', 'cron_secret');
select isnt(private.request_analytics_flush(), null::bigint, 'NFR-18: with unsent events the job calls the Edge Function');
select is((select url || ' ' || (headers ->> 'x-cron-secret') from net.http_request_queue order by id desc limit 1),
  'http://api.example.test/functions/v1/api/cron/analytics an75-cron-secret',
  'NFR-18: the job posts to the analytics route with the cron secret');

update private.analytics_events set occurred_at = now() - interval '15 days';
select is(private.request_analytics_flush(), null::bigint, 'NFR-18: nothing is sent once old rows are dropped');
select is((select count(*)::int from private.analytics_events), 0,
  'NFR-18: rows older than analytics_keep_days are dropped, sent or not');

select is((select count(*)::int from cron.job where jobname = 'send-analytics-events' and schedule = '*/10 * * * *'), 1,
  'NFR-18: send-analytics-events runs every 10 minutes');

select * from finish();
rollback;
