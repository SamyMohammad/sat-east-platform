-- AUTH-04: the question paths enforce x-device-id, and students cannot read device_fingerprint.
-- From supabase/templates/test.sql. Covers private.practice_access (get_practice_questions, start_quiz,
-- get_topic), private.mock_session (start_mock, get_mock_session) and get_attempt_review.
-- try() runs a statement as the signed-in role and returns 'ok' or the error message.
begin;
create extension if not exists pgtap with schema extensions;
select plan(44);

select tests.create_supabase_user('dv_a');   -- practice, quiz, topic, review
select tests.create_supabase_user('dv_m');   -- mock
select tests.create_supabase_user('dv_o');   -- owns the "another student's device"

update public.settings set value = '1'::jsonb where key in ('practice_min', 'homework_size', 'quiz_size');
update public.settings set value = '1000'::jsonb
where key in ('rate_start_per_min', 'rate_save_per_min', 'rate_submit_per_min', 'rate_answer_per_min');
update public.settings set value = '0'::jsonb where key = 'mock_unlock_require_all_topics';
update public.settings set value = 'false'::jsonb where key = 'device_header_required';

create function pg_temp.id(i int) returns uuid language sql immutable set search_path = '' as $$
  select ('80000000-0000-0000-0000-' || pg_catalog.lpad(i::text, 12, '0'))::uuid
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
create temp table ctx (k text primary key, v jsonb);
grant all on ctx to authenticated;
grant execute on function pg_temp.id(int), pg_temp.try(text), pg_temp.hdr(text) to authenticated;

-- Course SAT, four topics (t1 holds the practice and quiz questions), mock form 1 on set 1.
insert into public.courses (id, code, title, slug, is_published) values
  (pg_temp.id(1), 'SAT', 'Device Course', 'dv-course', true);
insert into public.topics (id, course_id, title, slug, sort, is_published)
select pg_temp.id(10 + g), pg_temp.id(1), 'Topic ' || g, 'dv-topic-' || g, g, true
from generate_series(1, 4) g;
insert into public.subtopics (id, topic_id, title) values (pg_temp.id(21), pg_temp.id(11), 'Sub');
insert into public.skills (id, code, name, domain) values
  (pg_temp.id(31), 'TEST.DV.ALG', 'Alg', 'Algebra'),
  (pg_temp.id(32), 'TEST.DV.ADV', 'Adv', 'Advanced Math'),
  (pg_temp.id(33), 'TEST.DV.PSD', 'Psda', 'PSDA'),
  (pg_temp.id(34), 'TEST.DV.GEO', 'Geo', 'Geometry & Trig');

-- Two practice questions and one quiz question on t1, twelve mock questions (mcq key B, spr key 1).
insert into public.questions (id, topic_id, subtopic_id, type, difficulty, stem_md, pool, status) values
  (pg_temp.id(41), pg_temp.id(11), pg_temp.id(21), 'mcq', 'E', 'Practice one', 'practice', 'published'),
  (pg_temp.id(42), pg_temp.id(11), pg_temp.id(21), 'mcq', 'M', 'Practice two', 'practice', 'published'),
  (pg_temp.id(43), pg_temp.id(11), pg_temp.id(21), 'mcq', 'E', 'Quiz one', 'quiz', 'published');
insert into public.questions (id, topic_id, subtopic_id, type, difficulty, stem_md, pool, status)
select pg_temp.id(100 + g), pg_temp.id(11), pg_temp.id(21),
       case when g % 4 in (1, 2) then 'mcq' else 'spr' end::public.question_type, 'M', 'Mock ' || g,
       'mock_reserve', 'published'
from generate_series(1, 12) g;
insert into public.question_choices (question_id, label, body_md)
select q.id, l.label, 'Choice ' || l.label
from public.questions q, (values ('A'), ('B'), ('C'), ('D')) l(label)
where q.type = 'mcq' and q.topic_id = pg_temp.id(11);
insert into private.question_keys (question_id, correct_answer, explanation_md)
select q.id, case when q.type = 'mcq' then '{"choice":"B"}'::jsonb
                  else '{"accepted":["1"],"tolerance":0}'::jsonb end, 'Why'
from public.questions q where q.topic_id = pg_temp.id(11);
insert into public.question_skills (question_id, skill_id)
select q.id, pg_temp.id(31 + (row_number() over (order by q.id) - 1)::int % 4)
from public.questions q where q.topic_id = pg_temp.id(11);

insert into public.mock_templates (id, course_id, name, adaptive, blueprint) values
  (pg_temp.id(50), pg_temp.id(1), 'SAT Math', true,
   '{"modules":{"M1":{"time_s":600},"M2E":{"time_s":600},"M2H":{"time_s":600}},"routing":{"threshold_correct_m1":3}}');
insert into public.mock_forms (template_id, set_no, form_no, module, question_ids, status)
select pg_temp.id(50), 1, 1, m.module,
       (select array_agg(pg_temp.id(100 + g) order by g) from generate_series(m.lo, m.lo + 3) g), 'published'
from (values ('M1', 1), ('M2E', 5), ('M2H', 9)) m(module, lo);

insert into public.enrollments (user_id, course_id, status, starts_at, expires_at, mock_set_no)
select tests.get_supabase_uid(u), pg_temp.id(1), 'active', now() - interval '1 day', now() + interval '30 days', 1
from unnest(array['dv_a', 'dv_m']) u;
-- dv_m has passed three topics, which unlocks mock form 1.
insert into public.topic_progress (user_id, topic_id, quiz_passed_at)
select tests.get_supabase_uid('dv_m'), pg_temp.id(10 + g), now() from generate_series(1, 3) g;

-- Devices: dv_a and dv_m each have an active and a revoked install; dv_o has its own active one.
insert into public.devices (user_id, device_fingerprint, platform, label, last_seen_at, revoked_at)
select tests.get_supabase_uid(u), d.fp, 'web', d.fp, now(), d.revoked
from unnest(array['dv_a', 'dv_m']) u,
     (values ('dv-active-device-0001', null::timestamptz), ('dv-revoked-device-0001', now())) d(fp, revoked);
insert into public.devices (user_id, device_fingerprint, platform, label, last_seen_at)
values (tests.get_supabase_uid('dv_o'), 'dv-other-device-00001', 'web', 'Other', now());

-- A submitted quiz attempt for the review check.
insert into public.attempts (id, user_id, kind, course_id, topic_id, status, started_at, time_limit_s)
values (pg_temp.id(91), tests.get_supabase_uid('dv_a'), 'quiz', pg_temp.id(1), pg_temp.id(11),
        'submitted', now() - interval '1 hour', 600);
insert into public.attempt_questions (attempt_id, question_id, position) values
  (pg_temp.id(91), pg_temp.id(43), 1);

-- ===== Phase 1: settings.device_header_required = false ======================================
select tests.authenticate_as('dv_m');
select pg_temp.hdr('dv-unknown-device-0001');
select is(pg_temp.try('select public.start_mock(pg_temp.id(1))'), 'device_revoked', 'AUTH-04: mock_start, unknown device -> device_revoked');
select pg_temp.hdr('dv-other-device-00001');
select is(pg_temp.try('select public.start_mock(pg_temp.id(1))'), 'device_revoked', 'AUTH-04: mock_start, another student''s device -> device_revoked');
select pg_temp.hdr('dv-revoked-device-0001');
select is(pg_temp.try('select public.start_mock(pg_temp.id(1))'), 'device_revoked', 'AUTH-04: mock_start, revoked device -> device_revoked');
select tests.clear_authentication();
reset role;
select is((select count(*)::int from public.attempts where user_id = tests.get_supabase_uid('dv_m') and kind = 'mock_module'), 0,
  'AUTH-04: a refused start_mock leaves no mock attempt behind');
select tests.authenticate_as('dv_m');
select pg_temp.hdr('dv-active-device-0001');
select is(pg_temp.try('select public.start_mock(pg_temp.id(1))'), 'ok', 'AUTH-04: mock_start, active device -> works');
select pg_temp.hdr('dv-active-device-0001');
insert into ctx select 'm1', public.start_mock(pg_temp.id(1));
select pg_temp.hdr('dv-unknown-device-0001');
select is(pg_temp.try('select public.get_mock_session((select (v ->> ''group_id'')::uuid from ctx where k = ''m1''))'), 'device_revoked', 'AUTH-04: mock_session, unknown device -> device_revoked');
select pg_temp.hdr('dv-other-device-00001');
select is(pg_temp.try('select public.get_mock_session((select (v ->> ''group_id'')::uuid from ctx where k = ''m1''))'), 'device_revoked', 'AUTH-04: mock_session, another student''s device -> device_revoked');
select pg_temp.hdr('dv-revoked-device-0001');
select is(pg_temp.try('select public.get_mock_session((select (v ->> ''group_id'')::uuid from ctx where k = ''m1''))'), 'device_revoked', 'AUTH-04: mock_session, revoked device -> device_revoked');
select pg_temp.hdr('dv-active-device-0001');
select is(pg_temp.try('select public.get_mock_session((select (v ->> ''group_id'')::uuid from ctx where k = ''m1''))'), 'ok', 'AUTH-04: mock_session, active device -> works');
select pg_temp.hdr(null);
select is(pg_temp.try('select public.get_mock_session((select (v ->> ''group_id'')::uuid from ctx where k = ''m1''))'), 'ok', 'AUTH-04: mock_session, no header, required=false -> works');
select pg_temp.hdr(null);
select is(pg_temp.try('select public.start_mock(pg_temp.id(1))'), 'ok', 'AUTH-04: mock_start, no header, required=false -> works');
select tests.clear_authentication();
reset role;
select tests.authenticate_as('dv_a');
select pg_temp.hdr('dv-unknown-device-0001');
select is(pg_temp.try('select public.get_practice_questions(pg_temp.id(11))'), 'device_revoked', 'AUTH-04: practice, unknown device -> device_revoked');
select pg_temp.hdr('dv-unknown-device-0001');
select is(pg_temp.try('select public.start_quiz(pg_temp.id(11))'), 'device_revoked', 'AUTH-04: quiz, unknown device -> device_revoked');
select pg_temp.hdr('dv-unknown-device-0001');
select is(pg_temp.try('select public.get_topic(pg_temp.id(11))'), 'device_revoked', 'AUTH-04: topic, unknown device -> device_revoked');
select pg_temp.hdr('dv-unknown-device-0001');
select is(pg_temp.try('select public.get_attempt_review(pg_temp.id(91))'), 'device_revoked', 'AUTH-04: review, unknown device -> device_revoked');
select pg_temp.hdr('dv-other-device-00001');
select is(pg_temp.try('select public.get_practice_questions(pg_temp.id(11))'), 'device_revoked', 'AUTH-04: practice, another student''s device -> device_revoked');
select pg_temp.hdr('dv-other-device-00001');
select is(pg_temp.try('select public.start_quiz(pg_temp.id(11))'), 'device_revoked', 'AUTH-04: quiz, another student''s device -> device_revoked');
select pg_temp.hdr('dv-other-device-00001');
select is(pg_temp.try('select public.get_topic(pg_temp.id(11))'), 'device_revoked', 'AUTH-04: topic, another student''s device -> device_revoked');
select pg_temp.hdr('dv-other-device-00001');
select is(pg_temp.try('select public.get_attempt_review(pg_temp.id(91))'), 'device_revoked', 'AUTH-04: review, another student''s device -> device_revoked');
select pg_temp.hdr('dv-revoked-device-0001');
select is(pg_temp.try('select public.get_practice_questions(pg_temp.id(11))'), 'device_revoked', 'AUTH-04: practice, revoked device -> device_revoked');
select pg_temp.hdr('dv-revoked-device-0001');
select is(pg_temp.try('select public.start_quiz(pg_temp.id(11))'), 'device_revoked', 'AUTH-04: quiz, revoked device -> device_revoked');
select pg_temp.hdr('dv-revoked-device-0001');
select is(pg_temp.try('select public.get_topic(pg_temp.id(11))'), 'device_revoked', 'AUTH-04: topic, revoked device -> device_revoked');
select pg_temp.hdr('dv-revoked-device-0001');
select is(pg_temp.try('select public.get_attempt_review(pg_temp.id(91))'), 'device_revoked', 'AUTH-04: review, revoked device -> device_revoked');
select pg_temp.hdr('dv-active-device-0001');
select is(pg_temp.try('select public.get_practice_questions(pg_temp.id(11))'), 'ok', 'AUTH-04: practice, active device -> works');
select pg_temp.hdr('dv-active-device-0001');
select isnt(pg_temp.try('select public.start_quiz(pg_temp.id(11))'), 'device_revoked', 'AUTH-04: quiz, active device -> passes the device check');
select pg_temp.hdr('dv-active-device-0001');
select is(pg_temp.try('select public.get_topic(pg_temp.id(11))'), 'ok', 'AUTH-04: topic, active device -> works');
select pg_temp.hdr('dv-active-device-0001');
select is(pg_temp.try('select public.get_attempt_review(pg_temp.id(91))'), 'ok', 'AUTH-04: review, active device -> works');
select pg_temp.hdr(null);
select is(pg_temp.try('select public.get_practice_questions(pg_temp.id(11))'), 'ok', 'AUTH-04: practice, no header, required=false -> works');
select pg_temp.hdr(null);
select isnt(pg_temp.try('select public.start_quiz(pg_temp.id(11))'), 'device_revoked', 'AUTH-04: quiz, no header, required=false -> passes the device check');
select pg_temp.hdr(null);
select is(pg_temp.try('select public.get_topic(pg_temp.id(11))'), 'ok', 'AUTH-04: topic, no header, required=false -> works');
select pg_temp.hdr(null);
select is(pg_temp.try('select public.get_attempt_review(pg_temp.id(91))'), 'ok', 'AUTH-04: review, no header, required=false -> works');
select tests.clear_authentication();
reset role;
-- ===== Phase 2: settings.device_header_required = true ======================================
update public.settings set value = 'true'::jsonb where key = 'device_header_required';
select tests.authenticate_as('dv_a');
select pg_temp.hdr(null);
select is(pg_temp.try('select public.get_practice_questions(pg_temp.id(11))'), 'device_revoked', 'AUTH-04: practice, no header, required=true -> device_revoked');
select pg_temp.hdr(null);
select is(pg_temp.try('select public.start_quiz(pg_temp.id(11))'), 'device_revoked', 'AUTH-04: quiz, no header, required=true -> device_revoked');
select pg_temp.hdr(null);
select is(pg_temp.try('select public.get_topic(pg_temp.id(11))'), 'device_revoked', 'AUTH-04: topic, no header, required=true -> device_revoked');
select pg_temp.hdr(null);
select is(pg_temp.try('select public.get_attempt_review(pg_temp.id(91))'), 'device_revoked', 'AUTH-04: review, no header, required=true -> device_revoked');
select pg_temp.hdr('dv-active-device-0001');
select is(pg_temp.try('select public.get_practice_questions(pg_temp.id(11))'), 'ok', 'AUTH-04: practice, active device, required=true -> works');
select tests.clear_authentication();
reset role;
select tests.authenticate_as('dv_m');
select pg_temp.hdr(null);
select is(pg_temp.try('select public.start_mock(pg_temp.id(1))'), 'device_revoked', 'AUTH-04: mock_start, no header, required=true -> device_revoked');
select pg_temp.hdr(null);
select is(pg_temp.try('select public.get_mock_session((select (v ->> ''group_id'')::uuid from ctx where k = ''m1''))'), 'device_revoked', 'AUTH-04: mock_session, no header, required=true -> device_revoked');
select tests.clear_authentication();
reset role;

-- ===== devices columns ====================================================================
select tests.authenticate_as('dv_a');
select throws_ok($$ select device_fingerprint from public.devices $$, '42501', null,
  'AUTH-04: a student cannot select device_fingerprint');
select throws_ok($$ select * from public.devices $$, '42501', null,
  'AUTH-04: select * on devices is refused for a student (it includes the fingerprint)');
select is((select count(*)::int from (select id, label, platform, last_seen_at, revoked_at from public.devices) d), 2,
  'AUTH-04: a student still reads id, label and platform of own devices only');
select ok(not has_column_privilege('authenticated', 'public.devices', 'device_fingerprint', 'select'),
  'AUTH-04: authenticated has no select on device_fingerprint');
select ok(has_column_privilege('authenticated', 'public.devices', 'label', 'select'),
  'AUTH-04: authenticated keeps select on label');
select is(jsonb_array_length(public.list_my_devices('dv-active-device-0001') -> 'devices'), 1,
  'AUTH-04: list_my_devices still works without table access to the fingerprint');
select tests.clear_authentication();
reset role;

select * from finish();
rollback;
