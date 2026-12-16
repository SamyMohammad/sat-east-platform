-- NFR-18: product events for PostHog, recorded on the server (owner decision 2026-12-16, spec
-- docs/superpowers/specs/2026-12-16-nfr18-server-analytics-design.md). Built from
-- supabase/templates/table.sql, rpc.sql and setting.sql.
--
-- Triggers on the tables that already hold each fact write one row per event to a private outbox:
-- signup, purchase, step_complete, quiz_pass / quiz_fail, mock_complete. Only students are tracked.
-- Properties carry ids and numbers only (no names, emails, phones or answers). pg_cron asks the
-- `api` Edge Function (POST /api/cron/analytics, x-cron-secret) to send due rows to PostHog's batch
-- API, then the function marks them sent. Vault secrets as for the proof purge: `project_url`,
-- `cron_secret`. Without them, or without the POSTHOG_* function secrets, nothing is sent and rows
-- are dropped after analytics_keep_days.
--
-- Sections: 1 settings | 2 outbox | 3 track helper | 4 triggers | 5 service RPCs | 6 cron.

-- 1. Settings (templates/setting.sql). Not teacher-editable. --------------------------------------
insert into public.settings (key, value) values
  ('analytics_batch_size', '500'::jsonb),
  ('analytics_keep_days', '14'::jsonb)
on conflict (key) do nothing;

-- 2. Outbox (private: only the functions below read or write it) -----------------------------------
create table private.analytics_events (
  id          bigint generated always as identity primary key,
  -- Sent to PostHog as the event uuid, so a resend after a lost response is deduplicated.
  event_uuid  uuid not null default gen_random_uuid() unique,
  user_id     uuid not null references public.profiles (id) on delete cascade,
  event       text not null check (event in
                ('signup', 'purchase', 'step_complete', 'quiz_pass', 'quiz_fail', 'mock_complete')),
  properties  jsonb not null default '{}'::jsonb,
  occurred_at timestamptz not null default now(),
  sent_at     timestamptz
);
create index analytics_events_user_id_idx on private.analytics_events (user_id);
create index analytics_events_unsent_idx on private.analytics_events (id) where sent_at is null;
create index analytics_events_occurred_at_idx on private.analytics_events (occurred_at);
alter table private.analytics_events enable row level security;
revoke all on private.analytics_events from public, anon, authenticated, service_role;
create policy "analytics_events: no direct access"
  on private.analytics_events as restrictive for all
  to public using (false) with check (false);

-- 3. Track helper: students only; a failure here must never fail the student's action ---------------
create or replace function private.track_event(p_user_id uuid, p_event text, p_properties jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_user_id is null
     or not exists (select 1 from public.profiles p where p.id = p_user_id and p.role = 'student') then
    return;
  end if;
  insert into private.analytics_events (user_id, event, properties)
  values (p_user_id, p_event, pg_catalog.jsonb_strip_nulls(coalesce(p_properties, '{}'::jsonb)));
exception when others then
  raise warning 'analytics event % skipped: %', p_event, sqlerrm;
end;
$$;
revoke all on function private.track_event(uuid, text, jsonb) from public, anon, authenticated, service_role;

-- 4. Triggers --------------------------------------------------------------------------------------

-- signup: the profile row is created by private.handle_new_user for every new auth user.
create or replace function private.analytics_on_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_method text;
begin
  select coalesce(nullif(u.raw_app_meta_data ->> 'provider', ''), 'email') into v_method
  from auth.users u where u.id = new.id;
  perform private.track_event(new.id, 'signup', pg_catalog.jsonb_build_object('method', coalesce(v_method, 'email')));
  return null;
end;
$$;
revoke all on function private.analytics_on_profile() from public, anon, authenticated, service_role;
create trigger analytics_signup after insert on public.profiles
  for each row execute function private.analytics_on_profile();

-- purchase (transfer): the teacher or an assistant approves the order (PAY-03).
create or replace function private.analytics_on_order()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.track_event(new.user_id, 'purchase', pg_catalog.jsonb_build_object(
    'source', 'order', 'order_id', new.id, 'course_id', new.course_id,
    'currency', new.currency, 'amount_minor', new.amount_minor,
    'method', new.payment_method, 'coupon', new.coupon_id is not null));
  return null;
end;
$$;
revoke all on function private.analytics_on_order() from public, anon, authenticated, service_role;
create trigger analytics_purchase after update of status on public.orders
  for each row when (new.status = 'approved' and old.status is distinct from 'approved')
  execute function private.analytics_on_order();

-- purchase (activation code): the student redeems a code (PAY-06). The price was paid offline.
create or replace function private.analytics_on_code()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.track_event(new.redeemed_by, 'purchase', pg_catalog.jsonb_build_object(
    'source', 'activation_code', 'course_id', new.course_id));
  return null;
end;
$$;
revoke all on function private.analytics_on_code() from public, anon, authenticated, service_role;
create trigger analytics_code after update of redeemed_at on public.activation_codes
  for each row when (old.redeemed_at is null and new.redeemed_at is not null)
  execute function private.analytics_on_code();

-- step_complete for notes, practice, homework and quiz: the first time topic_progress records it.
create or replace function private.analytics_on_topic_progress()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_course uuid;
  v_min    int := private.setting_int('practice_min');
  v_old    public.topic_progress%rowtype;
  v_step   text;
begin
  if tg_op = 'UPDATE' then
    v_old := old;
  end if;
  select t.course_id into v_course from public.topics t where t.id = new.topic_id;
  foreach v_step in array array['notes', 'practice', 'homework', 'quiz'] loop
    if (v_step = 'notes' and v_old.notes_opened_at is null and new.notes_opened_at is not null)
       or (v_step = 'practice' and coalesce(v_old.practice_count, 0) < v_min and new.practice_count >= v_min)
       or (v_step = 'homework' and v_old.homework_submitted_at is null and new.homework_submitted_at is not null)
       or (v_step = 'quiz' and v_old.quiz_passed_at is null and new.quiz_passed_at is not null) then
      perform private.track_event(new.user_id, 'step_complete', pg_catalog.jsonb_build_object(
        'step', v_step, 'topic_id', new.topic_id, 'course_id', v_course));
    end if;
  end loop;
  return null;
end;
$$;
revoke all on function private.analytics_on_topic_progress() from public, anon, authenticated, service_role;
create trigger analytics_topic_steps after insert or update on public.topic_progress
  for each row execute function private.analytics_on_topic_progress();

-- step_complete for video: the watch that brings the topic's last ready video to video_done_pct.
create or replace function private.analytics_on_video_progress()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_done  int := private.setting_int('video_done_pct');
  v_topic public.topics%rowtype;
begin
  if new.pct < v_done or (tg_op = 'UPDATE' and old.pct >= v_done) then
    return null;
  end if;
  select t.* into v_topic from public.topics t
  join public.topic_assets a on a.topic_id = t.id where a.id = new.asset_id;
  if v_topic.id is null or exists (
    select 1 from public.topic_assets a
    left join public.video_progress p on p.asset_id = a.id and p.user_id = new.user_id
    where a.topic_id = v_topic.id and a.kind = 'video' and a.ready and coalesce(p.pct, 0) < v_done
  ) then
    return null;
  end if;
  perform private.track_event(new.user_id, 'step_complete', pg_catalog.jsonb_build_object(
    'step', 'video', 'topic_id', v_topic.id, 'course_id', v_topic.course_id));
  return null;
end;
$$;
revoke all on function private.analytics_on_video_progress() from public, anon, authenticated, service_role;
create trigger analytics_video_step after insert or update of pct on public.video_progress
  for each row execute function private.analytics_on_video_progress();

-- quiz_pass / quiz_fail: every submitted quiz, from the server's own verdict (meta.report.passed).
create or replace function private.analytics_on_attempt()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_passed boolean := (new.meta -> 'report' ->> 'passed')::boolean;
begin
  if v_passed is null then
    return null;
  end if;
  perform private.track_event(new.user_id, case when v_passed then 'quiz_pass' else 'quiz_fail' end,
    pg_catalog.jsonb_build_object('attempt_id', new.id, 'topic_id', new.topic_id,
      'course_id', new.course_id, 'score_pct', new.score_pct));
  return null;
end;
$$;
revoke all on function private.analytics_on_attempt() from public, anon, authenticated, service_role;
create trigger analytics_quiz after update of status on public.attempts
  for each row when (new.kind = 'quiz' and old.status = 'in_progress' and new.status = 'submitted')
  execute function private.analytics_on_attempt();

-- mock_complete: the mock report row is written when module 2 is submitted.
create or replace function private.analytics_on_mock_result()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.track_event(new.user_id, 'mock_complete', pg_catalog.jsonb_build_object(
    'mock_id', new.template_id, 'mock_group_id', new.group_id, 'route', new.route,
    'est_low', new.est_low, 'est_high', new.est_high));
  return null;
end;
$$;
revoke all on function private.analytics_on_mock_result() from public, anon, authenticated, service_role;
create trigger analytics_mock after insert on public.mock_results
  for each row execute function private.analytics_on_mock_result();

-- 5. Service RPCs (the `api` Edge Function with the service role; never users) --------------------
-- The oldest unsent rows, at most analytics_batch_size, as PostHog batch items.
create or replace function public.service_due_analytics_events()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
           'id', e.id, 'uuid', e.event_uuid, 'event', e.event, 'distinct_id', e.user_id,
           'properties', e.properties, 'timestamp', e.occurred_at) order by e.id), '[]'::jsonb)
  from (select * from private.analytics_events where sent_at is null
        order by id limit greatest(private.setting_int('analytics_batch_size'), 0)) e;
$$;
revoke execute on function public.service_due_analytics_events() from public, anon, authenticated;
grant execute on function public.service_due_analytics_events() to service_role;

create or replace function public.service_mark_analytics_sent(p_ids bigint[])
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_marked int;
begin
  update private.analytics_events set sent_at = pg_catalog.now()
  where id = any(coalesce(p_ids, '{}')) and sent_at is null;
  get diagnostics v_marked = row_count;
  return pg_catalog.jsonb_build_object('ok', true, 'marked', v_marked);
end;
$$;
revoke execute on function public.service_mark_analytics_sent(bigint[]) from public, anon, authenticated;
grant execute on function public.service_mark_analytics_sent(bigint[]) to service_role;

-- 6. Cron (pattern 20261216100000_pay02_proof_purge.sql §6) -----------------------------------------
-- Drops rows older than analytics_keep_days (sent or not), then asks the Edge Function to send when
-- rows are waiting. Returns the pg_net request id, or null when nothing was sent.
create or replace function private.request_analytics_flush()
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_url    text;
  v_secret text;
begin
  delete from private.analytics_events
  where occurred_at < pg_catalog.now() - pg_catalog.make_interval(days => private.setting_int('analytics_keep_days'));
  if not exists (select 1 from private.analytics_events where sent_at is null) then
    return null;
  end if;
  select ds.decrypted_secret into v_url from vault.decrypted_secrets ds where ds.name = 'project_url';
  select ds.decrypted_secret into v_secret from vault.decrypted_secrets ds where ds.name = 'cron_secret';
  if coalesce(v_url, '') = '' or coalesce(v_secret, '') = '' then
    return null;
  end if;
  return net.http_post(
    url := pg_catalog.rtrim(v_url, '/') || '/functions/v1/api/cron/analytics',
    body := '{}'::jsonb,
    headers := pg_catalog.jsonb_build_object('content-type', 'application/json', 'x-cron-secret', v_secret),
    timeout_milliseconds := 30000
  );
end;
$$;
revoke all on function private.request_analytics_flush() from public, anon, authenticated, service_role;

select cron.schedule('send-analytics-events', '*/10 * * * *', 'select private.request_analytics_flush()');
