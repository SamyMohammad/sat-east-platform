-- AUTH-04: the server can enforce the device limit (docs/07 §8). Deploy-safe: while
-- settings.device_header_required stays false, a request with no x-device-id header still passes.
-- A header that names a revoked or unknown device now fails with device_revoked in the question
-- paths, and a student can no longer read devices.device_fingerprint.
--
-- Each function below is a copy of its latest body; the only addition is the device check.
--   private.practice_access  <- 20261105100000_crs06_free_preview.sql
--   private.mock_session     <- 20261113100100_mck03_mock_engine.sql
--   public.get_attempt_review <- 20261220100000_grd04_regrade.sql (check after not_authenticated)
-- save_answer and submit_attempt are unchanged on purpose: a started mock always ends.

-- 1. practice_access: covers get_practice_questions, check_practice_answer, start_quiz,
-- start_homework, get_topic, notes and the other student paths that call it.
-- Free-preview topics are included on purpose (video_playback_grant already does the same).
create or replace function private.practice_access(p_uid uuid, p_topic_id uuid)
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_course_id uuid;
  v_enr       public.enrollments%rowtype;
  v_status    text;
begin
  if not private.device_allowed() then
    raise exception 'device_revoked';
  end if;
  select t.course_id into v_course_id
  from public.topics t
  join public.courses c on c.id = t.course_id
  where t.id = p_topic_id and t.is_published and c.is_published;
  if not found then
    raise exception 'invalid_input';
  end if;

  select e.* into v_enr
  from public.enrollments e
  where e.user_id = p_uid and e.course_id = v_course_id;
  if not found then
    if exists (select 1 from public.topics t where t.id = p_topic_id and t.is_free_preview) then
      return v_course_id;
    end if;
    raise exception 'not_enrolled';
  end if;
  if v_enr.status <> 'active' or v_enr.expires_at <= now() then
    raise exception 'access_expired';
  end if;

  select ts.status into v_status
  from private.topic_states(p_uid, v_course_id) ts
  where ts.topic_id = p_topic_id;
  if v_status is distinct from 'open' and v_status is distinct from 'completed' then
    raise exception 'topic_locked';
  end if;

  return v_course_id;
end;
$$;

revoke execute on function private.practice_access(uuid, uuid) from public, anon, authenticated;

-- 2. mock_session: covers start_mock, get_mock_session and start_mock_module2.
create or replace function private.mock_session(p_uid uuid, p_group uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_stage jsonb;
  v_att   public.attempts%rowtype;
begin
  if not private.device_allowed() then
    raise exception 'device_revoked';
  end if;
  -- Moved from the declare block so the device check runs first.
  v_stage := private.mock_stage(p_uid, p_group);
  if v_stage ->> 'stage' <> 'module' then
    return v_stage;
  end if;
  select a.* into v_att from public.attempts a
  where a.mock_attempt_group = p_group and a.user_id = p_uid and a.kind = 'mock_module'
    and a.module_no = (v_stage ->> 'module_no')::int;
  return private.mock_module_payload(v_att);
end;
$$;

revoke execute on function private.mock_session(uuid, uuid) from public, anon, authenticated;

-- 3. get_attempt_review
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
  if not private.device_allowed() then
    raise exception 'device_revoked';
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
    'passed', case when v_att.kind = 'quiz' then v_report -> 'passed' else 'null'::jsonb end, 'keys_visible', v_keys_visible, 'skills', v_skills,
    -- GRD-04: the marks before a key fix, or null. Nothing else of meta is returned.
    'regraded', case when v_att.meta -> 'regrade' is null then 'null'::jsonb
      else pg_catalog.jsonb_build_object('from_raw', v_att.meta -> 'regrade' -> 'from_raw',
                                         'from_pct', v_att.meta -> 'regrade' -> 'from_pct') end);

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

-- 4. devices: a student keeps id, label, platform and the dates, but not the install id.
-- Same pattern as orders and topic_assets (20261007003820_f2_rls_policies.sql). RLS still limits
-- rows to the owner; the teacher RPCs and register-device run as the function owner.
revoke select on public.devices from authenticated;
grant select (id, user_id, platform, label, last_seen_at, revoked_at, created_at)
  on public.devices to authenticated;
