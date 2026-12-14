-- ANL-01: get_my_skills keeps the mock bank out of the totals and does not leak module 1.
-- From templates/test.sql, fixture style of 46_get_my_skills.test.sql.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

select tests.create_supabase_user('sk68_a');

create function pg_temp.id(p_n int) returns uuid language sql immutable as $$
  select ('00000000-0000-0000-0000-0000000068' || lpad(p_n::text, 2, '0'))::uuid
$$;
-- ids: course 1, unit 3, topics 5-6, subtopics 15-16, skills 21-22, questions 31-36, template 41,
-- practice attempt 51, mock attempts 61-62, mock group 71
insert into public.courses (id, code, title, slug, is_published, sort)
values (pg_temp.id(1), 'SAT', 'Skills mock pool', 'skills-mock-pool', true, 1);
insert into public.units (id, course_id, title, sort) values (pg_temp.id(3), pg_temp.id(1), 'Unit', 1);
insert into public.topics (id, course_id, unit_id, title, slug, sort, is_published, is_free_preview) values
  (pg_temp.id(5), pg_temp.id(1), pg_temp.id(3), 'Topic one', 'skills-mock-t1', 1, true, false),
  (pg_temp.id(6), pg_temp.id(1), pg_temp.id(3), 'Mock only topic', 'skills-mock-t2', 2, true, false);
insert into public.subtopics (id, topic_id, title) values
  (pg_temp.id(15), pg_temp.id(5), 'S1'), (pg_temp.id(16), pg_temp.id(6), 'S2');
insert into public.skills (id, code, name, domain) values
  (pg_temp.id(21), 'T68-1', 'Shared skill', 'Algebra'),
  (pg_temp.id(22), 'T68-2', 'Mock only skill', 'Data');
-- Topic 1: Q31 and Q32 practice, Q33 quiz, Q34 and Q35 mock_reserve. Topic 2: Q36 mock_reserve only.
insert into public.questions (id, topic_id, subtopic_id, type, difficulty, stem_md, pool, status)
select pg_temp.id(v.n), pg_temp.id(v.t), pg_temp.id(v.t + 10), 'mcq', 'M', 'Q' || v.n,
       v.pool::public.question_pool, 'published'
from (values
  (31, 5, 'practice'), (32, 5, 'practice'), (33, 5, 'quiz'),
  (34, 5, 'mock_reserve'), (35, 5, 'mock_reserve'), (36, 6, 'mock_reserve')
) v(n, t, pool);
insert into public.question_skills (question_id, skill_id) values
  (pg_temp.id(31), pg_temp.id(21)), (pg_temp.id(32), pg_temp.id(21)), (pg_temp.id(33), pg_temp.id(21)),
  (pg_temp.id(34), pg_temp.id(21)), (pg_temp.id(35), pg_temp.id(21)), (pg_temp.id(36), pg_temp.id(22));
insert into private.question_keys (question_id, correct_answer, explanation_md)
select q.id, '{"choice":"B"}', 'Private explanation' from public.questions q
where q.topic_id in (pg_temp.id(5), pg_temp.id(6));

insert into public.enrollments (user_id, course_id, status, starts_at, expires_at)
values (tests.get_supabase_uid('sk68_a'), pg_temp.id(1), 'active', now() - interval '1 day', now() + interval '30 days');
insert into public.skill_mastery (user_id, skill_id, mastery, attempts, correct) values
  (tests.get_supabase_uid('sk68_a'), pg_temp.id(21), 60, 6, 4),
  (tests.get_supabase_uid('sk68_a'), pg_temp.id(22), 50, 3, 1);

insert into public.mock_templates (id, course_id, name, adaptive, blueprint)
values (pg_temp.id(41), pg_temp.id(1), 'Mock', true, '{}');

-- Answers inserted without the mastery triggers (mastery above is set by hand).
alter table public.attempt_answers disable trigger attempt_answers_mastery;
insert into public.attempts (id, user_id, kind, course_id, topic_id, status, time_limit_s) values
  (pg_temp.id(51), tests.get_supabase_uid('sk68_a'), 'practice', pg_temp.id(1), pg_temp.id(5), 'submitted', null);
insert into public.attempts (id, user_id, kind, course_id, mock_attempt_group, module_no, status, submitted_at) values
  (pg_temp.id(61), tests.get_supabase_uid('sk68_a'), 'mock_module', pg_temp.id(1), pg_temp.id(71), 1, 'submitted', now()),
  (pg_temp.id(62), tests.get_supabase_uid('sk68_a'), 'mock_module', pg_temp.id(1), pg_temp.id(71), 2, 'submitted', now());
insert into public.attempt_questions (attempt_id, question_id, position) values
  (pg_temp.id(51), pg_temp.id(31), 1), (pg_temp.id(51), pg_temp.id(32), 2),
  (pg_temp.id(61), pg_temp.id(34), 1), (pg_temp.id(61), pg_temp.id(35), 2),
  (pg_temp.id(62), pg_temp.id(36), 1);
insert into public.attempt_answers (attempt_id, question_id, answer, is_correct, time_ms, answered_at) values
  (pg_temp.id(51), pg_temp.id(31), '{"tries":["B"]}', true,  1000, now()),
  (pg_temp.id(51), pg_temp.id(32), '{"tries":["A"]}', false, 1000, now()),
  (pg_temp.id(61), pg_temp.id(34), '{"value":"B"}',   true,  1000, now()),
  (pg_temp.id(61), pg_temp.id(35), '{"value":"A"}',   false, 1000, now()),
  (pg_temp.id(62), pg_temp.id(36), '{"value":"B"}',   true,  1000, now());
alter table public.attempt_answers enable trigger attempt_answers_mastery;

create temp table ctx (k text primary key, v jsonb);
grant select, insert on ctx to authenticated;
grant execute on function pg_temp.id(int) to authenticated;

-- ===== The mock is submitted but its group has no mock_results row yet ==========================
select tests.authenticate_as('sk68_a');
insert into ctx select 'before', public.get_my_skills(pg_temp.id(1));
reset role;

select is((select (v -> 'summary' ->> 'total')::int from ctx where k = 'before'), 3,
  'ANL-01: summary.total does not count mock_reserve questions');
select is((select (v -> 'summary' ->> 'solved')::int from ctx where k = 'before'), 1,
  'ANL-01: a correct practice answer raises summary.solved');
select is((select (t ->> 'total')::int from ctx, jsonb_array_elements(v -> 'topics') t
           where k = 'before' and (t ->> 'topic_id')::uuid = pg_temp.id(5)), 3,
  'ANL-01: topic total does not count mock_reserve questions');
select is((select (t ->> 'solved')::int from ctx, jsonb_array_elements(v -> 'topics') t
           where k = 'before' and (t ->> 'topic_id')::uuid = pg_temp.id(5)), 1,
  'ANL-01: topic solved counts the correct practice answer');
select is((select jsonb_array_length(v -> 'topics') from ctx where k = 'before'), 1,
  'ANL-01: a topic holding only mock questions is not listed');
select is((select (v -> 'summary' ->> 'graded_answers')::int from ctx where k = 'before'), 2,
  'ANL-01: graded_answers ignores a mock before it has a result');
select is((select (v -> 'summary' ->> 'recent_answers')::int from ctx where k = 'before'), 2,
  'ANL-01: recent_answers ignores a submitted mock module before the mock has a result (no module 1 leak)');
select is((select (v -> 'summary' ->> 'recent_correct')::int from ctx where k = 'before'), 1,
  'ANL-01: recent_correct ignores a submitted mock module before the mock has a result (no module 1 leak)');

-- ===== The mock is finished =====================================================================
insert into public.mock_results (user_id, template_id, group_id, route, raw_m1, raw_m2, est_low, est_high, domain_breakdown)
values (tests.get_supabase_uid('sk68_a'), pg_temp.id(41), pg_temp.id(71), 'M2H', 1, 1, 200, 260, '[]'::jsonb);
select tests.authenticate_as('sk68_a');
insert into ctx select 'after', public.get_my_skills(pg_temp.id(1));
reset role;

select is((select (v -> 'summary' ->> 'total')::int from ctx where k = 'after'), 3,
  'ANL-01: summary.total still excludes mock_reserve after the mock is finished');
select is((select (v -> 'summary' ->> 'solved')::int from ctx where k = 'after'), 1,
  'ANL-01: a correct mock answer does not raise summary.solved');
select is((select (t ->> 'solved')::int from ctx, jsonb_array_elements(v -> 'topics') t
           where k = 'after' and (t ->> 'topic_id')::uuid = pg_temp.id(5)), 1,
  'ANL-01: a correct mock answer does not raise topic solved');
select is((select (t ->> 'total')::int from ctx, jsonb_array_elements(v -> 'topics') t
           where k = 'after' and (t ->> 'topic_id')::uuid = pg_temp.id(5)), 3,
  'ANL-01: topic total still excludes mock_reserve after the mock is finished');
select is((select jsonb_array_length(v -> 'topics') from ctx where k = 'after'), 1,
  'ANL-01: the mock-only topic stays out of topics after the mock is finished');
select is((select (v -> 'summary' ->> 'graded_answers')::int from ctx where k = 'after'), 5,
  'ANL-01: graded_answers includes the mock answers once the mock has a result');
select is((select (v -> 'summary' ->> 'recent_answers')::int from ctx where k = 'after'), 5,
  'ANL-01: recent_answers includes the mock answers once the mock has a result');
select is((select (v -> 'summary' ->> 'recent_correct')::int from ctx where k = 'after'), 3,
  'ANL-01: recent_correct includes the mock answers once the mock has a result');
select is((select (s ->> 'mastery')::numeric from ctx, jsonb_array_elements(v -> 'skills') s
           where k = 'after' and s ->> 'code' = 'T68-2'), 50::numeric,
  'ANL-01: a skill used only by mock questions is still listed with its mastery');
select is((select (d ->> 'total')::int from ctx, jsonb_array_elements(v -> 'domains') d
           where k = 'after' and d ->> 'domain' = 'Data'), 1,
  'ANL-01: a mock-only skill still counts in domains[].total');

-- ===== Grants unchanged =========================================================================
select ok(has_function_privilege('authenticated', 'public.get_my_skills(uuid)', 'execute'), 'ANL-01: authenticated can run get_my_skills');
select ok(not has_function_privilege('anon', 'public.get_my_skills(uuid)', 'execute'), 'ANL-01: anon cannot run get_my_skills');

select * from finish();
rollback;
