-- T-02 / CRS-02: teacher_get_course_tree readiness counts. From supabase/templates/test.sql.
begin;
create extension if not exists pgtap with schema extensions;
select plan(17);

select tests.create_supabase_user('rdy_student');
select tests.create_supabase_user('rdy_teacher');
update public.profiles set role = 'teacher'
where id = tests.get_supabase_uid('rdy_teacher');

insert into public.courses (id, code, title, slug, sort) values
  ('00000000-0000-0000-0000-0000000077c1', 'SAT', 'Readiness course', 'readiness-course', 1);

-- Build the tree through the real RPCs so slugs and sorts are valid.
select tests.authenticate_as('rdy_teacher');
select set_config('test.ru1', public.teacher_upsert_unit(null,
  '00000000-0000-0000-0000-0000000077c1', 'Unit') ->> 'id', true);
select set_config('test.ra', public.teacher_upsert_topic(null,
  current_setting('test.ru1')::uuid, 'Topic A') ->> 'id', true);
select set_config('test.rb', public.teacher_upsert_topic(null,
  current_setting('test.ru1')::uuid, 'Topic B') ->> 'id', true);
select set_config('test.rc', public.teacher_upsert_topic(null,
  current_setting('test.ru1')::uuid, 'Topic C empty') ->> 'id', true);
select set_config('test.rs', public.teacher_upsert_subtopic(null,
  current_setting('test.ra')::uuid, 'Sub') ->> 'id', true);
select set_config('test.rbs', public.teacher_upsert_subtopic(null,
  current_setting('test.rb')::uuid, 'Sub B') ->> 'id', true);
select tests.clear_authentication();
reset role;

-- Topic A: 2 ready videos (+1 not ready), 1 ready notes (+1 not ready),
-- 3 published practice, 2 published quiz. Excluded: draft, approved, retired
-- questions, plus topic B rows.
insert into public.topic_assets (topic_id, kind, title, ready) values
  (current_setting('test.ra')::uuid, 'video', 'V1', true),
  (current_setting('test.ra')::uuid, 'video', 'V2', true),
  (current_setting('test.ra')::uuid, 'video', 'V3 pending', false),
  (current_setting('test.ra')::uuid, 'notes', 'N1', true),
  (current_setting('test.ra')::uuid, 'notes', 'N2 pending', false),
  (current_setting('test.rb')::uuid, 'video', 'B video', true),
  (current_setting('test.rb')::uuid, 'notes', 'B notes', true);
insert into public.questions (topic_id, subtopic_id, type, difficulty, stem_md, pool, status)
select current_setting('test.ra')::uuid, current_setting('test.rs')::uuid,
  'spr', 'E', 'q' || n, pool::public.question_pool, status::public.question_status
from (values
  (1, 'practice', 'published'), (2, 'practice', 'published'), (3, 'practice', 'published'),
  (4, 'practice', 'draft'), (5, 'practice', 'approved'), (6, 'practice', 'retired'),
  (7, 'quiz', 'published'), (8, 'quiz', 'published'),
  (9, 'quiz', 'draft'), (10, 'quiz', 'approved')
) v(n, pool, status);
insert into public.questions (topic_id, subtopic_id, type, difficulty, stem_md, pool, status)
select current_setting('test.rb')::uuid, current_setting('test.rbs')::uuid, 'spr', 'E', 'b' || n, pool::public.question_pool, 'published'
from (values (1, 'practice'), (2, 'practice'), (3, 'quiz')) v(n, pool);

select tests.authenticate_as('rdy_teacher');
select set_config('test.rtree', public.teacher_get_course_tree(
  '00000000-0000-0000-0000-0000000077c1')::text, true);

select is(jsonb_path_query_first(current_setting('test.rtree')::jsonb,
  '$.units[*].topics[*] ? (@.id == $id).readiness',
  jsonb_build_object('id', current_setting('test.ra')))
  - 'practice_min' - 'homework_size' - 'quiz_size',
  '{"videos":2,"notes":1,"practice":3,"quiz":2}'::jsonb,
  'CRS-02: topic A counts only ready assets and published questions of the right pool');
select is(jsonb_path_query_first(current_setting('test.rtree')::jsonb,
  '$.units[*].topics[*] ? (@.id == $id).readiness',
  jsonb_build_object('id', current_setting('test.rb')))
  - 'practice_min' - 'homework_size' - 'quiz_size',
  '{"videos":1,"notes":1,"practice":2,"quiz":1}'::jsonb,
  'CRS-02: topic B counts are not mixed with topic A');
select is(jsonb_path_query_first(current_setting('test.rtree')::jsonb,
  '$.units[*].topics[*] ? (@.id == $id).readiness',
  jsonb_build_object('id', current_setting('test.rc')))
  - 'practice_min' - 'homework_size' - 'quiz_size',
  '{"videos":0,"notes":0,"practice":0,"quiz":0}'::jsonb,
  'CRS-02: an empty topic gives zeros, not nulls');
select is(jsonb_path_query_first(current_setting('test.rtree')::jsonb,
  '$.units[*].topics[*] ? (@.id == $id).readiness.practice_min',
  jsonb_build_object('id', current_setting('test.ra'))),
  to_jsonb((select value::int from public.settings where key = 'practice_min')),
  'CRS-02: practice_min equals settings');
select is(jsonb_path_query_first(current_setting('test.rtree')::jsonb,
  '$.units[*].topics[*] ? (@.id == $id).readiness.homework_size',
  jsonb_build_object('id', current_setting('test.ra'))),
  to_jsonb((select value::int from public.settings where key = 'homework_size')),
  'CRS-02: homework_size equals settings');
select is(jsonb_path_query_first(current_setting('test.rtree')::jsonb,
  '$.units[*].topics[*] ? (@.id == $id).readiness.quiz_size',
  jsonb_build_object('id', current_setting('test.ra'))),
  to_jsonb((select value::int from public.settings where key = 'quiz_size')),
  'CRS-02: quiz_size equals settings');
select is((select count(*)::int from jsonb_path_query(current_setting('test.rtree')::jsonb,
  '$.units[*].topics[*].readiness')), 3,
  'CRS-02: every topic carries a readiness object');
select is((select count(*)::int from jsonb_object_keys(jsonb_path_query_first(
  current_setting('test.rtree')::jsonb, '$.units[0].topics[0].readiness'))), 7,
  'CRS-02: readiness has exactly the seven agreed keys');

-- Existing tree fields are untouched.
select is(current_setting('test.rtree')::jsonb #>> '{units,0,topics,0,title}', 'Topic A',
  'CRS-02: existing tree fields are still returned');
select is(current_setting('test.rtree')::jsonb #> '{units,0,topics,0,subtopic_count}', '1'::jsonb,
  'CRS-02: subtopic_count is unchanged');

-- Thresholds follow settings changes.
select tests.clear_authentication();
reset role;
update public.settings set value = '4' where key = 'practice_min';
update public.settings set value = '6' where key = 'homework_size';
update public.settings set value = '5' where key = 'quiz_size';
select tests.authenticate_as('rdy_teacher');
select is(jsonb_path_query_first(public.teacher_get_course_tree(
    '00000000-0000-0000-0000-0000000077c1'),
  '$.units[*].topics[*] ? (@.id == $id).readiness',
  jsonb_build_object('id', current_setting('test.ra'))) -> 'practice_min',
  '4'::jsonb, 'CRS-02: practice_min follows a settings change');
select is(jsonb_path_query_first(public.teacher_get_course_tree(
    '00000000-0000-0000-0000-0000000077c1'),
  '$.units[*].topics[*] ? (@.id == $id).readiness',
  jsonb_build_object('id', current_setting('test.ra'))) -> 'homework_size',
  '6'::jsonb, 'CRS-02: homework_size follows a settings change');
select is(jsonb_path_query_first(public.teacher_get_course_tree(
    '00000000-0000-0000-0000-0000000077c1'),
  '$.units[*].topics[*] ? (@.id == $id).readiness',
  jsonb_build_object('id', current_setting('test.ra'))) -> 'quiz_size',
  '5'::jsonb, 'CRS-02: quiz_size follows a settings change');

-- Publishing state does not change the counts (drafts are counted for the teacher).
select is(jsonb_path_query_first(public.teacher_get_course_tree(
    '00000000-0000-0000-0000-0000000077c1'),
  '$.units[*].topics[*] ? (@.id == $id).is_published',
  jsonb_build_object('id', current_setting('test.ra'))),
  'false'::jsonb, 'CRS-02: the seeded topic is a draft and still reports readiness');

-- Errors.
select throws_ok($$ select public.teacher_get_course_tree(null) $$,
  'P0001', 'invalid_input', 'CRS-02: null course is invalid_input');
select tests.clear_authentication();
select tests.authenticate_as('rdy_student');
select throws_ok($$ select public.teacher_get_course_tree('00000000-0000-0000-0000-0000000077c1') $$,
  'P0001', 'forbidden', 'CRS-02: student gets forbidden');
select tests.clear_authentication();
set local role anon;
select throws_ok($$ select public.teacher_get_course_tree('00000000-0000-0000-0000-0000000077c1') $$,
  '42501', null, 'CRS-02: anon has no execute grant');
reset role;

select * from finish();
rollback;
