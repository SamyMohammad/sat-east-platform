-- LRN-02 topic page redesign: get_topic next_topic, pass_mark, videos[].done, and homework after a pass.
-- From templates/test.sql. Spec: docs/superpowers/specs/2026-12-19-topic-page-redesign-design.md.
begin;
create extension if not exists pgtap with schema extensions;
select plan(34);

create function pg_temp.h(i int) returns uuid language sql immutable set search_path='' as $fn$
  select ('78000000-0000-0000-0000-' || pg_catalog.lpad(i::text,12,'0'))::uuid;
$fn$;
grant execute on function pg_temp.h(int) to authenticated;

select tests.create_supabase_user('tp78_open');
select tests.create_supabase_user('tp78_done');
select tests.create_supabase_user('tp78_lock');
select tests.create_supabase_user('tp78_prev');
select tests.create_supabase_user('tp78_hw');
select tests.create_supabase_user('tp78_nohw');
select tests.create_supabase_user('tp78_vid');
select tests.create_supabase_user('tp78_t');
update public.profiles set role = 'teacher' where id = tests.get_supabase_uid('tp78_t');
update public.settings set value = '2' where key = 'practice_min';

-- Course A (SAT): unit 1 holds topics 1.1 to 1.3, then one unit-less topic labelled "1".
-- Course B (EST): topic 1 is a free preview, topic 2 needs access. tp78_prev is not enrolled anywhere.
insert into public.courses (id, code, title, slug, is_published) values
  (pg_temp.h(1), 'SAT', 'Topic page A', 'tp78-a', true),
  (pg_temp.h(2), 'EST', 'Topic page B', 'tp78-b', true);
insert into public.units (id, course_id, title, sort) values (pg_temp.h(3), pg_temp.h(1), 'Algebra', 1);
insert into public.topics (id, course_id, unit_id, title, slug, sort, is_published, is_free_preview) values
  (pg_temp.h(11), pg_temp.h(1), pg_temp.h(3), 'Topic 1', 'tp78-t1', 1, true, false),
  (pg_temp.h(12), pg_temp.h(1), pg_temp.h(3), 'Topic 2', 'tp78-t2', 2, true, false),
  (pg_temp.h(13), pg_temp.h(1), pg_temp.h(3), 'Topic 3', 'tp78-t3', 3, true, false),
  (pg_temp.h(14), pg_temp.h(1), null,         'Topic 4', 'tp78-t4', 4, true, false),
  (pg_temp.h(21), pg_temp.h(2), null,         'Free topic', 'tp78-b1', 1, true, true),
  (pg_temp.h(22), pg_temp.h(2), null,         'Paid topic', 'tp78-b2', 2, true, false);
insert into public.subtopics (id, topic_id, title) values (pg_temp.h(31), pg_temp.h(11), 'Section');
insert into public.enrollments (user_id, course_id, status, starts_at, expires_at)
select tests.get_supabase_uid(u), pg_temp.h(1), 'active', now(), now() + interval '30 days'
from unnest(array['tp78_open','tp78_done','tp78_lock','tp78_hw','tp78_nohw','tp78_vid']) u;

-- Topic 1 content: a published practice pool (so homework applies), one quiz question, two videos.
insert into public.questions (id, topic_id, subtopic_id, type, difficulty, stem_md, pool, status) values
  (pg_temp.h(41), pg_temp.h(11), pg_temp.h(31), 'mcq', 'E', 'Practice 1', 'practice', 'published'),
  (pg_temp.h(42), pg_temp.h(11), pg_temp.h(31), 'mcq', 'E', 'Practice 2', 'practice', 'published'),
  (pg_temp.h(43), pg_temp.h(11), pg_temp.h(31), 'mcq', 'E', 'Quiz 1', 'quiz', 'published');
insert into public.question_choices (question_id, label, body_md)
select q.id, c, 'Choice ' || c from public.questions q cross join unnest(array['A','B']) c
where q.topic_id = pg_temp.h(11);
insert into private.question_keys (question_id, correct_answer, explanation_md)
select q.id, '{"choice":"B"}'::jsonb, 'Worked solution' from public.questions q where q.topic_id = pg_temp.h(11);
insert into public.topic_assets (id, topic_id, kind, title, sort, duration_s, provider, ready) values
  (pg_temp.h(51), pg_temp.h(11), 'video', 'Video one', 1, 600, 'r2_hls', true),
  (pg_temp.h(52), pg_temp.h(11), 'video', 'Video two', 2, 600, 'r2_hls', true);

-- Progress. open: passed 1.1 (so 1.2 is open). done: passed every topic. lock: nothing.
insert into public.topic_progress (user_id, topic_id, quiz_passed_at, quiz_best_score)
values (tests.get_supabase_uid('tp78_open'), pg_temp.h(11), now(), 90);
insert into public.topic_progress (user_id, topic_id, quiz_passed_at, quiz_best_score)
select tests.get_supabase_uid('tp78_done'), pg_temp.h(10 + i), now(), 90 from generate_series(1, 4) i;
-- hw: passed topic 1 after submitting homework (attempt 61 scored 50%, 2 questions, 1 answered).
insert into public.attempts (id, user_id, kind, course_id, topic_id, status, submitted_at, score_raw, score_total, score_pct)
values (pg_temp.h(61), tests.get_supabase_uid('tp78_hw'), 'homework', pg_temp.h(1), pg_temp.h(11),
  'submitted', now(), 1, 2, 50);
insert into public.attempt_questions (attempt_id, question_id, position) values
  (pg_temp.h(61), pg_temp.h(41), 1), (pg_temp.h(61), pg_temp.h(42), 2);
insert into public.attempt_answers (attempt_id, question_id, answer, is_correct, answered_at)
values (pg_temp.h(61), pg_temp.h(41), '{"value":"B"}', true, now());
insert into public.topic_progress (user_id, topic_id, practice_count, quiz_passed_at, quiz_best_score,
  homework_attempt_id, homework_score, homework_submitted_at)
values (tests.get_supabase_uid('tp78_hw'), pg_temp.h(11), 2, now(), 90, pg_temp.h(61), 50, now());
-- nohw: passed topic 1 without ever submitting homework.
insert into public.topic_progress (user_id, topic_id, practice_count, quiz_passed_at, quiz_best_score)
values (tests.get_supabase_uid('tp78_nohw'), pg_temp.h(11), 2, now(), 90);
-- vid: video progress on video one only; the settings below decide whether it counts as done.
update public.settings set value = '80' where key = 'pass_mark';
update public.settings set value = '80' where key = 'video_done_pct';
insert into public.video_progress (user_id, asset_id, pct, last_position_s)
values (tests.get_supabase_uid('tp78_vid'), pg_temp.h(51), 79, 100);

-- Permissions (3) --------------------------------------------------------------------------------------
select ok(has_function_privilege('authenticated', 'public.get_topic(uuid)', 'execute'),
  'LRN-02: authenticated can execute get_topic');
select ok(not has_function_privilege('anon', 'public.get_topic(uuid)', 'execute'),
  'LRN-02: anon cannot execute get_topic');
select ok(not has_function_privilege('authenticated', 'private.homework_state(uuid,uuid)', 'execute')
  and not has_function_privilege('authenticated', 'private.staff_topic(uuid)', 'execute'),
  'LRN-02: the helpers stay private');

-- Next topic (9) ---------------------------------------------------------------------------------------
select tests.authenticate_as('tp78_open');
select is(public.get_topic(pg_temp.h(11)) -> 'next_topic',
  jsonb_build_object('id', pg_temp.h(12), 'title', 'Topic 2', 'sort_label', '1.2'),
  'LRN-02: an open next topic is returned with its unit label');
select tests.authenticate_as('tp78_done');
select is(public.get_topic(pg_temp.h(12)) ->> 'status', 'completed',
  'LRN-02: premise, topic 1.2 is completed for the finished student');
select is(public.get_topic(pg_temp.h(11)) #>> '{next_topic,id}', pg_temp.h(12)::text,
  'LRN-02: a completed next topic is returned too, so revisiting an old topic keeps the link');
select is(public.get_topic(pg_temp.h(13)) #>> '{next_topic,sort_label}', '1',
  'LRN-02: a unit-less next topic is labelled by its position alone');
select is(public.get_topic(pg_temp.h(14)) -> 'next_topic', 'null'::jsonb,
  'LRN-02: the last topic of the course has no next topic');
select tests.authenticate_as('tp78_lock');
select throws_ok($$ select public.get_topic('78000000-0000-0000-0000-000000000012') $$, 'P0001', 'topic_locked',
  'LRN-02: premise, topic 1.2 is locked for a student who has not passed 1.1');
select is(public.get_topic(pg_temp.h(11)) -> 'next_topic', 'null'::jsonb,
  'LRN-02: a locked next topic is null');
select tests.authenticate_as('tp78_prev');
select throws_ok($$ select public.get_topic('78000000-0000-0000-0000-000000000022') $$, 'P0001', 'not_enrolled',
  'LRN-02: premise, the second topic of course B needs access');
select is(public.get_topic(pg_temp.h(21)) -> 'next_topic', 'null'::jsonb,
  'LRN-02: a next topic that needs access is null');

-- Pass mark and per-video done follow the settings (9) --------------------------------------------------
select tests.authenticate_as('tp78_vid');
select is(public.get_topic(pg_temp.h(11)) ->> 'pass_mark', '80', 'PRC-03: pass_mark follows settings.pass_mark');
select is(public.get_topic(pg_temp.h(11)) #>> '{videos,0,done}', 'false', 'LRN-02: a video below video_done_pct is not done');
select is(public.get_topic(pg_temp.h(11)) #>> '{videos,1,done}', 'false', 'LRN-02: a video with no progress is not done');
select is((select array_agg(k order by k) from jsonb_object_keys(public.get_topic(pg_temp.h(11)) -> 'videos' -> 0) k),
  array['asset_id','done','duration_s','last_position_s','pct','provider','subtopic_title','title'],
  'LRN-02: a student video row carries the done key');
select tests.clear_authentication();
reset role;
update public.video_progress set pct = 80 where user_id = tests.get_supabase_uid('tp78_vid') and asset_id = pg_temp.h(51);
select tests.authenticate_as('tp78_vid');
select is(public.get_topic(pg_temp.h(11)) #>> '{videos,0,done}', 'true', 'LRN-02: a video at video_done_pct is done');
select tests.clear_authentication();
reset role;
update public.video_progress set pct = 100 where user_id = tests.get_supabase_uid('tp78_vid') and asset_id = pg_temp.h(51);
select tests.authenticate_as('tp78_vid');
select is(public.get_topic(pg_temp.h(11)) #>> '{videos,0,done}', 'true', 'LRN-02: a video above video_done_pct is done');
select tests.clear_authentication();
reset role;
update public.video_progress set pct = 85 where user_id = tests.get_supabase_uid('tp78_vid') and asset_id = pg_temp.h(51);
update public.settings set value = '90' where key = 'video_done_pct';
update public.settings set value = '60' where key = 'pass_mark';
select tests.authenticate_as('tp78_vid');
select is(public.get_topic(pg_temp.h(11)) #>> '{videos,0,done}', 'false', 'LRN-02: raising video_done_pct un-does the video');
select is(public.get_topic(pg_temp.h(11)) ->> 'pass_mark', '60', 'PRC-03: a changed pass_mark is returned');
select tests.clear_authentication();
reset role;
update public.settings set value = '85' where key = 'video_done_pct';
select tests.authenticate_as('tp78_vid');
select is(public.get_topic(pg_temp.h(11)) #>> '{videos,0,done}', 'true', 'LRN-02: lowering video_done_pct to the progress makes it done');

-- Homework after a pass (9) ----------------------------------------------------------------------------
select tests.authenticate_as('tp78_hw');
select is(public.get_topic(pg_temp.h(11)) #>> '{homework,state}', 'submitted',
  'PRC-02: submitted homework stays visible after the quiz is passed');
select is(public.get_topic(pg_temp.h(11)) #>> '{homework,attempt_id}', pg_temp.h(61)::text,
  'PRC-02: the passed student gets the homework attempt id');
select is((public.get_topic(pg_temp.h(11)) #>> '{homework,score_pct}')::numeric, 50::numeric,
  'PRC-02: the passed student gets the homework score');
select is((public.get_topic(pg_temp.h(11)) #>> '{homework,total}') || '/' || (public.get_topic(pg_temp.h(11)) #>> '{homework,answered}'),
  '2/1', 'PRC-02: the passed student gets the homework question counts');
select is(public.get_topic(pg_temp.h(11)) #>> '{quiz,state}', 'available',
  'PRC-03: a passed student with submitted homework is not gated by homework');
select ok(public.get_topic(pg_temp.h(11))::text !~ '(Worked solution|correct_answer|explanation)',
  'PRC-03: the payload carries no answer key or explanation');
select lives_ok($$ select public.start_quiz('78000000-0000-0000-0000-000000000011') $$,
  'PRC-03: a passed student with submitted homework can start a retake');
select tests.authenticate_as('tp78_nohw');
select is(public.get_topic(pg_temp.h(11)) #>> '{homework,state}', 'skipped',
  'PRC-02: a passed student who never submitted homework stays skipped');
select is(public.get_topic(pg_temp.h(11)) #>> '{quiz,state}', 'available',
  'PRC-03: a passed student without homework is not gated by it');

-- Staff preview carries the same new keys (4) ----------------------------------------------------------
select tests.authenticate_as('tp78_t');
select is(public.get_topic(pg_temp.h(11)) -> 'next_topic', 'null'::jsonb, 'LRN-02: staff payload has next_topic as null');
select is(public.get_topic(pg_temp.h(11)) ->> 'pass_mark', '60', 'LRN-02: staff payload has pass_mark');
select is(public.get_topic(pg_temp.h(11)) #>> '{videos,0,done}', 'false', 'LRN-02: staff videos are never done');
select is((select array_agg(k order by k) from jsonb_object_keys(public.get_topic(pg_temp.h(11)) -> 'videos' -> 0) k),
  array['asset_id','done','duration_s','last_position_s','pct','provider','subtopic_title','title'],
  'LRN-02: staff video rows have the same keys as the student rows');

select * from finish();
rollback;
