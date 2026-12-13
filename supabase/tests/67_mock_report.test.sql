-- MCK-04: get_attempt_review for mock modules + get_mock_hub group_id. From supabase/templates/test.sql.
-- Fixture style of 52_mock_engine.test.sql: one SAT template, form 1 with M1 / M2E / M2H of 4 questions each.
-- q2 carries two skills; q4 is left unanswered. now() is fixed for the whole transaction.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

select tests.create_supabase_user('mr_a');   -- main student, enrolled
select tests.create_supabase_user('mr_b');   -- another student

update public.settings set value = '1000'::jsonb
where key in ('rate_start_per_min', 'rate_save_per_min', 'rate_submit_per_min');
update public.settings set value = '0'::jsonb where key = 'mock_unlock_require_all_topics';

insert into public.courses (code, title, slug) values ('SAT', 'Mock SAT', 'mock-sat') on conflict (code) do nothing;
update public.courses set is_published = true where code = 'SAT';
create temp table ctx (k text primary key, v jsonb);
grant all on ctx to authenticated;
insert into ctx values ('course', to_jsonb((select id::text from public.courses where code = 'SAT')));
create function pg_temp.course() returns uuid language sql stable as $$ select (v #>> '{}')::uuid from ctx where k = 'course' $$;
create function pg_temp.uid(p text) returns uuid language sql stable as $$ select tests.get_supabase_uid(p) $$;

insert into public.topics (id, course_id, title, slug, sort, is_published)
select ('67000000-0000-0000-0000-0000000001' || lpad(g::text, 2, '0'))::uuid, pg_temp.course(),
       'Topic ' || g, 'mk67-topic-' || g, g, true
from generate_series(1, 10) g;
insert into public.subtopics (id, topic_id, title)
values ('67000000-0000-0000-0000-000000000200', '67000000-0000-0000-0000-000000000101', 'Sub');

insert into public.skills (id, code, name, domain) values
  ('67000000-0000-0000-0000-000000000301', 'TEST.MK67.ALG', 'Alg', 'Algebra'),
  ('67000000-0000-0000-0000-000000000302', 'TEST.MK67.ADV', 'Adv', 'Advanced Math'),
  ('67000000-0000-0000-0000-000000000303', 'TEST.MK67.PSD', 'Psda', 'PSDA'),
  ('67000000-0000-0000-0000-000000000304', 'TEST.MK67.GEO', 'Geo', 'Geometry & Trig');
-- q1, q2, q5, q6, q9, q10 are mcq with key B; the others are spr with key 1.
insert into public.questions (id, topic_id, subtopic_id, type, difficulty, stem_md, pool, status)
select ('67000000-0000-0000-0000-0000000004' || lpad(g::text, 2, '0'))::uuid,
       '67000000-0000-0000-0000-000000000101', '67000000-0000-0000-0000-000000000200',
       case when g % 4 in (1, 2) then 'mcq' else 'spr' end::public.question_type, 'M', 'Stem ' || g,
       'mock_reserve', 'published'
from generate_series(1, 12) g;
insert into public.question_choices (question_id, label, body_md)
select q.id, l.label, 'Choice ' || l.label
from public.questions q, (values ('A'), ('B'), ('C'), ('D')) l(label)
where q.type = 'mcq' and q.id::text like '67000000-0000-0000-0000-0000000004%';
insert into private.question_keys (question_id, correct_answer, explanation_md)
select q.id, case when q.type = 'mcq' then '{"choice":"B"}'::jsonb else '{"accepted":["1"],"tolerance":0}'::jsonb end, 'Why'
from public.questions q where q.id::text like '67000000-0000-0000-0000-0000000004%';
-- skill = (i - 1) mod 4, and q2 also carries the Algebra skill.
insert into public.question_skills (question_id, skill_id)
select q.id, ('67000000-0000-0000-0000-0000000003' || lpad((((right(q.id::text, 2)::int - 1) % 4) + 1)::text, 2, '0'))::uuid
from public.questions q where q.id::text like '67000000-0000-0000-0000-0000000004%';
insert into public.question_skills (question_id, skill_id)
values ('67000000-0000-0000-0000-000000000402', '67000000-0000-0000-0000-000000000301');

insert into public.mock_templates (id, course_id, name, adaptive, blueprint) values
  ('67000000-0000-0000-0000-000000000500', pg_temp.course(), 'SAT Math', true,
   '{"modules":{"M1":{"time_s":600},"M2E":{"time_s":600},"M2H":{"time_s":600}},"routing":{"threshold_correct_m1":3}}');
insert into public.mock_forms (template_id, set_no, form_no, module, question_ids, status)
select '67000000-0000-0000-0000-000000000500', 1, 1, m.module,
       (select array_agg(('67000000-0000-0000-0000-0000000004' || lpad(g::text, 2, '0'))::uuid order by g)
        from generate_series(m.lo, m.lo + 3) g),
       'published'
from (values ('M1', 1), ('M2E', 5), ('M2H', 9)) m(module, lo);

insert into public.enrollments (user_id, course_id, status, starts_at, expires_at, mock_set_no) values
  (pg_temp.uid('mr_a'), pg_temp.course(), 'active', now() - interval '1 day', now() + interval '30 days', 1),
  (pg_temp.uid('mr_b'), pg_temp.course(), 'active', now() - interval '1 day', now() + interval '30 days', 1);

create function pg_temp.pass(p_user text, p_n int) returns void language sql as $$
  insert into public.topic_progress (user_id, topic_id, quiz_passed_at)
  select pg_temp.uid(p_user), t.id, now() from public.topics t
  where t.course_id = pg_temp.course() and t.slug like 'mk67-topic-%' order by t.sort limit p_n
  on conflict (user_id, topic_id) do update set quiz_passed_at = excluded.quiz_passed_at $$;
create function pg_temp.q(p int) returns uuid language sql immutable as
  $$ select ('67000000-0000-0000-0000-0000000004' || lpad(p::text, 2, '0'))::uuid $$;
create function pg_temp.gid(p text) returns uuid language sql stable as $$ select (v ->> 'group_id')::uuid from ctx where k = p $$;
create function pg_temp.aid(p text) returns uuid language sql stable as $$ select (v ->> 'attempt_id')::uuid from ctx where k = p $$;
-- group_id and state of form 1 in the hub payload.
create function pg_temp.form1(p jsonb) returns jsonb language sql immutable as
  $$ select f from jsonb_array_elements(p -> 'forms') f where (f ->> 'form_no')::int = 1 $$;
grant execute on function pg_temp.course(), pg_temp.q(int), pg_temp.gid(text), pg_temp.aid(text),
  pg_temp.form1(jsonb) to authenticated;

-- ===== Hub group_id: null until the mock is finished ===========================================
select tests.authenticate_as('mr_a');
select is(pg_temp.form1(public.get_mock_hub(pg_temp.course())) ->> 'state', 'locked', 'MCK-04: form 1 starts locked');
select is(pg_temp.form1(public.get_mock_hub(pg_temp.course())) -> 'group_id', 'null'::jsonb, 'MCK-04: hub group_id is null while locked');
reset role;
select pg_temp.pass('mr_a', 3);
select tests.authenticate_as('mr_a');
select is(pg_temp.form1(public.get_mock_hub(pg_temp.course())) ->> 'state', 'available', 'MCK-04: form 1 is available after 3 passed topics');
select is(pg_temp.form1(public.get_mock_hub(pg_temp.course())) -> 'group_id', 'null'::jsonb, 'MCK-04: hub group_id is null while available');

-- ===== Module 1 in progress: the review refuses it =============================================
insert into ctx select 'm1', public.start_mock(pg_temp.course());
select is(pg_temp.form1(public.get_mock_hub(pg_temp.course())) ->> 'state', 'in_progress', 'MCK-04: form 1 is in progress');
select is(pg_temp.form1(public.get_mock_hub(pg_temp.course())) -> 'group_id', 'null'::jsonb, 'MCK-04: hub group_id is null while in progress');
select throws_ok($$ select public.get_attempt_review(pg_temp.aid('m1')) $$, 'P0001', 'invalid_input',
  'MCK-04: get_attempt_review refuses module 1 in progress');
select public.save_answer(pg_temp.aid('m1'), pg_temp.q(1), 'B', 1000, false, null, 1);
select public.save_answer(pg_temp.aid('m1'), pg_temp.q(2), 'B', 1000, false, null, 1);
select public.save_answer(pg_temp.aid('m1'), pg_temp.q(3), '1', 1000, false, null, 1);
select is(public.submit_attempt(pg_temp.aid('m1')) ->> 'stage', 'gap', 'MCK-04: module 1 submitted (q4 left unanswered)');
select throws_ok($$ select public.get_attempt_review(pg_temp.aid('m1')) $$, 'P0001', 'invalid_input',
  'MCK-04: get_attempt_review refuses a submitted module 1 during the gap');

-- ===== Module 2 running ========================================================================
insert into ctx select 'm2', public.start_mock_module2(pg_temp.gid('m1'));
select throws_ok($$ select public.get_attempt_review(pg_temp.aid('m1')) $$, 'P0001', 'invalid_input',
  'MCK-04: get_attempt_review refuses module 1 while module 2 runs');
select throws_ok($$ select public.get_attempt_review(pg_temp.aid('m2')) $$, 'P0001', 'invalid_input',
  'MCK-04: get_attempt_review refuses module 2 while it runs');

-- ===== Another student: forbidden before and after the finish ===================================
select tests.authenticate_as('mr_b');
select throws_ok($$ select public.get_attempt_review(pg_temp.aid('m1')) $$, 'P0001', 'forbidden',
  'MCK-04: another student gets forbidden on a running mock module');

select tests.authenticate_as('mr_a');
select public.save_answer(pg_temp.aid('m2'), pg_temp.q(9), 'B', 1000, false, null, 1);
select public.save_answer(pg_temp.aid('m2'), pg_temp.q(10), 'C', 1000, false, null, 1);
select public.save_answer(pg_temp.aid('m2'), pg_temp.q(11), '1', 1000, false, null, 1);
select public.save_answer(pg_temp.aid('m2'), pg_temp.q(12), '9', 1000, false, null, 1);
select is(public.submit_attempt(pg_temp.aid('m2')) ->> 'stage', 'finished', 'MCK-04: module 2 finishes the mock');

select tests.authenticate_as('mr_b');
select throws_ok($$ select public.get_attempt_review(pg_temp.aid('m1')) $$, 'P0001', 'forbidden',
  'MCK-04: another student gets forbidden on a finished mock module');
select throws_ok($$ select public.get_attempt_review(pg_temp.aid('m2')) $$, 'P0001', 'forbidden',
  'MCK-04: another student gets forbidden on module 2 too');

-- ===== After module 2: both modules are readable ================================================
select tests.authenticate_as('mr_a');
select is(pg_temp.form1(public.get_mock_hub(pg_temp.course())) ->> 'group_id', pg_temp.gid('m1')::text,
  'MCK-04: hub group_id equals the group once finished');
insert into ctx select 'r1', public.get_attempt_review(pg_temp.aid('m1'));
insert into ctx select 'r2', public.get_attempt_review(pg_temp.aid('m2'));
reset role;

select is((select v -> 'summary' ->> 'keys_visible' from ctx where k = 'r1'), 'true', 'MCK-04: module 1 keys are visible after the finish');
select is((select v -> 'summary' ->> 'keys_visible' from ctx where k = 'r2'), 'true', 'MCK-04: module 2 keys are visible after the finish');
select is((select v -> 'summary' -> 'score_raw' from ctx where k = 'r1'), '3'::jsonb, 'MCK-04: module 1 score_raw');
select is((select v -> 'summary' -> 'score_total' from ctx where k = 'r1'), '4'::jsonb, 'MCK-04: module 1 score_total');
select is((select v -> 'summary' -> 'score_pct' from ctx where k = 'r1'),
  (select to_jsonb(score_pct) from public.attempts where id = pg_temp.aid('m1')), 'MCK-04: module 1 score_pct comes from the attempt');
select is((select v -> 'summary' -> 'score_raw' from ctx where k = 'r2'), '2'::jsonb, 'MCK-04: module 2 score_raw');
select is((select v -> 'summary' -> 'score_total' from ctx where k = 'r2'), '4'::jsonb, 'MCK-04: module 2 score_total');
select is((select v -> 'summary' -> 'score_pct' from ctx where k = 'r2'),
  (select to_jsonb(score_pct) from public.attempts where id = pg_temp.aid('m2')), 'MCK-04: module 2 score_pct comes from the attempt');
select is((select v -> 'summary' -> 'pass_mark' from ctx where k = 'r1'), 'null'::jsonb, 'MCK-04: pass_mark is null for a mock module');
select is((select v -> 'summary' -> 'passed' from ctx where k = 'r2'), 'null'::jsonb, 'MCK-04: passed is null for a mock module');
select is((select array_agg((q ->> 'id')::uuid order by o) from ctx, jsonb_array_elements(v -> 'questions') with ordinality t(q, o) where k = 'r1'),
  array[pg_temp.q(1), pg_temp.q(2), pg_temp.q(3), pg_temp.q(4)], 'MCK-04: module 1 questions keep form order');
select is((select array_agg((q ->> 'id')::uuid order by o) from ctx, jsonb_array_elements(v -> 'questions') with ordinality t(q, o) where k = 'r2'),
  array[pg_temp.q(9), pg_temp.q(10), pg_temp.q(11), pg_temp.q(12)], 'MCK-04: module 2 questions keep form order');

select is((select v -> 'questions' -> 0 -> 'key' from ctx where k = 'r1'), '{"choice": "B"}'::jsonb, 'MCK-04: mcq key is {choice}');
select is((select v -> 'questions' -> 2 -> 'key' from ctx where k = 'r1'), '{"text": "1"}'::jsonb, 'MCK-04: spr key is {text}');
select is((select count(*)::int from ctx, jsonb_array_elements(v -> 'questions') q where k in ('r1', 'r2') and q ->> 'explanation_md' = 'Why'),
  8, 'MCK-04: every question carries its explanation');
select ok((select (q ->> 'my_answer') is null and (q ->> 'is_correct')::boolean = false
           from ctx, jsonb_array_elements(v -> 'questions') q where k = 'r1' and (q ->> 'id')::uuid = pg_temp.q(4)),
  'MCK-04: the unanswered question has a null answer and is not correct');
select is((select q ->> 'my_answer' from ctx, jsonb_array_elements(v -> 'questions') q where k = 'r2' and (q ->> 'id')::uuid = pg_temp.q(10)),
  'C', 'MCK-04: the student answer is returned');

select is((select v -> 'summary' -> 'skills' from ctx where k = 'r1'),
  '[{"code":"TEST.MK67.ADV","name":"Adv","correct":1,"total":1},
    {"code":"TEST.MK67.ALG","name":"Alg","correct":2,"total":2},
    {"code":"TEST.MK67.GEO","name":"Geo","correct":0,"total":1},
    {"code":"TEST.MK67.PSD","name":"Psda","correct":1,"total":1}]'::jsonb,
  'MCK-04: module 1 skills; the two-skill question counts under both');
select is((select v -> 'summary' -> 'skills' from ctx where k = 'r2'),
  '[{"code":"TEST.MK67.ADV","name":"Adv","correct":0,"total":1},
    {"code":"TEST.MK67.ALG","name":"Alg","correct":1,"total":1},
    {"code":"TEST.MK67.GEO","name":"Geo","correct":0,"total":1},
    {"code":"TEST.MK67.PSD","name":"Psda","correct":1,"total":1}]'::jsonb,
  'MCK-04: module 2 skills');
select ok((select not (v::text ~* '(blueprint|gap_until|route)') from ctx where k = 'r1'), 'MCK-04: module 1 payload never carries blueprint, gap_until or route');
select ok((select not (v::text ~* '(blueprint|gap_until|route)') from ctx where k = 'r2'), 'MCK-04: module 2 payload never carries blueprint, gap_until or route');

-- ===== Finished mock stays readable after the enrolment expired ================================
update public.enrollments set starts_at = now() - interval '9 days', expires_at = now() - interval '1 day'
where user_id = pg_temp.uid('mr_a');
select tests.authenticate_as('mr_a');
select is(public.get_attempt_review(pg_temp.aid('m1')) -> 'summary' ->> 'keys_visible', 'true',
  'MCK-04: a finished mock stays readable after the enrolment expired');
select throws_ok($$ select public.get_attempt_review(null) $$, 'P0001', 'invalid_input', 'MCK-04: a null attempt id is invalid_input');
select throws_ok($$ select public.get_attempt_review(gen_random_uuid()) $$, 'P0001', 'invalid_input', 'MCK-04: an unknown attempt id is invalid_input');
reset role;

-- ===== Grants ==================================================================================
select ok(has_function_privilege('authenticated', 'public.get_attempt_review(uuid)', 'execute'), 'MCK-04: authenticated can run get_attempt_review');
select ok(not has_function_privilege('anon', 'public.get_attempt_review(uuid)', 'execute'), 'MCK-04: anon cannot run get_attempt_review');
select ok(has_function_privilege('authenticated', 'public.get_mock_hub(uuid)', 'execute'), 'MCK-04: authenticated can run get_mock_hub');
select ok(not has_function_privilege('anon', 'public.get_mock_hub(uuid)', 'execute'), 'MCK-04: anon cannot run get_mock_hub');

select * from finish();
rollback;
