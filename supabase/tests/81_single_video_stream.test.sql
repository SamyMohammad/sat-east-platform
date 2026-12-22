-- SEC-11: one video at a time per account (spec 2026-12-22-single-video-stream-design.md).
-- From supabase/templates/test.sql. All fixtures roll back.
begin;
create extension if not exists pgtap with schema extensions;
select plan(58);

select tests.create_supabase_user('sv81_a');
select tests.create_supabase_user('sv81_w');
select tests.create_supabase_user('sv81_r');
select tests.create_supabase_user('sv81_x');
select tests.create_supabase_user('sv81_t');
update public.profiles set role = 'teacher' where id = tests.get_supabase_uid('sv81_t');
update public.settings set value = 'false' where key = 'device_header_required';
-- Many grants run below; the rate-limit case lowers it again for its own user.
update public.settings set value = '1000' where key = 'rate_video_otp_per_min';

insert into public.courses (id, code, title, slug, is_published) values
  ('81000000-0000-0000-0000-0000000000c1', 'SAT', 'Stream course', 'sv81-course', true);
insert into public.topics (id, course_id, title, slug, sort, is_published, is_free_preview) values
  ('81000000-0000-0000-0000-0000000000d1', '81000000-0000-0000-0000-0000000000c1', 'Paid', 'sv81-paid', 1, true, false),
  ('81000000-0000-0000-0000-0000000000d2', '81000000-0000-0000-0000-0000000000c1', 'Free', 'sv81-free', 2, true, true);
insert into public.topic_assets (id, topic_id, kind, title, duration_s, provider, ready) values
  ('81000000-0000-0000-0000-0000000000e1', '81000000-0000-0000-0000-0000000000d1', 'video', 'One', 100, 'r2_hls', true),
  ('81000000-0000-0000-0000-0000000000e2', '81000000-0000-0000-0000-0000000000d1', 'video', 'Two', 100, 'r2_hls', true),
  ('81000000-0000-0000-0000-0000000000e3', '81000000-0000-0000-0000-0000000000d2', 'video', 'Free one', 100, 'r2_hls', true);
insert into public.enrollments (user_id, course_id, status, starts_at, expires_at)
select tests.get_supabase_uid(n), '81000000-0000-0000-0000-0000000000c1', 'active', now(), now() + interval '1 day'
from unnest(array['sv81_a', 'sv81_w', 'sv81_r']) n;
select set_config('test.a_uid', tests.get_supabase_uid('sv81_a')::text, true);
select set_config('test.w_uid', tests.get_supabase_uid('sv81_w')::text, true);
insert into public.devices (user_id, device_fingerprint) values
  (tests.get_supabase_uid('sv81_w'), 'sv81_dev1'),
  (tests.get_supabase_uid('sv81_w'), 'sv81_dev2');

-- Structure ----------------------------------------------------------------------------------------
select hasnt_function('public', 'video_playback_grant', array['uuid'], 'SEC-11: the one-argument grant is gone, no overload');
select has_function('public', 'video_playback_grant', array['uuid', 'uuid'], 'SEC-11: grant takes an optional session');
select hasnt_function('public', 'save_video_progress', array['uuid', 'integer', 'integer', 'integer'],
  'SEC-11: the four-argument save is gone, no overload');
select has_function('public', 'save_video_progress', array['uuid', 'integer', 'integer', 'integer', 'uuid'],
  'SEC-11: save takes an optional session');
select is((select value from public.settings where key = 'video_stream_active_s'), '45'::jsonb,
  'SEC-11: the active window is a setting, 45 s');
select ok((select c.relrowsecurity from pg_class c where c.oid = 'private.video_streams'::regclass)
  and (select c.relrowsecurity from pg_class c where c.oid = 'private.video_stream_switches'::regclass),
  'SEC-11: both private tables have RLS enabled');

-- Student A: takeover, renew, supersede -------------------------------------------------------------
select tests.authenticate_as('sv81_a');
select set_config('test.g1', public.video_playback_grant('81000000-0000-0000-0000-0000000000e1')::text, true);
select set_config('test.s1', current_setting('test.g1')::jsonb ->> 'session_id', true);
select is(current_setting('test.g1')::jsonb ->> 'ok', 'true', 'SEC-11: a first grant takes the stream');
select matches(current_setting('test.s1'), '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  'SEC-11: the grant returns a session id');
select is(public.video_playback_grant('81000000-0000-0000-0000-0000000000e1', current_setting('test.s1')::uuid)
    ->> 'session_id',
  current_setting('test.s1'), 'SEC-11: renewing the current session keeps it');
select set_config('test.s2', public.video_playback_grant('81000000-0000-0000-0000-0000000000e1') ->> 'session_id', true);
select isnt(current_setting('test.s2'), current_setting('test.s1'), 'SEC-11: a takeover starts a new session');
select is(public.video_playback_grant('81000000-0000-0000-0000-0000000000e1', current_setting('test.s1')::uuid),
  '{"ok": false, "error": "playback_superseded"}'::jsonb, 'SEC-11: renewing the old session is superseded, returned not raised');
select is(public.video_playback_grant('81000000-0000-0000-0000-0000000000e2', current_setting('test.s2')::uuid),
  '{"ok": false, "error": "playback_superseded"}'::jsonb, 'SEC-11: a session cannot be renewed for another video');
select is(public.video_playback_grant('81000000-0000-0000-0000-0000000000e1', gen_random_uuid()),
  '{"ok": false, "error": "playback_superseded"}'::jsonb, 'SEC-11: an unknown session is superseded');
select is(public.video_playback_grant('81000000-0000-0000-0000-0000000000e1', current_setting('test.s2')::uuid)
    ->> 'session_id',
  current_setting('test.s2'), 'SEC-11: failed renewals changed nothing, the current session still renews');

-- Progress: superseded writes nothing, the current session saves -----------------------------------
select throws_ok($$ select public.save_video_progress('81000000-0000-0000-0000-0000000000e1', 0, 10, 10,
  current_setting('test.s1')::uuid) $$, 'P0001', 'playback_superseded', 'SEC-11: a superseded session cannot save progress');
select throws_ok($$ select public.save_video_progress('81000000-0000-0000-0000-0000000000e2', 0, 10, 10,
  current_setting('test.s2')::uuid) $$, 'P0001', 'playback_superseded', 'SEC-11: a session cannot save for another video');
select tests.clear_authentication();
reset role;
select is_empty($$ select 1 from public.video_progress where user_id = tests.get_supabase_uid('sv81_a') $$,
  'SEC-11: superseded saves wrote no progress');
update private.video_streams set last_seen_at = now() - interval '1 hour'
where user_id = tests.get_supabase_uid('sv81_a');
select tests.authenticate_as('sv81_a');
select is(public.save_video_progress('81000000-0000-0000-0000-0000000000e1', 0, 10, 10, current_setting('test.s2')::uuid) ->> 'pct',
  '10', 'SEC-11: the current session saves progress');
select tests.clear_authentication();
reset role;
select ok((select last_seen_at >= now() from private.video_streams where user_id = tests.get_supabase_uid('sv81_a')),
  'SEC-11: a saved heartbeat marks the stream as seen');
update private.video_streams set last_seen_at = now() - interval '1 hour'
where user_id = tests.get_supabase_uid('sv81_a');
select tests.authenticate_as('sv81_a');
select is(public.video_playback_grant('81000000-0000-0000-0000-0000000000e1', current_setting('test.s2')::uuid) ->> 'ok',
  'true', 'SEC-11: renewing again');
select tests.clear_authentication();
reset role;
select ok((select last_seen_at >= now() from private.video_streams where user_id = tests.get_supabase_uid('sv81_a')),
  'SEC-11: a renewal marks the stream as seen');
select tests.authenticate_as('sv81_a');
select is(public.save_video_progress('81000000-0000-0000-0000-0000000000e1', 10, 20, 20) ->> 'pct', '20',
  'SEC-11: a null session still saves (old builds)');
select is((select count(*)::int from public.video_progress), 1, 'SEC-11: the student still sees only own progress');
select tests.clear_authentication();
reset role;
select is((select count(*)::int from private.video_streams where user_id = tests.get_supabase_uid('sv81_a')), 1,
  'SEC-11: one stream row per student after several takeovers');
select is((select session_id::text from private.video_streams where user_id = tests.get_supabase_uid('sv81_a')),
  current_setting('test.s2'), 'SEC-11: the row holds the newest session');
select is((select device_id from private.video_streams where user_id = tests.get_supabase_uid('sv81_a')), null,
  'SEC-11: no device header means a null device');

-- Service check -------------------------------------------------------------------------------------
select ok(not has_function_privilege('anon', 'public.service_video_stream_current(uuid,uuid,uuid)', 'execute'),
  'SEC-11: stream check denied to anon');
select ok(not has_function_privilege('authenticated', 'public.service_video_stream_current(uuid,uuid,uuid)', 'execute'),
  'SEC-11: stream check denied to authenticated');
select ok(has_function_privilege('service_role', 'public.service_video_stream_current(uuid,uuid,uuid)', 'execute'),
  'SEC-11: stream check allowed to service_role');
set local role service_role;
select is(public.service_video_stream_current(current_setting('test.a_uid')::uuid, '81000000-0000-0000-0000-0000000000e1',
  current_setting('test.s2')::uuid), true, 'SEC-11: the current session is current');
select is(public.service_video_stream_current(current_setting('test.a_uid')::uuid, '81000000-0000-0000-0000-0000000000e1',
  current_setting('test.s1')::uuid), false, 'SEC-11: a superseded session is not current');
select is(public.service_video_stream_current(current_setting('test.a_uid')::uuid, '81000000-0000-0000-0000-0000000000e2',
  current_setting('test.s2')::uuid), false, 'SEC-11: another video is not current');
select is(public.service_video_stream_current(current_setting('test.w_uid')::uuid, '81000000-0000-0000-0000-0000000000e1',
  current_setting('test.s2')::uuid), false, 'SEC-11: another user is not current, never null');
reset role;

-- Clients cannot read the private tables ------------------------------------------------------------
select tests.authenticate_as('sv81_a');
select throws_ok($$ select * from private.video_streams $$, '42501', null, 'SEC-11: a student cannot read video_streams');
select throws_ok($$ select * from private.video_stream_switches $$, '42501', null,
  'SEC-11: a student cannot read video_stream_switches');
select throws_ok($$ select public.service_video_stream_current(auth.uid(), gen_random_uuid(), gen_random_uuid()) $$, '42501', null,
  'SEC-11: a student cannot call the stream check');
select tests.clear_authentication();
reset role;
select ok(not has_table_privilege('authenticated', 'private.video_streams', 'select,insert,update,delete')
  and not has_table_privilege('anon', 'private.video_streams', 'select,insert,update,delete')
  and not has_table_privilege('authenticated', 'private.video_stream_switches', 'select,insert,update,delete')
  and not has_table_privilege('anon', 'private.video_stream_switches', 'select,insert,update,delete'),
  'SEC-11: API roles hold no table privileges');

-- Switch log -----------------------------------------------------------------------------------------
select tests.authenticate_as('sv81_w');
select set_config('request.headers', '{"x-device-id":"sv81_dev1"}', true);
select set_config('test.w1', public.video_playback_grant('81000000-0000-0000-0000-0000000000e1') ->> 'session_id', true);
select tests.clear_authentication();
reset role;
select is((select device_id from private.video_streams where user_id = tests.get_supabase_uid('sv81_w')),
  (select id from public.devices where device_fingerprint = 'sv81_dev1'), 'SEC-11: the row records the caller device');
select is((select count(*)::int from private.video_stream_switches), 0, 'SEC-11: a first stream logs no switch');
select tests.authenticate_as('sv81_w');
select set_config('request.headers', '{"x-device-id":"sv81_dev2"}', true);
select set_config('test.w2', public.video_playback_grant('81000000-0000-0000-0000-0000000000e1') ->> 'session_id', true);
select tests.clear_authentication();
reset role;
select is((select array_agg(from_device_id::text || '>' || to_device_id::text)
           from private.video_stream_switches where user_id = tests.get_supabase_uid('sv81_w')),
  array[(select id::text from public.devices where device_fingerprint = 'sv81_dev1') || '>'
        || (select id::text from public.devices where device_fingerprint = 'sv81_dev2')],
  'SEC-11: a different device taking a live stream is logged');
select tests.authenticate_as('sv81_w');
select set_config('request.headers', '{"x-device-id":"sv81_dev2"}', true);
select set_config('test.w3', public.video_playback_grant('81000000-0000-0000-0000-0000000000e1') ->> 'session_id', true);
select tests.clear_authentication();
reset role;
select is((select count(*)::int from private.video_stream_switches where user_id = tests.get_supabase_uid('sv81_w')), 1,
  'SEC-11: the same device taking over again logs nothing');
update private.video_streams set last_seen_at = now() - interval '100 seconds'
where user_id = tests.get_supabase_uid('sv81_w');
select tests.authenticate_as('sv81_w');
select set_config('request.headers', '{"x-device-id":"sv81_dev1"}', true);
select set_config('test.w4', public.video_playback_grant('81000000-0000-0000-0000-0000000000e1') ->> 'session_id', true);
select tests.clear_authentication();
reset role;
select is((select count(*)::int from private.video_stream_switches where user_id = tests.get_supabase_uid('sv81_w')), 1,
  'SEC-11: a stream not seen for over 45 s logs no switch');
select tests.authenticate_as('sv81_w');
select set_config('request.headers', '{}', true);
select set_config('test.w5', public.video_playback_grant('81000000-0000-0000-0000-0000000000e1') ->> 'session_id', true);
select set_config('request.headers', '{"x-device-id":"sv81_dev2"}', true);
select set_config('test.w6', public.video_playback_grant('81000000-0000-0000-0000-0000000000e1') ->> 'session_id', true);
select set_config('request.headers', '{}', true);
select tests.clear_authentication();
reset role;
select is((select count(*)::int from private.video_stream_switches where user_id = tests.get_supabase_uid('sv81_w')), 1,
  'SEC-11: a null device on either side logs nothing');
select is((select count(*)::int from private.video_streams where user_id = tests.get_supabase_uid('sv81_w')), 1,
  'SEC-11: still one stream row for the student');

-- Rate limit ------------------------------------------------------------------------------------------
update public.settings set value = '1' where key = 'rate_video_otp_per_min';
select tests.authenticate_as('sv81_r');
select set_config('test.r1', public.video_playback_grant('81000000-0000-0000-0000-0000000000e1') ->> 'session_id', true);
select is(public.video_playback_grant('81000000-0000-0000-0000-0000000000e2'),
  '{"ok": false, "error": "rate_limited"}'::jsonb, 'SEC-11: a rate-limited grant is refused');
select is(public.video_playback_grant('81000000-0000-0000-0000-0000000000e1', current_setting('test.r1')::uuid),
  '{"ok": false, "error": "rate_limited"}'::jsonb, 'SEC-11: a rate-limited renewal says rate_limited, not superseded');
select tests.clear_authentication();
reset role;
select is((select session_id::text || ':' || asset_id::text from private.video_streams
           where user_id = tests.get_supabase_uid('sv81_r')),
  current_setting('test.r1') || ':81000000-0000-0000-0000-0000000000e1',
  'SEC-11: a rate-limited grant does not take the stream');
update public.settings set value = '1000' where key = 'rate_video_otp_per_min';

-- Teachers are exempt ---------------------------------------------------------------------------------
select tests.authenticate_as('sv81_t');
select is(public.video_playback_grant('81000000-0000-0000-0000-0000000000e1') -> 'session_id', 'null'::jsonb,
  'SEC-11: a teacher grant carries no session');
select is(public.video_playback_grant('81000000-0000-0000-0000-0000000000e1', gen_random_uuid()) ->> 'ok', 'true',
  'SEC-11: a teacher is never superseded');
select is(public.save_video_progress('81000000-0000-0000-0000-0000000000e1', 0, 10, 10, gen_random_uuid()),
  '{"pct": 0, "done": false}'::jsonb, 'SEC-11: a teacher save with a session records nothing and is not refused');
select tests.clear_authentication();
reset role;
select is((select count(*)::int from private.video_streams where user_id = tests.get_supabase_uid('sv81_t')), 0,
  'SEC-11: a teacher writes no stream row');

-- Free preview and account deletion --------------------------------------------------------------------
select tests.authenticate_as('sv81_x');
select is(public.video_playback_grant('81000000-0000-0000-0000-0000000000e3') ->> 'ok', 'true',
  'SEC-11: a free preview grant also takes the stream');
select tests.clear_authentication();
reset role;
select is((select count(*)::int from private.video_streams where user_id = tests.get_supabase_uid('sv81_x')), 1,
  'SEC-11: the preview stream is recorded');
delete from public.devices where user_id = current_setting('test.w_uid')::uuid;
select is((select count(*)::int from private.video_streams where user_id = current_setting('test.w_uid')::uuid
           and device_id is null), 1, 'SEC-11: deleting a device keeps the stream, device set to null');
select is((select count(*)::int from private.video_stream_switches where user_id = current_setting('test.w_uid')::uuid
           and from_device_id is null and to_device_id is null), 1,
  'SEC-11: deleting the devices keeps the switch row, devices set to null');
delete from public.topic_assets where id = '81000000-0000-0000-0000-0000000000e3';
select is((select count(*)::int from private.video_streams where asset_id = '81000000-0000-0000-0000-0000000000e3'), 0,
  'SEC-11: deleting a video deletes its streams');
delete from public.profiles where id = current_setting('test.w_uid')::uuid;
select is((select count(*)::int from private.video_streams where user_id = current_setting('test.w_uid')::uuid), 0,
  'SEC-11: deleting the account deletes its stream');
select is((select count(*)::int from private.video_stream_switches where user_id = current_setting('test.w_uid')::uuid), 0,
  'SEC-11: deleting the account deletes its switch log');

select * from finish();
rollback;
