-- GRD-04: regrade submitted quiz / homework / mock attempts after an answer-key fix.
-- From supabase/templates/test.sql; written before the migration.
-- Fixture: topic 1 (pos 1) and topic 2 (pos 2) of one course. q1 is the corrected question (key C now).
-- q2..q4 are mcq with key B. Every attempt below is inserted already submitted, with the marks it had
-- under the OLD key; the stored quiz report carries pass_mark 60 while settings.pass_mark is 90.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

create function pg_temp.id(p int) returns uuid language sql immutable as
  $$ select ('79000000-0000-0000-0000-' || lpad(p::text, 12, '0'))::uuid $$;
create function pg_temp.uid(p text) returns uuid language sql stable as $$ select tests.get_supabase_uid(p) $$;
grant execute on function pg_temp.id(int), pg_temp.uid(text) to authenticated;

select tests.create_supabase_user('rg_teacher');
select tests.create_supabase_user('rg_asst');
select tests.create_supabase_user('rg_s1');
select tests.create_supabase_user('rg_s2');
select tests.create_supabase_user('rg_s3');
select tests.create_supabase_user('rg_s4');
select tests.create_supabase_user('rg_s5');
select tests.create_supabase_user('rg_s6');
select tests.create_supabase_user('rg_s7');
select tests.create_supabase_user('rg_s8');
select tests.create_supabase_user('rg_s9');
select tests.create_supabase_user('rg_xu');
select tests.create_supabase_user('rg_mu1');
select tests.create_supabase_user('rg_mu2');
select tests.create_supabase_user('rg_mu3');
select tests.create_supabase_user('rg_mu4');
update public.profiles set role = 'teacher' where id = pg_temp.uid('rg_teacher');
update public.profiles set role = 'assistant' where id = pg_temp.uid('rg_asst');

update public.settings set value = '90'::jsonb where key = 'pass_mark';

insert into public.courses (id, code, title, slug, is_published) values (pg_temp.id(1), 'SAT', 'Regrade', 'regrade', true)
on conflict (code) do update set is_published = true;
create temp table cx (k text primary key, v jsonb);
grant all on cx to authenticated;
insert into cx values ('course', to_jsonb((select id::text from public.courses where code = 'SAT')));
create function pg_temp.course() returns uuid language sql stable as $$ select (v #>> '{}')::uuid from cx where k = 'course' $$;
grant execute on function pg_temp.course() to authenticated;

insert into public.topics (id, course_id, title, slug, sort, is_published) values
  (pg_temp.id(10), pg_temp.course(), 'Topic one', 'rg-t1', 1, true),
  (pg_temp.id(11), pg_temp.course(), 'Topic two', 'rg-t2', 2, true);
insert into public.subtopics (id, topic_id, title) values (pg_temp.id(20), pg_temp.id(10), 'Sub');
insert into public.skills (id, code, name, domain) values
  (pg_temp.id(30), 'TEST.RG.ONE', 'Alg', 'Algebra'),
  (pg_temp.id(31), 'TEST.RG.TWO', 'Bee', 'Geometry & Trig');

-- q41..q44: quiz / homework / practice questions. q1 = pg_temp.id(41). q45 is the mcq-turned-spr one.
-- q51..q54: mock questions. q51 is the corrected one.
insert into public.questions (id, topic_id, subtopic_id, type, difficulty, stem_md, pool, status)
select pg_temp.id(g), pg_temp.id(10), pg_temp.id(20),
       case when g = 45 then 'spr' else 'mcq' end::public.question_type, 'M', 'Stem ' || g,
       case when g between 51 and 54 then 'mock_reserve' else 'quiz' end::public.question_pool, 'published'
from unnest(array[41, 42, 43, 44, 45, 51, 52, 53, 54]) g;
insert into public.question_choices (question_id, label, body_md)
select q.id, l.label, 'Choice ' || l.label
from public.questions q cross join (values ('A'), ('B'), ('C'), ('D')) l(label)
where q.type = 'mcq' and q.id::text like '79000000-0000-0000-0000-%';
insert into private.question_keys (question_id, correct_answer, explanation_md)
select q.id,
  case when q.id = pg_temp.id(45) then '{"accepted":["2"],"tolerance":0}'::jsonb
       when q.id in (pg_temp.id(41), pg_temp.id(51)) then '{"choice":"C"}'::jsonb
       else '{"choice":"B"}'::jsonb end, 'Why'
from public.questions q where q.id::text like '79000000-0000-0000-0000-%';
insert into public.question_skills (question_id, skill_id) values
  (pg_temp.id(41), pg_temp.id(30)), (pg_temp.id(42), pg_temp.id(31)), (pg_temp.id(51), pg_temp.id(30));

insert into public.enrollments (user_id, course_id, status, starts_at, expires_at)
select pg_temp.uid(u), pg_temp.course(), 'active', now() - interval '30 days', now() + interval '30 days'
from unnest(array['rg_s1','rg_s2','rg_s3','rg_s4','rg_s5','rg_s6','rg_s7','rg_s8','rg_s9','rg_xu',
                  'rg_mu1','rg_mu2','rg_mu3','rg_mu4']) u;

-- Builds a submitted attempt over q41..q44 (positions 1..4): the answers and the old marks are given.
create function pg_temp.mkatt(p_id int, p_user text, p_kind text, p_answers text[], p_correct boolean[],
                              p_at timestamptz, p_status text default 'submitted') returns void
language plpgsql as $$
declare
  v_raw int := (select count(*) from unnest(p_correct) c where c);
  v_pct numeric := round(100::numeric * v_raw / 4, 2);
  v_meta jsonb := '{}'::jsonb;
begin
  if p_kind = 'quiz' and p_status = 'submitted' then
    v_meta := jsonb_build_object('report', jsonb_build_object('score_raw', v_raw, 'score_total', 4,
      'score_pct', v_pct, 'pass_mark', 60, 'passed', v_pct >= 60, 'next_topic', null,
      'retake_at', case when v_pct >= 60 then null else p_at + interval '24 hours' end, 'skills', '[]'::jsonb));
  elsif p_kind = 'homework' then
    v_meta := jsonb_build_object('report', jsonb_build_object('attempt_id', pg_temp.id(p_id), 'kind', 'homework',
      'score_raw', v_raw, 'score_total', 4, 'score_pct', v_pct));
  end if;
  insert into public.attempts (id, user_id, kind, course_id, topic_id, status, started_at, submitted_at,
                               score_raw, score_total, score_pct, meta)
  values (pg_temp.id(p_id), pg_temp.uid(p_user), p_kind::public.attempt_kind, pg_temp.course(), pg_temp.id(10),
          p_status::public.attempt_status, p_at - interval '10 minutes',
          case when p_status = 'submitted' then p_at end,
          case when p_status = 'submitted' then v_raw end, case when p_status = 'submitted' then 4 end,
          case when p_status = 'submitted' then v_pct end, v_meta);
  insert into public.attempt_questions (attempt_id, question_id, position)
  select pg_temp.id(p_id), pg_temp.id(40 + g), g from generate_series(1, 4) g;
  insert into public.attempt_answers (attempt_id, question_id, answer, is_correct, answered_at)
  select pg_temp.id(p_id), pg_temp.id(40 + g), jsonb_build_object('value', p_answers[g]),
         case when p_status = 'submitted' then p_correct[g] end, p_at
  from generate_series(1, 4) g;
end;
$$;

-- Quiz attempts. Old marks: q1 was wrong because the key was wrong.
-- s1: 2/4 = 50 (fail) -> 3/4 = 75 (pass at the stored mark 60, not at today's 90).
select pg_temp.mkatt(101, 'rg_s1', 'quiz', array['C','B','B','A'], array[false,true,true,false], now() - interval '5 days');
-- s2: an older attempt that stays failed after the fix, and a newer one that passes.
select pg_temp.mkatt(102, 'rg_s2', 'quiz', array['C','A','A','A'], array[false,false,false,false], now() - interval '3 days');
select pg_temp.mkatt(103, 'rg_s2', 'quiz', array['C','B','B','A'], array[false,true,true,false], now() - interval '1 day');
-- s3: two attempts that would both pass; one student, one new pass. Best score already 90.
select pg_temp.mkatt(104, 'rg_s3', 'quiz', array['C','B','B','A'], array[false,true,true,false], now() - interval '4 days');
select pg_temp.mkatt(105, 'rg_s3', 'quiz', array['C','B','B','A'], array[false,true,true,false], now() - interval '2 days');
-- s4: a blank answer to q1 is never regraded.
select pg_temp.mkatt(106, 'rg_s4', 'quiz', array['  ','B','B','A'], array[false,true,true,false], now() - interval '2 days');
-- s5: homework; the topic's current attempt. s6: homework that is not the topic's current attempt.
select pg_temp.mkatt(107, 'rg_s5', 'homework', array['C','B','A','A'], array[false,true,false,false], now() - interval '2 days');
select pg_temp.mkatt(108, 'rg_s6', 'homework', array['C','B','A','A'], array[false,true,false,false], now() - interval '2 days');
-- s7: a quiz still running; its wrong q1 must be left to the normal grading.
select pg_temp.mkatt(109, 'rg_s7', 'quiz', array['C','B','B','A'], array[null,null,null,null]::boolean[], now() - interval '1 hour', 'in_progress');
-- s8: already passed through a later attempt; the old failed attempt is regraded but is not a new pass.
select pg_temp.mkatt(110, 'rg_s8', 'quiz', array['C','B','B','A'], array[false,true,true,false], now() - interval '6 days');
-- s9: a practice attempt (kind practice) with a wrong q1 and no score.
insert into public.attempts (id, user_id, kind, course_id, topic_id, status, started_at, submitted_at)
values (pg_temp.id(111), pg_temp.uid('rg_s9'), 'practice', pg_temp.course(), pg_temp.id(10), 'submitted',
        now() - interval '2 days', now() - interval '2 days');
insert into public.attempt_questions (attempt_id, question_id, position) values (pg_temp.id(111), pg_temp.id(41), 1);
insert into public.attempt_answers (attempt_id, question_id, answer, is_correct, answered_at)
values (pg_temp.id(111), pg_temp.id(41), '{"value":"C","tries":["C"]}', false, now() - interval '2 days');
-- xu: q45 used to be an mcq; the old answer is a letter. The attempt is a quiz over q45 only.
insert into public.attempts (id, user_id, kind, course_id, topic_id, status, started_at, submitted_at,
                             score_raw, score_total, score_pct, meta)
values (pg_temp.id(112), pg_temp.uid('rg_xu'), 'quiz', pg_temp.course(), pg_temp.id(10), 'submitted',
        now() - interval '2 days', now() - interval '2 days', 0, 1, 0,
        '{"report":{"score_raw":0,"score_total":1,"score_pct":0,"pass_mark":60,"passed":false,"skills":[]}}');
insert into public.attempt_questions (attempt_id, question_id, position) values (pg_temp.id(112), pg_temp.id(45), 1);
insert into public.attempt_answers (attempt_id, question_id, answer, is_correct, answered_at)
values (pg_temp.id(112), pg_temp.id(45), '{"value":"B"}', false, now() - interval '2 days');

insert into public.topic_progress (user_id, topic_id, quiz_best_score, quiz_passed_at, quiz_last_failed_at,
                                   homework_attempt_id, homework_score, homework_submitted_at)
values
  (pg_temp.uid('rg_s1'), pg_temp.id(10), 50, null, now() - interval '5 days', null, null, null),
  (pg_temp.uid('rg_s2'), pg_temp.id(10), 50, null, now() - interval '1 day', null, null, null),
  (pg_temp.uid('rg_s3'), pg_temp.id(10), 90, null, now() - interval '2 days', null, null, null),
  (pg_temp.uid('rg_s4'), pg_temp.id(10), 50, null, now() - interval '2 days', null, null, null),
  (pg_temp.uid('rg_s5'), pg_temp.id(10), null, null, null, pg_temp.id(107), 25, now() - interval '2 days'),
  (pg_temp.uid('rg_s6'), pg_temp.id(10), null, null, null, null, 40, now() - interval '2 days'),
  (pg_temp.uid('rg_s8'), pg_temp.id(10), 80, now() - interval '1 day', null, null, null, null);
insert into public.skill_mastery (user_id, skill_id, mastery, attempts, correct) values
  (pg_temp.uid('rg_s1'), pg_temp.id(30), 40, 3, 1),
  (pg_temp.uid('rg_s2'), pg_temp.id(30), 40, 3, 2),
  (pg_temp.uid('rg_s1'), pg_temp.id(31), 40, 3, 1),
  (pg_temp.uid('rg_mu1'), pg_temp.id(30), 40, 2, 0),
  (pg_temp.uid('rg_mu4'), pg_temp.id(30), 40, 3, 1);

-- Mock fixture: module 1 = q51 + q52, module 2 = q53 + q54. q51 key is C now, students answered B.
insert into public.mock_templates (id, course_id, name, adaptive, blueprint)
values (pg_temp.id(60), pg_temp.course(), 'SAT Math', true,
        '{"modules":{"M1":{"time_s":600},"M2E":{"time_s":600},"M2H":{"time_s":600}},"routing":{"threshold_correct_m1":2}}');
-- Builds a mock group: module 1 always, module 2 only when p_m2.
create function pg_temp.mkmock(p_n int, p_user text, p_m2 boolean, p_low int, p_high int) returns void
language plpgsql as $$
declare
  v_g uuid := pg_temp.id(700 + p_n);
  v_m1 uuid := pg_temp.id(710 + p_n);
  v_m2 uuid := pg_temp.id(720 + p_n);
begin
  insert into public.attempts (id, user_id, kind, course_id, mock_attempt_group, module_no, status, started_at,
                               submitted_at, score_raw, score_total, score_pct, meta)
  values (v_m1, pg_temp.uid(p_user), 'mock_module', pg_temp.course(), v_g, 1, 'submitted',
          now() - interval '2 days', now() - interval '2 days', 1, 2, 50,
          '{"route":"M2E","blueprint":{"routing":{"threshold_correct_m1":2}}}');
  insert into public.attempt_questions (attempt_id, question_id, position) values
    (v_m1, pg_temp.id(51), 1), (v_m1, pg_temp.id(52), 2);
  insert into public.attempt_answers (attempt_id, question_id, answer, is_correct, answered_at) values
    (v_m1, pg_temp.id(51), '{"value":"B"}', false, now() - interval '2 days'),
    (v_m1, pg_temp.id(52), '{"value":"B"}', true, now() - interval '2 days');
  if p_m2 then
    insert into public.attempts (id, user_id, kind, course_id, mock_attempt_group, module_no, status, started_at,
                                 submitted_at, score_raw, score_total, score_pct, meta)
    values (v_m2, pg_temp.uid(p_user), 'mock_module', pg_temp.course(), v_g, 2, 'submitted',
            now() - interval '2 days', now() - interval '2 days', 1, 2, 50, '{}');
    insert into public.attempt_questions (attempt_id, question_id, position) values
      (v_m2, pg_temp.id(53), 1), (v_m2, pg_temp.id(54), 2);
    insert into public.attempt_answers (attempt_id, question_id, answer, is_correct, answered_at) values
      (v_m2, pg_temp.id(53), '{"value":"B"}', true, now() - interval '2 days'),
      (v_m2, pg_temp.id(54), '{"value":"A"}', false, now() - interval '2 days');
    insert into public.mock_results (user_id, template_id, group_id, route, raw_m1, raw_m2, est_low, est_high,
                                     domain_breakdown)
    values (pg_temp.uid(p_user), pg_temp.id(60), v_g, 'M2E', 1, 1, p_low, p_high, '[]'::jsonb);
  end if;
end;
$$;
-- mu1: finished mock, range stored from the old raw total (2). mu2: stored range already above anything the
-- new total gives. mu3: finished without a range (scale error at the time). mu4: module 1 only (running).
select pg_temp.mkmock(1, 'rg_mu1', true, (select est_low from private.mock_score('M2E', 2)),
                      (select est_high from private.mock_score('M2E', 2)));
select pg_temp.mkmock(2, 'rg_mu2', true, 790, 800);
select pg_temp.mkmock(3, 'rg_mu3', true, null, null);
select pg_temp.mkmock(4, 'rg_mu4', false, null, null);

create function pg_temp.snap() returns jsonb language sql security definer set search_path = '' as $$
  select jsonb_build_array(
    (select jsonb_agg(to_jsonb(a) order by a.id) from public.attempts a),
    (select jsonb_agg(to_jsonb(x) order by x.attempt_id, x.question_id) from public.attempt_answers x),
    (select jsonb_agg(to_jsonb(t) order by t.user_id, t.topic_id) from public.topic_progress t),
    (select jsonb_agg(to_jsonb(r) order by r.id) from public.mock_results r),
    (select jsonb_agg(to_jsonb(s) order by s.user_id, s.skill_id) from public.skill_mastery s)) $$;
grant execute on function pg_temp.snap() to authenticated;
create function pg_temp.qversion(p int) returns int language sql stable security definer set search_path = '' as $$
  select version from public.questions where id = pg_temp.id(p) $$;
grant execute on function pg_temp.qversion(int) to authenticated;
create function pg_temp.ts(p_user text, p_topic int) returns text language sql stable security definer set search_path = '' as $$
  select ts.status from private.topic_states(pg_temp.uid(p_user), pg_temp.course()) ts where ts.topic_id = pg_temp.id(p_topic) $$;
grant execute on function pg_temp.ts(text, int) to authenticated;

-- ===== Contract: grants, authentication order, refusals ==========================================
select ok(not has_function_privilege('authenticated', 'private.regrade_candidates(uuid)', 'execute')
  and not has_function_privilege('authenticated', 'private.regrade_attempt(uuid,uuid)', 'execute'),
  'GRD-04: regrade helpers are not API executable');
select ok(has_function_privilege('authenticated', 'public.teacher_regrade_preview(uuid)', 'execute')
  and has_function_privilege('authenticated', 'public.teacher_regrade_question(uuid,int)', 'execute'),
  'GRD-04: authenticated can execute the two teacher RPCs');
select ok(not has_function_privilege('anon', 'public.teacher_regrade_preview(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.teacher_regrade_question(uuid,int)', 'execute'),
  'GRD-04: anon cannot execute the two teacher RPCs');

select tests.clear_authentication();
set local role anon;
select throws_ok($$ select public.teacher_regrade_preview(pg_temp.id(41)) $$, '42501', null, 'GRD-04: anon cannot preview');
select throws_ok($$ select public.teacher_regrade_question(pg_temp.id(41), 1) $$, '42501', null, 'GRD-04: anon cannot regrade');
reset role;
set local role authenticated;
select throws_ok($$ select public.teacher_regrade_preview(pg_temp.id(41)) $$, 'P0001', 'not_authenticated',
  'GRD-04: preview needs a session');
select throws_ok($$ select public.teacher_regrade_question(pg_temp.id(41), 1) $$, 'P0001', 'not_authenticated',
  'GRD-04: regrade needs a session');
reset role;

select tests.authenticate_as('rg_s1');
select throws_ok($$ select public.teacher_regrade_preview(pg_temp.id(41)) $$, 'P0001', 'forbidden',
  'GRD-04: a student cannot see the preview counts');
select throws_ok($$ select public.teacher_regrade_preview(null) $$, 'P0001', 'forbidden',
  'GRD-04: a student is refused before the input is checked (preview)');
select throws_ok($$ select public.teacher_regrade_question(pg_temp.id(41), 1) $$, 'P0001', 'forbidden',
  'GRD-04: a student cannot regrade');
select throws_ok($$ select public.teacher_regrade_question(null, null) $$, 'P0001', 'forbidden',
  'GRD-04: a student is refused before the input is checked (regrade)');
select tests.authenticate_as('rg_asst');
select throws_ok($$ select public.teacher_regrade_preview(pg_temp.id(41)) $$, 'P0001', 'forbidden',
  'GRD-04: the assistant cannot preview');
select throws_ok($$ select public.teacher_regrade_question(pg_temp.id(41), 1) $$, 'P0001', 'forbidden',
  'GRD-04: the assistant cannot regrade');
select tests.authenticate_as('rg_teacher');
select throws_ok($$ select public.teacher_regrade_preview(null) $$, 'P0001', 'invalid_input',
  'GRD-04: a null question id is invalid_input (preview)');
select throws_ok($$ select public.teacher_regrade_preview(gen_random_uuid()) $$, 'P0001', 'invalid_input',
  'GRD-04: an unknown question id is invalid_input (preview)');
select throws_ok($$ select public.teacher_regrade_question(null, 1) $$, 'P0001', 'invalid_input',
  'GRD-04: a null question id is invalid_input (regrade)');
select throws_ok($$ select public.teacher_regrade_question(gen_random_uuid(), 1) $$, 'P0001', 'invalid_input',
  'GRD-04: an unknown question id is invalid_input (regrade)');
reset role;

-- ===== Preview: counts only, nothing written ======================================================
-- q41 candidates: quiz 101 102 103 104 105 110, homework 107 108 = 8 attempts, s1 s2 s3 s5 s6 s8 = 6 students.
-- Not candidates: 106 (blank), 109 (in progress), 111 (practice), 112 (other question).
-- New passes: s1, s2, s3 (s3 has two attempts); s8 already passed; homework never counts.
insert into cx select 'snap0', pg_temp.snap();
select tests.authenticate_as('rg_teacher');
insert into cx select 'prev', public.teacher_regrade_preview(pg_temp.id(41));
reset role;
select is((select v -> 'students' from cx where k = 'prev'), '6'::jsonb, 'GRD-04: preview counts the students');
select is((select v -> 'attempts' from cx where k = 'prev'), '8'::jsonb,
  'GRD-04: preview counts attempts; blank, running, practice and other-question answers are excluded');
select is((select v -> 'new_passes' from cx where k = 'prev'), '3'::jsonb,
  'GRD-04: preview new_passes counts students once, not attempts, and skips students who already passed');
select is((select v -> 'version' from cx where k = 'prev'), to_jsonb(pg_temp.qversion(41)), 'GRD-04: preview returns the question version');
select is((select count(*)::int from jsonb_object_keys((select v from cx where k = 'prev'))), 4,
  'GRD-04: preview returns counts only');
select is(pg_temp.snap(), (select v from cx where k = 'snap0'), 'GRD-04: preview changes nothing');
select tests.authenticate_as('rg_teacher');
select is(public.teacher_regrade_preview(pg_temp.id(45)) -> 'attempts', '0'::jsonb,
  'GRD-04: a question changed from mcq to spr does not raise and finds nothing (old answers are letters)');
select is(public.teacher_regrade_preview(pg_temp.id(42)) -> 'attempts', '0'::jsonb, 'GRD-04: a question with no wrong answers has no candidates');
reset role;
select is(pg_temp.ts('rg_s1', 11), 'locked', 'GRD-04: the next topic is locked before the regrade');

-- ===== Version conflict ===========================================================================
select tests.authenticate_as('rg_teacher');
select throws_ok($$ select public.teacher_regrade_question(pg_temp.id(41), pg_temp.qversion(41) - 1) $$,
  'P0001', 'version_conflict', 'GRD-04: a stale version is refused');
select throws_ok($$ select public.teacher_regrade_question(pg_temp.id(41), null) $$,
  'P0001', 'version_conflict', 'GRD-04: a missing version is refused');
reset role;
select is(pg_temp.snap(), (select v from cx where k = 'snap0'), 'GRD-04: a refused regrade changes nothing');

-- ===== Regrade ====================================================================================
select tests.authenticate_as('rg_teacher');
insert into cx select 'res', public.teacher_regrade_question(pg_temp.id(41), pg_temp.qversion(41));
reset role;
select is((select v from cx where k = 'res'), '{"students":6,"attempts":8,"new_passes":3}'::jsonb,
  'GRD-04: regrade reports the same numbers as the preview');
select is((select count(*)::int from public.audit_log where action = 'question.regrade' and entity_id = pg_temp.id(41)), 1,
  'GRD-04: one audit row per regrade');
select is((select diff from public.audit_log where action = 'question.regrade' and entity_id = pg_temp.id(41)),
  '{"students":6,"attempts":8,"new_passes":3}'::jsonb, 'GRD-04: the audit row holds counts only');
select is((select actor from public.audit_log where action = 'question.regrade' and entity_id = pg_temp.id(41)),
  pg_temp.uid('rg_teacher'), 'GRD-04: the audit row names the teacher');

-- Quiz, new pass: marks, report, best score, pass, last failure, skills.
select is((select is_correct from public.attempt_answers where attempt_id = pg_temp.id(101) and question_id = pg_temp.id(41)),
  true, 'GRD-04: the wrong answer is now correct');
select is((select array[score_raw::numeric, score_total, score_pct] from public.attempts where id = pg_temp.id(101)),
  array[3, 4, 75]::numeric[], 'GRD-04: quiz score is recounted');
select is((select meta -> 'report' ->> 'passed' from public.attempts where id = pg_temp.id(101)), 'true',
  'GRD-04: the report passes at the stored pass mark, not at today''s setting');
select is((select meta -> 'report' -> 'score_raw' from public.attempts where id = pg_temp.id(101)), '3'::jsonb, 'GRD-04: report score_raw');
select is((select (meta -> 'report' ->> 'score_pct')::numeric from public.attempts where id = pg_temp.id(101)), 75::numeric, 'GRD-04: report score_pct');
select is((select meta -> 'report' -> 'retake_at' from public.attempts where id = pg_temp.id(101)), 'null'::jsonb,
  'GRD-04: a new pass clears retake_at');
select is((select meta -> 'report' -> 'next_topic' ->> 'id' from public.attempts where id = pg_temp.id(101)), pg_temp.id(11)::text,
  'GRD-04: a new pass names the next topic');
select is((select meta -> 'report' -> 'skills' from public.attempts where id = pg_temp.id(101)),
  '[{"code":"TEST.RG.ONE","name":"Alg","correct":1,"total":1},{"code":"TEST.RG.TWO","name":"Bee","correct":1,"total":1}]'::jsonb,
  'GRD-04: report skills are recounted');
select is((select quiz_best_score from public.topic_progress where user_id = pg_temp.uid('rg_s1') and topic_id = pg_temp.id(10)),
  75::numeric, 'GRD-04: best score goes up');
select is((select quiz_passed_at from public.topic_progress where user_id = pg_temp.uid('rg_s1') and topic_id = pg_temp.id(10)),
  (select submitted_at from public.attempts where id = pg_temp.id(101)), 'GRD-04: quiz_passed_at is set when empty');
select is((select quiz_last_failed_at from public.topic_progress where user_id = pg_temp.uid('rg_s1') and topic_id = pg_temp.id(10)),
  null::timestamptz, 'GRD-04: no failed attempt is left, so quiz_last_failed_at is cleared');
select is(pg_temp.ts('rg_s1', 11), 'open', 'GRD-04: a new pass opens the next topic');
select is((select correct from public.skill_mastery where user_id = pg_temp.uid('rg_s1') and skill_id = pg_temp.id(30)), 2,
  'GRD-04: skill correct count goes up by one');
select is((select correct from public.skill_mastery where user_id = pg_temp.uid('rg_s1') and skill_id = pg_temp.id(31)), 1,
  'GRD-04: skills of other questions are untouched');
select is((select mastery from public.skill_mastery where user_id = pg_temp.uid('rg_s1') and skill_id = pg_temp.id(30)), 40::numeric,
  'GRD-04: the mastery level is not replayed');

-- Two failed attempts, one now passed.
select is((select meta -> 'report' ->> 'passed' from public.attempts where id = pg_temp.id(103)), 'true', 'GRD-04: the newer attempt passes');
select is((select meta -> 'report' ->> 'passed' from public.attempts where id = pg_temp.id(102)), 'false', 'GRD-04: the older attempt stays failed');
select is((select (score_raw, score_pct)::text from public.attempts where id = pg_temp.id(102)), '(1,25.00)',
  'GRD-04: the older attempt still gains the corrected answer');
select is((select quiz_last_failed_at from public.topic_progress where user_id = pg_temp.uid('rg_s2') and topic_id = pg_temp.id(10)),
  (select submitted_at from public.attempts where id = pg_temp.id(102)),
  'GRD-04: quiz_last_failed_at moves to the latest attempt that is still failed');
select is((select quiz_passed_at is not null from public.topic_progress where user_id = pg_temp.uid('rg_s2') and topic_id = pg_temp.id(10)),
  true, 'GRD-04: two attempts, one pass: the student passes');
select is((select correct from public.skill_mastery where user_id = pg_temp.uid('rg_s2') and skill_id = pg_temp.id(30)), 3,
  'GRD-04: skill correct is capped at attempts');
select is(pg_temp.ts('rg_s2', 11), 'open', 'GRD-04: the next topic opens for the student with the passing attempt');

-- One student, two attempts that both pass.
select is((select count(*)::int from public.attempts where id in (pg_temp.id(104), pg_temp.id(105))
  and meta -> 'report' ->> 'passed' = 'true'), 2, 'GRD-04: both attempts of one student pass');
select is((select quiz_best_score from public.topic_progress where user_id = pg_temp.uid('rg_s3') and topic_id = pg_temp.id(10)),
  90::numeric, 'GRD-04: a regrade never lowers the best score');
select is((select quiz_passed_at from public.topic_progress where user_id = pg_temp.uid('rg_s3') and topic_id = pg_temp.id(10)),
  (select submitted_at from public.attempts where id = pg_temp.id(104)),
  'GRD-04: quiz_passed_at is the submit time of the first attempt processed, set once');
select is((select quiz_last_failed_at from public.topic_progress where user_id = pg_temp.uid('rg_s3') and topic_id = pg_temp.id(10)),
  null::timestamptz, 'GRD-04: quiz_last_failed_at is null when every attempt passes');

-- Already passed: the old failed attempt gains marks, the pass date stays.
select is((select meta -> 'report' ->> 'passed' from public.attempts where id = pg_temp.id(110)), 'true',
  'GRD-04: the old failed attempt of a passed student now reports a pass');
select is((select quiz_passed_at from public.topic_progress where user_id = pg_temp.uid('rg_s8') and topic_id = pg_temp.id(10)),
  (select now() - interval '1 day'), 'GRD-04: an existing quiz_passed_at is never moved');
select is((select quiz_best_score from public.topic_progress where user_id = pg_temp.uid('rg_s8') and topic_id = pg_temp.id(10)),
  80::numeric, 'GRD-04: a higher best score from another attempt stays');

-- Blank, running, practice, other question.
select is((select (is_correct, score_raw)::text from public.attempt_answers aa join public.attempts a on a.id = aa.attempt_id
  where aa.attempt_id = pg_temp.id(106) and aa.question_id = pg_temp.id(41)), '(f,2)', 'GRD-04: a blank answer is never regraded');
select is((select is_correct from public.attempt_answers where attempt_id = pg_temp.id(109) and question_id = pg_temp.id(41)),
  null::boolean, 'GRD-04: a quiz in progress is left alone');
select is((select status::text from public.attempts where id = pg_temp.id(109)), 'in_progress', 'GRD-04: a quiz in progress stays in progress');
select is((select is_correct from public.attempt_answers where attempt_id = pg_temp.id(111) and question_id = pg_temp.id(41)),
  false, 'GRD-04: practice answers are not regraded');
select is((select is_correct from public.attempt_answers where attempt_id = pg_temp.id(112)), false,
  'GRD-04: an answer to another question is untouched');

-- Homework.
select is((select (score_raw, score_pct)::text from public.attempts where id = pg_temp.id(107)), '(2,50.00)', 'GRD-04: homework is recounted');
select is((select meta -> 'report' ->> 'score_pct' from public.attempts where id = pg_temp.id(107)), '50.00',
  'GRD-04: the homework report is rewritten');
select is((select meta -> 'report' ->> 'kind' from public.attempts where id = pg_temp.id(107)), 'homework',
  'GRD-04: the homework report keeps its other fields');
select is((select homework_score from public.topic_progress where user_id = pg_temp.uid('rg_s5') and topic_id = pg_temp.id(10)),
  50::numeric, 'GRD-04: homework_score follows when the attempt is the topic''s attempt');
select is((select homework_score from public.topic_progress where user_id = pg_temp.uid('rg_s6') and topic_id = pg_temp.id(10)),
  40::numeric, 'GRD-04: homework_score is left alone for another attempt');
select is((select (score_raw, score_pct)::text from public.attempts where id = pg_temp.id(108)), '(2,50.00)',
  'GRD-04: that other homework attempt is still recounted');

-- meta.regrade: first marks, last time.
select is((select meta -> 'regrade' -> 'from_raw' from public.attempts where id = pg_temp.id(101)), '2'::jsonb, 'GRD-04: meta.regrade.from_raw');
select is((select (meta -> 'regrade' ->> 'from_pct')::numeric from public.attempts where id = pg_temp.id(101)), 50::numeric,
  'GRD-04: meta.regrade.from_pct');
select ok((select meta -> 'regrade' ->> 'at' is not null from public.attempts where id = pg_temp.id(101)), 'GRD-04: meta.regrade.at is set');
select is((select meta -> 'regrade' from public.attempts where id = pg_temp.id(106)), null::jsonb, 'GRD-04: untouched attempts have no meta.regrade');

-- Review line.
select tests.authenticate_as('rg_s1');
select is((public.get_attempt_review(pg_temp.id(101)) -> 'summary' -> 'regraded' -> 'from_raw'), '2'::jsonb,
  'GRD-04: the review reports the old raw score');
select is(((public.get_attempt_review(pg_temp.id(101)) -> 'summary' -> 'regraded' ->> 'from_pct'))::numeric, 50::numeric,
  'GRD-04: the review reports the old percentage');
select is((select count(*)::int from jsonb_object_keys(public.get_attempt_review(pg_temp.id(101)) -> 'summary' -> 'regraded')), 2,
  'GRD-04: the review reports nothing else about the regrade');
select tests.authenticate_as('rg_s4');
select is(public.get_attempt_review(pg_temp.id(106)) -> 'summary' -> 'regraded', 'null'::jsonb,
  'GRD-04: an attempt that was not regraded has regraded = null');
reset role;

-- ===== Mock =======================================================================================
select tests.authenticate_as('rg_teacher');
select is(public.teacher_regrade_preview(pg_temp.id(51)) -> 'attempts', '4'::jsonb, 'GRD-04: preview counts mock modules, running and finished');
select is(public.teacher_regrade_preview(pg_temp.id(51)) -> 'new_passes', '0'::jsonb, 'GRD-04: a mock never counts as a new pass');
reset role;
-- The score range comes from the new raw total; q51 now right adds one.
select tests.authenticate_as('rg_teacher');
select is(public.teacher_regrade_question(pg_temp.id(51), pg_temp.qversion(51)), '{"students":4,"attempts":4,"new_passes":0}'::jsonb,
  'GRD-04: regrade of a mock question');
reset role;
select is((select (score_raw, score_pct)::text from public.attempts where id = pg_temp.id(711)), '(2,100.00)', 'GRD-04: module 1 is recounted');
select is((select (raw_m1, raw_m2)::text from public.mock_results where group_id = pg_temp.id(701)), '(2,1)',
  'GRD-04: mock_results raw counts follow the modules');
select is((select (est_low, est_high)::text from public.mock_results where group_id = pg_temp.id(701)),
  (select (s.est_low, s.est_high)::text from private.mock_score('M2E', 3) s), 'GRD-04: the range is recomputed on the stored route');
select is((select route from public.mock_results where group_id = pg_temp.id(701)), 'M2E', 'GRD-04: the route in mock_results is kept');
select is((select meta ->> 'route' from public.attempts where id = pg_temp.id(711)), 'M2E', 'GRD-04: the route in module 1 is kept');
select is((select (e ->> 'correct')::int from public.mock_results r, jsonb_array_elements(r.domain_breakdown) e
  where r.group_id = pg_temp.id(701) and e ->> 'domain' = 'Algebra'), 1, 'GRD-04: the domain breakdown is recomputed');
select is((select correct from public.skill_mastery where user_id = pg_temp.uid('rg_mu1') and skill_id = pg_temp.id(30)), 1,
  'GRD-04: skill correct goes up for a finished mock');
select is((select (est_low, est_high)::text from public.mock_results where group_id = pg_temp.id(702)), '(790,800)',
  'GRD-04: a stored range higher than the new one is kept');
select is((select (est_low, est_high)::text from public.mock_results where group_id = pg_temp.id(703)),
  (select (s.est_low, s.est_high)::text from private.mock_score('M2E', 3) s), 'GRD-04: a missing range is filled when the score computes');
select is((select (raw_m1)::text from public.mock_results where group_id = pg_temp.id(702)), '2', 'GRD-04: raw count still goes up when the range is kept');

-- Running mock: module 1 only.
select is((select (score_raw, score_pct)::text from public.attempts where id = pg_temp.id(714)), '(2,100.00)',
  'GRD-04: a running mock module 1 count is corrected');
select is((select meta ->> 'route' from public.attempts where id = pg_temp.id(714)), 'M2E',
  'GRD-04: a running mock keeps its route although the new count reaches the hard threshold');
select is((select count(*)::int from public.mock_results where group_id = pg_temp.id(704)), 0,
  'GRD-04: a running mock gets no result row');
select is((select correct from public.skill_mastery where user_id = pg_temp.uid('rg_mu4') and skill_id = pg_temp.id(30)), 1,
  'GRD-04: mastery of a running mock is applied at its finish, so it is not touched now');

-- ===== Second call, second regrade ================================================================
insert into cx select 'snap1', pg_temp.snap();
select tests.authenticate_as('rg_teacher');
select is(public.teacher_regrade_question(pg_temp.id(41), pg_temp.qversion(41)), '{"students":0,"attempts":0,"new_passes":0}'::jsonb,
  'GRD-04: a second call finds nothing');
reset role;
select is(pg_temp.snap(), (select v from cx where k = 'snap1'), 'GRD-04: a second call changes nothing');
select is((select count(*)::int from public.audit_log where action = 'question.regrade' and entity_id = pg_temp.id(41)), 1,
  'GRD-04: a second call writes no audit row');
insert into cx select 'at1', to_jsonb((select meta -> 'regrade' ->> 'at' from public.attempts where id = pg_temp.id(101)));
-- Later the key of q44 is corrected too: the student answered A.
update private.question_keys set correct_answer = '{"choice":"A"}' where question_id = pg_temp.id(44);
update public.questions set version = version + 1 where id = pg_temp.id(44);
select pg_sleep(0.01);
select tests.authenticate_as('rg_teacher');
select lives_ok($$ select public.teacher_regrade_question(pg_temp.id(44), pg_temp.qversion(44)) $$, 'GRD-04: a second regrade on the same attempt runs');
reset role;
select is((select meta -> 'regrade' -> 'from_raw' from public.attempts where id = pg_temp.id(101)), '2'::jsonb,
  'GRD-04: meta.regrade keeps the first from_raw across regrades');
select is((select (meta -> 'regrade' ->> 'from_pct')::numeric from public.attempts where id = pg_temp.id(101)), 50::numeric,
  'GRD-04: meta.regrade keeps the first from_pct across regrades');
select is((select score_raw from public.attempts where id = pg_temp.id(101)), 4, 'GRD-04: the second regrade adds its mark');
select ok((select (meta -> 'regrade' ->> 'at')::timestamptz from public.attempts where id = pg_temp.id(101))
  > (select (v #>> '{}')::timestamptz from cx where k = 'at1'), 'GRD-04: meta.regrade.at moves to the latest time');
select is((select quiz_best_score from public.topic_progress where user_id = pg_temp.uid('rg_s1') and topic_id = pg_temp.id(10)),
  100::numeric, 'GRD-04: best score goes up again');

-- Never lowers: the key flips back and a regrade finds nothing; marks stay.
update private.question_keys set correct_answer = '{"choice":"B"}' where question_id = pg_temp.id(44);
update public.questions set version = version + 1 where id = pg_temp.id(44);
select tests.authenticate_as('rg_teacher');
select is(public.teacher_regrade_question(pg_temp.id(44), pg_temp.qversion(44)) -> 'attempts', '0'::jsonb,
  'GRD-04: a flipped-back key regrades nothing');
reset role;
select is((select score_raw from public.attempts where id = pg_temp.id(101)), 4, 'GRD-04: marks are never lowered');
select is((select is_correct from public.attempt_answers where attempt_id = pg_temp.id(101) and question_id = pg_temp.id(44)), true,
  'GRD-04: a correct answer is never marked wrong again');

-- The student gets the opposite check: students never reach private helpers.
select tests.authenticate_as('rg_s1');
select throws_ok($$ select * from private.regrade_candidates(pg_temp.id(41)) $$, '42501', null,
  'GRD-04: students cannot call the private candidate query');
reset role;

select * from finish();
rollback;
