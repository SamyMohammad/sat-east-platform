-- SEC-12: notes_file_grant and notes_access (stamped notes). From supabase/templates/test.sql.
-- All fixtures roll back. try() runs a statement as the signed-in role and returns 'ok' or the error.
-- supabase/tests/000 commits device_header_required = false for the suite; Phase 1 sets it to true
-- explicitly (inside this rolled-back transaction) for the missing-header cases.
begin;
create extension if not exists pgtap with schema extensions;
select plan(59);

select tests.create_supabase_user('nf_a');   -- enrolled student, one active and one revoked device
select tests.create_supabase_user('nf_o');   -- enrolled in the other course only
select tests.create_supabase_user('nf_p');   -- no enrolment: free-preview student
select tests.create_supabase_user('nf_e');   -- enrolment has expired
select tests.create_supabase_user('nf_t');   -- teacher
update public.profiles set role = 'teacher' where id = tests.get_supabase_uid('nf_t');
update public.profiles set full_name = 'Amy Adams' where id = tests.get_supabase_uid('nf_a');
update public.profiles set full_name = 'Tess Teacher' where id = tests.get_supabase_uid('nf_t');

create function pg_temp.id(i int) returns uuid language sql immutable set search_path = '' as $$
  select ('82000000-0000-0000-0000-' || pg_catalog.lpad(i::text, 12, '0'))::uuid
$$;
create function pg_temp.try(p_sql text) returns text language plpgsql as $$
begin
  execute p_sql;
  return 'ok';
exception when others then
  return sqlerrm;
end;
$$;
create function pg_temp.hdr(p_device text) returns void language sql as $$
  select set_config('request.headers',
    case when p_device is null then '{}' else json_build_object('x-device-id', p_device)::text end, true)
$$;
grant execute on function pg_temp.id(int), pg_temp.try(text), pg_temp.hdr(text) to authenticated;

-- Structure and setting (checked before the fixtures change any setting) ---------------------------
select has_function('public', 'notes_file_grant', array['uuid'], 'SEC-12: notes_file_grant exists');
select has_function('public', 'notes_access', array['uuid'], 'SEC-12: notes_access exists');
select is((select value from public.settings where key = 'rate_notes_file_per_min'), '20'::jsonb,
  'SEC-12: the notes file limit is a setting, 20 per minute');
select ok((select p.prosecdef and p.proconfig = array['search_path=""'] from pg_proc p
  where p.oid = 'public.notes_file_grant(uuid)'::regprocedure),
  'SEC-12: notes_file_grant is security definer with an empty search_path');
select ok((select p.prosecdef and p.proconfig = array['search_path=""'] from pg_proc p
  where p.oid = 'public.notes_access(uuid)'::regprocedure),
  'SEC-12: notes_access is security definer with an empty search_path');
select ok(not has_function_privilege('anon', 'public.notes_file_grant(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.notes_access(uuid)', 'execute'),
  'SEC-12: anon cannot execute either RPC');
select ok(has_function_privilege('authenticated', 'public.notes_file_grant(uuid)', 'execute')
  and has_function_privilege('authenticated', 'public.notes_access(uuid)', 'execute'),
  'SEC-12: authenticated can execute both RPCs');

update public.settings set value = '1000'::jsonb where key = 'rate_notes_file_per_min';
update public.settings set value = 'true'::jsonb where key = 'device_header_required';

-- Course 1: t1 is a free-preview first topic, t2 is paid and locked until t1 is passed.
-- Course 2: t3 is a paid first topic.
insert into public.courses (id, code, title, slug, is_published) values
  (pg_temp.id(1), 'SAT', 'Notes grant one', 'nf-one', true),
  (pg_temp.id(2), 'EST', 'Notes grant two', 'nf-two', true);
insert into public.topics (id, course_id, title, slug, sort, is_published, is_free_preview) values
  (pg_temp.id(11), pg_temp.id(1), 'Free', 'nf-free', 1, true, true),
  (pg_temp.id(12), pg_temp.id(1), 'Paid', 'nf-paid', 2, true, false),
  (pg_temp.id(13), pg_temp.id(2), 'Other', 'nf-other', 1, true, false);
insert into public.topic_assets (id, topic_id, kind, title, storage_path, page_count, ready) values
  (pg_temp.id(41), pg_temp.id(11), 'notes', 'Open notes', pg_temp.id(11) || '/' || pg_temp.id(41) || '.pdf', 1, true),
  (pg_temp.id(42), pg_temp.id(12), 'notes', 'Locked notes', pg_temp.id(12) || '/' || pg_temp.id(42) || '.pdf', 1, true),
  (pg_temp.id(43), pg_temp.id(11), 'notes', 'Unready notes', pg_temp.id(11) || '/' || pg_temp.id(43) || '.pdf', 1, false),
  (pg_temp.id(44), pg_temp.id(13), 'notes', 'Other course notes', pg_temp.id(13) || '/' || pg_temp.id(44) || '.pdf', 1, true);
insert into public.topic_assets (id, topic_id, kind, title, provider, duration_s, ready) values
  (pg_temp.id(45), pg_temp.id(11), 'video', 'A video', 'r2_hls', 10, true);
insert into public.enrollments (user_id, course_id, status, starts_at, expires_at) values
  (tests.get_supabase_uid('nf_a'), pg_temp.id(1), 'active', now() - interval '1 day', now() + interval '30 days'),
  (tests.get_supabase_uid('nf_o'), pg_temp.id(2), 'active', now() - interval '1 day', now() + interval '30 days'),
  (tests.get_supabase_uid('nf_e'), pg_temp.id(1), 'active', now() - interval '2 days', now() - interval '1 day');
insert into public.devices (user_id, device_fingerprint, platform, label, last_seen_at, revoked_at) values
  (tests.get_supabase_uid('nf_a'), 'nf-a-active-0001', 'web', 'A', now(), null),
  (tests.get_supabase_uid('nf_a'), 'nf-a-revoked-0001', 'web', 'A old', now(), now()),
  (tests.get_supabase_uid('nf_o'), 'nf-o-active-0001', 'web', 'O', now(), null),
  (tests.get_supabase_uid('nf_p'), 'nf-p-active-0001', 'web', 'P', now(), null),
  (tests.get_supabase_uid('nf_e'), 'nf-e-active-0001', 'web', 'E', now(), null),
  (tests.get_supabase_uid('nf_t'), 'nf-t-active-0001', 'web', 'T', now(), null);

-- Phase 1: student A, header required (set above) --------------------------------------------------
select tests.authenticate_as('nf_a');
select pg_temp.hdr('nf-a-active-0001');
select is(public.notes_file_grant(pg_temp.id(41)),
  jsonb_build_object('ok', true, 'path', pg_temp.id(11) || '/' || pg_temp.id(41) || '.pdf', 'stamp', true,
    'name', 'Amy Adams',
    'short_id', upper(left(replace(tests.get_supabase_uid('nf_a')::text, '-', ''), 6))),
  'SEC-12: an enrolled student gets path, stamp true, name and the short id');
select is(public.notes_access(pg_temp.id(41)), true, 'SEC-12: notes_access is true for an open ready note');
select is(pg_temp.try('select public.notes_file_grant(pg_temp.id(999))'), 'invalid_input',
  'SEC-12: an unknown asset is invalid_input');
select is(pg_temp.try('select public.notes_file_grant(null)'), 'invalid_input', 'SEC-12: a null asset is invalid_input');
select is(pg_temp.try('select public.notes_file_grant(pg_temp.id(45))'), 'invalid_input',
  'SEC-12: a video asset is invalid_input');
select is(public.notes_access(pg_temp.id(999)), false, 'SEC-12: notes_access is false for an unknown asset');
select is(public.notes_access(null), false, 'SEC-12: notes_access is false for a null asset');
select is(public.notes_access(pg_temp.id(45)), false, 'SEC-12: notes_access is false for a video asset');
select is(pg_temp.try('select public.notes_file_grant(pg_temp.id(42))'), 'forbidden',
  'SEC-12: a locked topic is forbidden');
select is(public.notes_access(pg_temp.id(42)), false, 'SEC-12: notes_access is false for a locked topic');
select is(pg_temp.try('select public.notes_file_grant(pg_temp.id(44))'), 'forbidden',
  'SEC-12: a note of another course is forbidden');
select is(public.notes_access(pg_temp.id(44)), false, 'SEC-12: notes_access is false for another course');
select is(pg_temp.try('select public.notes_file_grant(pg_temp.id(43))'), 'forbidden',
  'SEC-12: an unready note is forbidden, the same answer as a locked one');
select is(public.notes_access(pg_temp.id(43)), false, 'SEC-12: notes_access is false for an unready note');

-- Devices (header required) ----------------------------------------------------------------------
select pg_temp.hdr(null);
select is(pg_temp.try('select public.notes_file_grant(pg_temp.id(41))'), 'device_revoked',
  'SEC-12: no device header, required=true -> device_revoked');
select is(public.notes_access(pg_temp.id(41)), false, 'SEC-12: notes_access is false with no device header');
select pg_temp.hdr('nf-unknown-device-0001');
select is(pg_temp.try('select public.notes_file_grant(pg_temp.id(41))'), 'device_revoked',
  'SEC-12: an unknown device -> device_revoked');
select is(public.notes_access(pg_temp.id(41)), false, 'SEC-12: notes_access is false for an unknown device');
select pg_temp.hdr('nf-a-revoked-0001');
select is(pg_temp.try('select public.notes_file_grant(pg_temp.id(41))'), 'device_revoked',
  'SEC-12: a revoked device -> device_revoked');
select is(public.notes_access(pg_temp.id(41)), false, 'SEC-12: notes_access is false for a revoked device');
select pg_temp.hdr('nf-o-active-0001');
select is(pg_temp.try('select public.notes_file_grant(pg_temp.id(41))'), 'device_revoked',
  'SEC-12: another student''s device -> device_revoked');
select is(public.notes_access(pg_temp.id(41)), false, 'SEC-12: notes_access is false for another student''s device');
select pg_temp.hdr('nf-revoked-and-locked-0001');
select is(pg_temp.try('select public.notes_file_grant(pg_temp.id(42))'), 'device_revoked',
  'SEC-12: the device check comes before the access check');

-- Free preview and other students ------------------------------------------------------------------
select tests.authenticate_as('nf_p');
select pg_temp.hdr('nf-p-active-0001');
select is(public.notes_file_grant(pg_temp.id(41)) ->> 'ok', 'true', 'SEC-12: free preview, active device -> grant');
select is(public.notes_access(pg_temp.id(41)), true, 'SEC-12: free preview, active device -> notes_access true');
select is(pg_temp.try('select public.notes_file_grant(pg_temp.id(42))'), 'forbidden',
  'SEC-12: free preview student, paid topic -> forbidden');
select pg_temp.hdr('nf-unknown-device-0001');
select is(pg_temp.try('select public.notes_file_grant(pg_temp.id(41))'), 'device_revoked',
  'SEC-12: free preview, unknown device -> device_revoked');
select is(public.notes_access(pg_temp.id(41)), false,
  'SEC-12: free preview, unknown device -> notes_access false (device checked explicitly)');
select pg_temp.hdr(null);
select is(pg_temp.try('select public.notes_file_grant(pg_temp.id(41))'), 'device_revoked',
  'SEC-12: free preview, no header, required=true -> device_revoked');
select tests.authenticate_as('nf_o');
select pg_temp.hdr('nf-o-active-0001');
select is(public.notes_file_grant(pg_temp.id(41)) ->> 'ok', 'true',
  'SEC-12: a student enrolled elsewhere can read the free-preview topic');
select is(pg_temp.try('select public.notes_file_grant(pg_temp.id(42))'), 'forbidden',
  'SEC-12: a student enrolled elsewhere cannot read a paid topic of this course');
select tests.authenticate_as('nf_e');
select pg_temp.hdr('nf-e-active-0001');
select is(pg_temp.try('select public.notes_file_grant(pg_temp.id(41))'), 'forbidden',
  'SEC-12: an expired enrolment is forbidden');
select is(public.notes_access(pg_temp.id(41)), false, 'SEC-12: notes_access is false after the enrolment expired');
select tests.clear_authentication();
reset role;

-- Header flag off: a missing header passes, a wrong one still does not -------------------------------
update public.settings set value = 'false'::jsonb where key = 'device_header_required';
select tests.authenticate_as('nf_a');
select pg_temp.hdr(null);
select is(public.notes_file_grant(pg_temp.id(41)) ->> 'ok', 'true',
  'SEC-12: no header, required=false -> grant');
select pg_temp.hdr('nf-unknown-device-0001');
select is(pg_temp.try('select public.notes_file_grant(pg_temp.id(41))'), 'device_revoked',
  'SEC-12: a wrong device is still refused with required=false');
select tests.clear_authentication();
reset role;
update public.settings set value = 'true'::jsonb where key = 'device_header_required';

-- Rate limit: limit 0 refuses the first call, deterministic. A limited call returns, not raises, so
-- its increment stays. The limit check comes before the access check.
update public.settings set value = '0'::jsonb where key = 'rate_notes_file_per_min';
select set_config('test.hits_before', (select coalesce(sum(r.count), 0)::text from private.rate_limits r
  where r.key = 'notes_file_grant:' || tests.get_supabase_uid('nf_a')), true);
select tests.authenticate_as('nf_a');
select pg_temp.hdr('nf-a-active-0001');
select is(public.notes_file_grant(pg_temp.id(41)), '{"ok": false, "error": "rate_limited"}'::jsonb,
  'SEC-12: over the limit the grant returns rate_limited, not raised');
select is(public.notes_file_grant(pg_temp.id(42)), '{"ok": false, "error": "rate_limited"}'::jsonb,
  'SEC-12: the rate limit comes before the access check');
select is(public.notes_access(pg_temp.id(41)), true, 'SEC-12: notes_access has no rate limit');
select tests.clear_authentication();
reset role;
select is((select coalesce(sum(r.count), 0)::int from private.rate_limits r
    where r.key = 'notes_file_grant:' || tests.get_supabase_uid('nf_a')),
  current_setting('test.hits_before')::int + 2,
  'SEC-12: both limited calls kept their counter increment');
select tests.authenticate_as('nf_t');
select pg_temp.hdr('nf-t-active-0001');
select is(public.notes_file_grant(pg_temp.id(41)), '{"ok": false, "error": "rate_limited"}'::jsonb,
  'SEC-12: the limit applies to teachers too, as in video_playback_grant');
select tests.clear_authentication();
reset role;
update public.settings set value = '1000'::jsonb where key = 'rate_notes_file_per_min';

-- Teacher -----------------------------------------------------------------------------------------
select tests.authenticate_as('nf_t');
select pg_temp.hdr('nf-t-active-0001');
select is(public.notes_file_grant(pg_temp.id(41)),
  jsonb_build_object('ok', true, 'path', pg_temp.id(11) || '/' || pg_temp.id(41) || '.pdf', 'stamp', false,
    'name', 'Tess Teacher',
    'short_id', upper(left(replace(tests.get_supabase_uid('nf_t')::text, '-', ''), 6))),
  'SEC-12: a teacher gets stamp false (the original file)');
select is(public.notes_file_grant(pg_temp.id(43)) ->> 'stamp', 'false',
  'SEC-12: a teacher can get a note that is not confirmed yet');
select is(public.notes_file_grant(pg_temp.id(42)) ->> 'ok', 'true', 'SEC-12: a teacher can get a note of a locked topic');
select is(public.notes_file_grant(pg_temp.id(44)) ->> 'ok', 'true', 'SEC-12: a teacher can get a note of any course');
select is(pg_temp.try('select public.notes_file_grant(pg_temp.id(45))'), 'invalid_input',
  'SEC-12: a teacher gets invalid_input for a video asset');
select is(pg_temp.try('select public.notes_file_grant(pg_temp.id(999))'), 'invalid_input',
  'SEC-12: a teacher gets invalid_input for an unknown asset');
select is(public.notes_access(pg_temp.id(43)), true, 'SEC-12: notes_access is true for a teacher, unready note too');
select is(public.notes_access(pg_temp.id(45)), false, 'SEC-12: notes_access is false for a teacher on a video asset');
select pg_temp.hdr(null);
select is(pg_temp.try('select public.notes_file_grant(pg_temp.id(41))'), 'device_revoked',
  'SEC-12: a teacher with no device header, required=true -> device_revoked, as in video_playback_grant');
select is(public.notes_access(pg_temp.id(41)), false, 'SEC-12: notes_access is false for a teacher with no device header');
select tests.clear_authentication();
reset role;

-- Anon -----------------------------------------------------------------------------------------------
set local role anon;
select throws_ok($$ select public.notes_file_grant('82000000-0000-0000-0000-000000000041') $$, '42501', null,
  'SEC-12: anon cannot call notes_file_grant');
select throws_ok($$ select public.notes_access('82000000-0000-0000-0000-000000000041') $$, '42501', null,
  'SEC-12: anon cannot call notes_access');
reset role;

select * from finish();
rollback;
