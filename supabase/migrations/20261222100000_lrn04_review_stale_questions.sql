-- LRN-04: a review whose unanswered question was retired is abandoned and redrawn.
-- Same body as 20261018200000_lrn04_review_set.sql plus the stale-question check.
create or replace function public.start_review(p_topic_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_course uuid;
  v_status jsonb;
  v_attempt uuid;
  v_source uuid;
  v_skills uuid[];
  v_skill uuid;
  v_ids uuid[] := array[]::uuid[];
  v_pick uuid[];
  v_per int := private.setting_int('review_per_skill');
  v_max int := private.setting_int('review_max');
  v_target int;
  v_questions jsonb;
  v_answered jsonb;
  v_resume boolean;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  perform private.hit_rate_limit('start_review:' || v_uid, private.setting_int('rate_start_per_min'), 60);
  if p_topic_id is null then
    raise exception 'invalid_input';
  end if;
  v_course := private.practice_access(v_uid, p_topic_id);
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('review:' || v_uid::text || p_topic_id::text, 0));
  perform private.expire_quiz(v_uid, p_topic_id);
  v_status := private.review_status(v_uid, p_topic_id);
  if not (v_status ->> 'required')::boolean then
    raise exception 'invalid_input';
  end if;

  select a.id into v_attempt from public.attempts a
  where a.id = (v_status ->> 'attempt_id')::uuid and a.status = 'in_progress'
  for update;
  v_resume := found;
  -- A question retired or moved since the draw can never be answered; draw a fresh set.
  if v_resume and exists (
    select 1 from public.attempt_questions aq
    where aq.attempt_id = v_attempt
      and not exists (select 1 from public.questions q
        where q.id = aq.question_id and q.pool = 'practice' and q.status = 'published' and q.topic_id = p_topic_id)
      and not exists (select 1 from public.attempt_answers aa
        where aa.attempt_id = aq.attempt_id and aa.question_id = aq.question_id
          and (aa.is_correct is true
            or pg_catalog.jsonb_array_length(coalesce(aa.answer -> 'tries', '[]'::jsonb)) >= 2))
  ) then
    update public.attempts set status = 'abandoned' where id = v_attempt;
    v_resume := false;
  end if;
  if not v_resume then
    v_status := private.review_status(v_uid, p_topic_id);
    if not (v_status ->> 'required')::boolean then
      raise exception 'invalid_input';
    end if;
    select a.id into v_source from public.attempts a
    where a.user_id = v_uid and a.topic_id = p_topic_id and a.kind = 'quiz' and a.status = 'submitted'
    order by a.submitted_at desc, a.id desc limit 1;
    if not found then
      raise exception 'invalid_input';
    end if;

    select coalesce(pg_catalog.array_agg(distinct qs.skill_id order by qs.skill_id), array[]::uuid[]) into v_skills
    from public.attempt_answers aa
    join public.question_skills qs on qs.question_id = aa.question_id
    where aa.attempt_id = v_source and aa.is_correct is false;
    -- Untagged misses still get a topic-pool batch (spec §7 fallback).
    v_target := least(v_max, v_per * greatest(pg_catalog.cardinality(v_skills), 1));
    foreach v_skill in array v_skills loop
      select coalesce(pg_catalog.array_agg(d.id), array[]::uuid[]) into v_pick
      from (
        select q.id from public.questions q
        left join public.question_exposure x on x.question_id = q.id and x.user_id = v_uid
        where q.topic_id = p_topic_id and q.pool = 'practice' and q.status = 'published'
          and not (q.id = any(v_ids))
          and exists (select 1 from public.question_skills qs where qs.question_id = q.id and qs.skill_id = v_skill)
        order by (x.question_id is null) desc, pg_catalog.random()
        limit least(v_per, v_target - pg_catalog.cardinality(v_ids))
      ) d;
      v_ids := v_ids || v_pick;
      exit when pg_catalog.cardinality(v_ids) >= v_target;
    end loop;

    select coalesce(pg_catalog.array_agg(d.id), array[]::uuid[]) into v_pick
    from (
      select q.id from public.questions q
      left join public.question_exposure x on x.question_id = q.id and x.user_id = v_uid
      where q.topic_id = p_topic_id and q.pool = 'practice' and q.status = 'published'
        and not (q.id = any(v_ids))
      order by (x.question_id is null) desc, pg_catalog.random()
      limit v_target - pg_catalog.cardinality(v_ids)
    ) d;
    v_ids := v_ids || v_pick;
    if pg_catalog.cardinality(v_ids) = 0 then
      raise exception 'pool_exhausted';
    end if;

    insert into public.attempts (user_id, kind, course_id, topic_id, meta)
    values (v_uid, 'review', v_course, p_topic_id, pg_catalog.jsonb_build_object('source_attempt_id', v_source))
    returning id into v_attempt;
    insert into public.attempt_questions (attempt_id, question_id, position)
    select v_attempt, q.id, q.pos from pg_catalog.unnest(v_ids) with ordinality q(id, pos);
    insert into public.question_exposure (user_id, question_id)
    select v_uid, aq.question_id from public.attempt_questions aq where aq.attempt_id = v_attempt
    on conflict (user_id, question_id) do nothing;
  end if;

  select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'id', q.id, 'type', q.type, 'difficulty', q.difficulty, 'stem_md', q.stem_md,
    'choices', coalesce((select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('label', c.label, 'body_md', c.body_md) order by c.label)
      from public.question_choices c where c.question_id = q.id), '[]'::jsonb)) order by aq.position)
  into v_questions from public.attempt_questions aq join public.questions q on q.id = aq.question_id
  where aq.attempt_id = v_attempt;
  select coalesce(pg_catalog.jsonb_agg(aq.question_id order by aq.position), '[]'::jsonb) into v_answered
  from public.attempt_questions aq join public.attempt_answers aa on aa.attempt_id = aq.attempt_id and aa.question_id = aq.question_id
  where aq.attempt_id = v_attempt and (aa.is_correct is true
    or pg_catalog.jsonb_array_length(coalesce(aa.answer -> 'tries', '[]'::jsonb)) >= 2);
  return pg_catalog.jsonb_build_object('attempt_id', v_attempt, 'rep_target', pg_catalog.jsonb_array_length(v_questions),
    'questions', v_questions, 'answered', v_answered);
end;
$$;
revoke execute on function public.start_review(uuid) from public, anon;
grant execute on function public.start_review(uuid) to authenticated;
