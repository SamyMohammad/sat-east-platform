-- GRD-04: regrade submitted attempts after a teacher corrects an answer key. From supabase/templates/rpc.sql.
-- Marks only go up. Quiz, homework and mock-module attempts only; practice and review carry no score.
-- Skill `correct` counts follow; the mastery level is not replayed (it recovers with new answers).
-- Not touched on purpose: attempts.status (so attempts_mastery and analytics_quiz do not fire again) and
-- mock_results inserts (so analytics_mock does not fire again). A new quiz pass legitimately fires the
-- topic step_complete event through analytics_topic_steps.
begin;

-- Grades one answer with the current key. A broken key or an old answer of another shape must not abort
-- the regrade: it just does not count as right.
create or replace function private.regrade_answer_ok(p_question_id uuid, p_answer text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
begin
  return coalesce(private.grade_answer(p_question_id, p_answer), false);
exception when others then
  raise warning 'regrade: question % could not be graded: %', p_question_id, sqlerrm;
  return false;
end;
$$;
revoke all on function private.regrade_answer_ok(uuid, text) from public, anon, authenticated, service_role;

-- Submitted quiz / homework / mock-module answers to the question that are marked wrong, not blank, and
-- right under the current key.
create or replace function private.regrade_candidates(p_question_id uuid)
returns table (attempt_id uuid, user_id uuid, kind public.attempt_kind)
language sql
stable
security definer
set search_path = ''
as $$
  select a.id, a.user_id, a.kind
  from public.attempt_answers aa
  join public.attempts a on a.id = aa.attempt_id
  where aa.question_id = p_question_id
    and aa.is_correct = false
    and a.status = 'submitted'
    and a.kind in ('quiz', 'homework', 'mock_module')
    and pg_catalog.btrim(coalesce(aa.answer ->> 'value', '')) <> ''
    and private.regrade_answer_ok(p_question_id, aa.answer ->> 'value')
$$;
revoke all on function private.regrade_candidates(uuid) from public, anon, authenticated, service_role;

-- Students who would pass a topic quiz for the first time. One count for the preview and the regrade, so
-- they cannot disagree: the stored pass mark of the attempt, the recounted score, and no pass date yet.
create or replace function private.regrade_new_pass_users(p_question_id uuid)
returns table (user_id uuid)
language sql
stable
security definer
set search_path = ''
as $$
  select distinct c.user_id
  from private.regrade_candidates(p_question_id) c
  join public.attempts a on a.id = c.attempt_id and a.kind = 'quiz'
  where not exists (
      select 1 from public.topic_progress tp
      where tp.user_id = a.user_id and tp.topic_id = a.topic_id and tp.quiz_passed_at is not null)
    and coalesce((a.meta -> 'report' ->> 'passed')::boolean, false) = false
    and a.score_total > 0
    and pg_catalog.round(100::numeric * ((
          select pg_catalog.count(*) filter (where x.is_correct) from public.attempt_answers x
          where x.attempt_id = a.id) + 1) / a.score_total, 2)
        >= coalesce((a.meta -> 'report' ->> 'pass_mark')::numeric, private.setting_int('pass_mark'))
$$;
revoke all on function private.regrade_new_pass_users(uuid) from public, anon, authenticated, service_role;

-- Regrades one attempt for one question. The caller holds the question and attempt locks and has just
-- selected the attempt as a candidate.
create or replace function private.regrade_attempt(p_attempt_id uuid, p_question_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_att       public.attempts%rowtype;
  v_raw       int;
  v_total     int;
  v_pct       numeric;
  v_report    jsonb;
  v_pass_mark numeric;
  v_new_pass  boolean := false;
  v_next      jsonb;
  v_needs     boolean;
  v_skills    jsonb;
  v_m1        public.attempts%rowtype;
  v_res       public.mock_results%rowtype;
  v_low       int;
  v_high      int;
  v_break     jsonb;
  v_prev      jsonb;
begin
  select a.* into v_att from public.attempts a
  where a.id = p_attempt_id and a.status = 'submitted' and a.kind in ('quiz', 'homework', 'mock_module')
  for update;
  if not found then
    return;
  end if;
  update public.attempt_answers aa set is_correct = true
  where aa.attempt_id = p_attempt_id and aa.question_id = p_question_id and aa.is_correct = false;
  if not found then
    return;
  end if;

  select pg_catalog.count(*)::int, pg_catalog.count(*) filter (where aa.is_correct)::int into v_total, v_raw
  from public.attempt_questions aq
  join public.attempt_answers aa on aa.attempt_id = aq.attempt_id and aa.question_id = aq.question_id
  where aq.attempt_id = p_attempt_id;
  -- Never lower: an attempt cannot end below the marks it already had.
  v_raw := greatest(v_raw, coalesce(v_att.score_raw, 0));
  v_total := coalesce(v_att.score_total, v_total);
  v_pct := greatest(pg_catalog.round(100::numeric * v_raw / v_total, 2), coalesce(v_att.score_pct, 0));

  v_prev := v_att.meta -> 'regrade';
  update public.attempts a
  set score_raw = v_raw, score_total = v_total, score_pct = v_pct,
      meta = a.meta || pg_catalog.jsonb_build_object('regrade', pg_catalog.jsonb_build_object(
        'from_raw', coalesce(v_prev -> 'from_raw', pg_catalog.to_jsonb(v_att.score_raw)),
        'from_pct', coalesce(v_prev -> 'from_pct', pg_catalog.to_jsonb(v_att.score_pct)),
        'at', pg_catalog.clock_timestamp()))
  where a.id = p_attempt_id;

  if v_att.kind = 'quiz' then
    v_report := coalesce(v_att.meta -> 'report', '{}'::jsonb);
    v_pass_mark := coalesce((v_report ->> 'pass_mark')::numeric, private.setting_int('pass_mark'));
    v_new_pass := v_pct >= v_pass_mark and coalesce((v_report ->> 'passed')::boolean, false) = false;
    select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'code', sk.code, 'name', sk.name, 'correct', sk.correct, 'total', sk.total)
      order by sk.name, sk.code), '[]'::jsonb)
    into v_skills
    from (
      select s.code, s.name, pg_catalog.count(*) filter (where aa.is_correct)::int as correct,
             pg_catalog.count(*)::int as total
      from public.attempt_questions aq
      join public.question_skills qs on qs.question_id = aq.question_id
      join public.skills s on s.id = qs.skill_id
      join public.attempt_answers aa on aa.attempt_id = aq.attempt_id and aa.question_id = aq.question_id
      where aq.attempt_id = p_attempt_id
      group by s.id, s.code, s.name
    ) sk;
    v_report := v_report || pg_catalog.jsonb_build_object(
      'score_raw', v_raw, 'score_total', v_total, 'score_pct', v_pct, 'skills', v_skills);

    insert into public.topic_progress (user_id, topic_id, quiz_best_score)
    values (v_att.user_id, v_att.topic_id, v_pct)
    on conflict (user_id, topic_id) do update
      set quiz_best_score = greatest(public.topic_progress.quiz_best_score, excluded.quiz_best_score);

    if v_new_pass then
      update public.topic_progress tp set quiz_passed_at = coalesce(tp.quiz_passed_at, v_att.submitted_at)
      where tp.user_id = v_att.user_id and tp.topic_id = v_att.topic_id;
      select pg_catalog.jsonb_build_object('id', ts.topic_id, 'title', ts.title) into v_next
      from private.topic_states(v_att.user_id, v_att.course_id) ts
      where ts.pos = (select cur.pos + 1 from private.topic_states(v_att.user_id, v_att.course_id) cur
                      where cur.topic_id = v_att.topic_id)
        and ts.status = 'open';
      select exists (
        select 1 from private.topic_states(v_att.user_id, v_att.course_id) ts
        where ts.pos = (select cur.pos + 1 from private.topic_states(v_att.user_id, v_att.course_id) cur
                        where cur.topic_id = v_att.topic_id)
          and ts.locked_reason = 'needs_access'
      ) into v_needs;
      v_report := (v_report - 'next_needs_access') || pg_catalog.jsonb_build_object(
        'passed', true, 'next_topic', v_next, 'retake_at', null);
      if v_needs then
        v_report := v_report || pg_catalog.jsonb_build_object('next_needs_access', true);
      end if;
    end if;
    update public.attempts a set meta = a.meta || pg_catalog.jsonb_build_object('report', v_report)
    where a.id = p_attempt_id;
    if v_new_pass then
      -- The cooldown follows the latest attempt that is still failed, if any.
      update public.topic_progress tp set quiz_last_failed_at = (
        select max(q.submitted_at) from public.attempts q
        where q.user_id = v_att.user_id and q.topic_id = v_att.topic_id and q.kind = 'quiz'
          and q.status = 'submitted' and coalesce((q.meta -> 'report' ->> 'passed')::boolean, false) = false)
      where tp.user_id = v_att.user_id and tp.topic_id = v_att.topic_id;
    end if;
  elsif v_att.kind = 'homework' then
    v_report := coalesce(v_att.meta -> 'report', '{}'::jsonb) || pg_catalog.jsonb_build_object(
      'score_raw', v_raw, 'score_total', v_total, 'score_pct', v_pct);
    update public.attempts a set meta = a.meta || pg_catalog.jsonb_build_object('report', v_report)
    where a.id = p_attempt_id;
    update public.topic_progress tp set homework_score = greatest(coalesce(tp.homework_score, 0), v_pct)
    where tp.user_id = v_att.user_id and tp.topic_id = v_att.topic_id and tp.homework_attempt_id = p_attempt_id;
  else
    -- Mock module: the count always; the stored result only when the mock has finished. The route is the one
    -- the student sat and is never recomputed.
    select r.* into v_res from public.mock_results r where r.group_id = v_att.mock_attempt_group for update;
    if found then
      select a.* into v_m1 from public.attempts a
      where a.mock_attempt_group = v_att.mock_attempt_group and a.kind = 'mock_module' and a.module_no = 1;
      select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
               'domain', x.domain, 'correct', x.correct, 'total', x.total)
             order by x.domain collate "C"), '[]'::jsonb)
      into v_break
      from (
        select coalesce(d.domain, 'Unclassified') as domain,
               pg_catalog.count(*) filter (where aa.is_correct)::int as correct, pg_catalog.count(*)::int as total
        from public.attempts a
        join public.attempt_answers aa on aa.attempt_id = a.id
        left join lateral (select min(s.domain) as domain from public.question_skills qs
                           join public.skills s on s.id = qs.skill_id
                           where qs.question_id = aa.question_id) d on true
        where a.mock_attempt_group = v_att.mock_attempt_group and a.kind = 'mock_module'
        group by 1
      ) x;
      v_low := v_res.est_low;
      v_high := v_res.est_high;
      begin
        select greatest(coalesce(v_res.est_low, s.est_low), s.est_low),
               greatest(coalesce(v_res.est_high, s.est_high), s.est_high)
        into v_low, v_high
        from private.mock_score(v_res.route,
          greatest(coalesce(v_m1.score_raw, 0), coalesce(v_res.raw_m1, 0))
          + greatest((select m2.score_raw from public.attempts m2
                      where m2.mock_attempt_group = v_att.mock_attempt_group and m2.kind = 'mock_module'
                        and m2.module_no = 2), coalesce(v_res.raw_m2, 0))) s;
      exception when others then
        -- As in finish_mock_module: a scale problem only costs the range; the old one stays.
        v_low := v_res.est_low;
        v_high := v_res.est_high;
        raise warning 'regrade: mock_score failed, range kept: %', sqlerrm;
      end;
      update public.mock_results r
      set raw_m1 = greatest(coalesce(r.raw_m1, 0), coalesce(v_m1.score_raw, 0)),
          raw_m2 = greatest(coalesce(r.raw_m2, 0), coalesce((select m2.score_raw from public.attempts m2
                      where m2.mock_attempt_group = v_att.mock_attempt_group and m2.kind = 'mock_module'
                        and m2.module_no = 2), 0)),
          est_low = v_low, est_high = v_high, domain_breakdown = v_break
      where r.id = v_res.id;
    end if;
  end if;

  -- Skill accuracy. A running mock has not applied its mastery yet (it does so at the finish, from the
  -- corrected marks), so only attempts whose mastery was already counted are bumped.
  if v_att.kind <> 'mock_module' or v_res.id is not null then
    update public.skill_mastery sm set correct = least(sm.attempts, sm.correct + 1)
    from public.question_skills qs
    where qs.question_id = p_question_id and sm.user_id = v_att.user_id and sm.skill_id = qs.skill_id;
  end if;
end;
$$;
revoke all on function private.regrade_attempt(uuid, uuid) from public, anon, authenticated, service_role;

create or replace function public.teacher_regrade_preview(p_question_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_version  int;
  v_students int;
  v_attempts int;
  v_passes   int;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  if not public.is_teacher() then
    raise exception 'forbidden';
  end if;
  if p_question_id is null then
    raise exception 'invalid_input';
  end if;
  select q.version into v_version from public.questions q where q.id = p_question_id;
  if not found then
    raise exception 'invalid_input';
  end if;
  select pg_catalog.count(distinct c.user_id)::int, pg_catalog.count(*)::int into v_students, v_attempts
  from private.regrade_candidates(p_question_id) c;
  select pg_catalog.count(*)::int into v_passes from private.regrade_new_pass_users(p_question_id);
  return pg_catalog.jsonb_build_object('version', v_version, 'students', v_students,
    'attempts', v_attempts, 'new_passes', v_passes);
end;
$$;
revoke execute on function public.teacher_regrade_preview(uuid) from public, anon;
grant execute on function public.teacher_regrade_preview(uuid) to authenticated;

create or replace function public.teacher_regrade_question(p_question_id uuid, p_expected_version int)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_version  int;
  v_ids      uuid[];
  v_id       uuid;
  v_students int;
  v_attempts int;
  v_passes   int;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  if not public.is_teacher() then
    raise exception 'forbidden';
  end if;
  if p_question_id is null then
    raise exception 'invalid_input';
  end if;
  -- Lock order: the question, then its attempts by id. "no key" still excludes teacher_save_question, but
  -- does not block students whose answers reference the question (foreign key share locks).
  select q.version into v_version from public.questions q where q.id = p_question_id for no key update;
  if not found then
    raise exception 'invalid_input';
  end if;
  if v_version is distinct from p_expected_version then
    raise exception 'version_conflict';
  end if;
  -- Both modules of a candidate's mock are locked: finish_mock_module locks module 2 and reads module 1's
  -- score, so without this a mock finishing right now could store the old count for good.
  perform 1 from public.attempts a
  where a.id in (
    select c.attempt_id from private.regrade_candidates(p_question_id) c
    union
    select g.id from private.regrade_candidates(p_question_id) c
    join public.attempts m on m.id = c.attempt_id
    join public.attempts g on g.mock_attempt_group = m.mock_attempt_group and g.kind = 'mock_module'
    where c.kind = 'mock_module')
  order by a.id for update;
  -- Candidates are selected again now that the locks are held.
  select coalesce(pg_catalog.array_agg(c.attempt_id order by c.attempt_id), '{}'),
         pg_catalog.count(distinct c.user_id)::int, pg_catalog.count(*)::int
  into v_ids, v_students, v_attempts
  from private.regrade_candidates(p_question_id) c;
  select pg_catalog.count(*)::int into v_passes from private.regrade_new_pass_users(p_question_id);
  foreach v_id in array v_ids loop
    perform private.regrade_attempt(v_id, p_question_id);
  end loop;
  if v_attempts > 0 then
    insert into public.audit_log (actor, action, entity, entity_id, diff)
    values (auth.uid(), 'question.regrade', 'questions', p_question_id, pg_catalog.jsonb_build_object(
      'students', v_students, 'attempts', v_attempts, 'new_passes', v_passes));
  end if;
  return pg_catalog.jsonb_build_object('students', v_students, 'attempts', v_attempts, 'new_passes', v_passes);
end;
$$;
revoke execute on function public.teacher_regrade_question(uuid, int) from public, anon;
grant execute on function public.teacher_regrade_question(uuid, int) to authenticated;

-- get_attempt_review: copy of 20261212100000_mck04_mock_report.sql; the only change is summary.regraded.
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

commit;
