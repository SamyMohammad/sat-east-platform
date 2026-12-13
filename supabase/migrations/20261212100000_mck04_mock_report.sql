-- MCK-04: mock score report. From templates/rpc.sql.
-- 1. get_attempt_review (copy of 20261104100000) also reads an own mock_module attempt, but only once
--    its group has a mock_results row (the mock is finished). An unfinished mock answers invalid_input,
--    the same as an unknown id, so nothing about route, score or keys is revealed (docs/08 §2.1).
--    Same JSON shape; meta is never returned (it holds blueprint, route and gap_until).
-- 2. get_mock_hub (copy of 20261120100000 section 3) gains group_id per form, set only when finished.
create or replace function public.get_attempt_review(p_attempt_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_uid uuid := auth.uid();
  v_att public.attempts%rowtype;
  v_keys_visible boolean;
  v_report jsonb;
  v_summary jsonb;
  v_skills jsonb;
  v_questions jsonb;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if p_attempt_id is null then
    raise exception 'invalid_input';
  end if;

  select a.* into v_att from public.attempts a where a.id = p_attempt_id;
  if not found or v_att.kind not in ('quiz', 'homework', 'mock_module') then
    raise exception 'invalid_input';
  end if;
  if v_att.user_id <> v_uid then
    raise exception 'forbidden';
  end if;
  if v_att.kind = 'mock_module' and not exists (
    select 1 from public.mock_results r
    where r.group_id = v_att.mock_attempt_group and r.user_id = v_uid) then
    raise exception 'invalid_input';  -- unfinished mock: same answer as an unknown attempt
  end if;
  if v_att.status <> 'submitted' then
    raise exception 'attempt_not_submitted';
  end if;

  select v_att.kind in ('homework', 'mock_module') or exists (select 1 from public.topic_progress tp
    where tp.user_id = v_uid and tp.topic_id = v_att.topic_id and tp.quiz_passed_at is not null)
  into v_keys_visible;
  select coalesce(jsonb_agg(jsonb_build_object(
    'code', sk.code, 'name', sk.name, 'correct', sk.correct, 'total', sk.total)
    order by sk.name, sk.code), '[]'::jsonb)
  into v_skills
  from (
    select s.code, s.name, count(*) filter (where aa.is_correct)::int as correct,
           count(*)::int as total
    from public.attempt_questions aq
    join public.question_skills qs on qs.question_id = aq.question_id
    join public.skills s on s.id = qs.skill_id
    left join public.attempt_answers aa
      on aa.attempt_id = aq.attempt_id and aa.question_id = aq.question_id
    where aq.attempt_id = p_attempt_id
    group by s.id, s.code, s.name
  ) sk;

  v_report := case when v_att.kind = 'mock_module'
    then pg_catalog.jsonb_build_object('score_raw', v_att.score_raw,
           'score_total', v_att.score_total, 'score_pct', v_att.score_pct)
    else v_att.meta -> 'report' end;
  v_summary := pg_catalog.jsonb_build_object(
    'score_raw', v_report -> 'score_raw', 'score_total', v_report -> 'score_total',
    'score_pct', v_report -> 'score_pct', 'pass_mark', case when v_att.kind = 'quiz' then v_report -> 'pass_mark' else 'null'::jsonb end,
    'passed', case when v_att.kind = 'quiz' then v_report -> 'passed' else 'null'::jsonb end, 'keys_visible', v_keys_visible, 'skills', v_skills);

  select coalesce(pg_catalog.jsonb_agg(
    pg_catalog.jsonb_build_object(
      'id', q.id, 'type', q.type, 'stem_md', q.stem_md,
      'choices', coalesce((
        select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('label', c.label, 'body_md', c.body_md) order by c.label)
        from public.question_choices c where c.question_id = q.id), '[]'::jsonb),
      'my_answer', aa.answer ->> 'value', 'is_correct', coalesce(aa.is_correct, false),
      'time_ms', coalesce(aa.time_ms, 0),
      'skills', coalesce((
        select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('code', s.code, 'name', s.name) order by s.code, s.id)
        from public.question_skills qs join public.skills s on s.id = qs.skill_id
        where qs.question_id = q.id), '[]'::jsonb))
    || case when v_keys_visible then pg_catalog.jsonb_build_object(
      'key', case when q.type = 'mcq'
        then pg_catalog.jsonb_build_object('choice', k.correct_answer ->> 'choice')
        else pg_catalog.jsonb_build_object('text', k.correct_answer -> 'accepted' ->> 0) end,
      'explanation_md', k.explanation_md)
      else '{}'::jsonb end
    order by aq.position), '[]'::jsonb)
  into v_questions
  from public.attempt_questions aq
  join public.questions q on q.id = aq.question_id
  left join public.attempt_answers aa on aa.attempt_id = aq.attempt_id and aa.question_id = aq.question_id
  left join private.question_keys k on v_keys_visible and k.question_id = q.id
  where aq.attempt_id = p_attempt_id;

  return pg_catalog.jsonb_build_object('summary', v_summary, 'questions', v_questions);
end;
$fn$;
revoke execute on function public.get_attempt_review(uuid) from public, anon;
grant execute on function public.get_attempt_review(uuid) to authenticated;

create or replace function public.get_mock_hub(p_course_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid    uuid := auth.uid();
  v_set    int;
  v_tpl    uuid;
  v_passed int;
  v_total  int;
  v_forms  jsonb;
  v_active uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  perform private.hit_rate_limit('get_mock_hub:' || v_uid, private.setting_int('rate_start_per_min'), 60);
  if p_course_id is null then
    raise exception 'invalid_input';
  end if;
  perform private.mock_tick(v_uid);
  select m1.mock_attempt_group into v_active from public.attempts m1
  where m1.user_id = v_uid and m1.kind = 'mock_module' and m1.module_no = 1 and m1.course_id = p_course_id
    and not exists (select 1 from public.mock_results r where r.group_id = m1.mock_attempt_group)
  order by m1.started_at desc limit 1;
  if v_active is null then
    v_set := private.mock_enrolment(v_uid, p_course_id);
  else
    select e.mock_set_no into v_set from public.enrollments e where e.user_id = v_uid and e.course_id = p_course_id;
  end if;
  v_tpl := private.mock_template_for(p_course_id);
  v_passed := private.mock_passed_topics(v_uid, p_course_id);
  v_total := private.mock_total_topics(p_course_id);
  select coalesce(jsonb_agg(jsonb_build_object(
      'form_no', f.form_no, 'k', f.k, 'need', private.mock_unlock_need(f.k, p_course_id),
      'state', case when m1.id is null then case when v_passed >= private.mock_unlock_need(f.k, p_course_id)
                                                 then 'available' else 'locked' end
                    when r.id is not null then 'finished' else 'in_progress' end,
      'group_id', case when r.id is not null then m1.mock_attempt_group end) order by f.k), '[]'::jsonb)
  into v_forms
  from private.mock_forms_for(v_tpl, v_set) f
  left join public.attempts m1 on m1.user_id = v_uid and m1.mock_form_id = f.m1_form_id
                              and m1.kind = 'mock_module' and m1.module_no = 1
  left join public.mock_results r on r.group_id = m1.mock_attempt_group and r.user_id = v_uid;
  return jsonb_build_object('passed_topics', v_passed, 'total_topics', v_total, 'forms', v_forms,
                            'active_group', v_active);
end;
$$;
revoke execute on function public.get_mock_hub(uuid) from public, anon;
grant execute on function public.get_mock_hub(uuid) to authenticated;
