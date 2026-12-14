-- ANL-01: get_my_skills (copy of 20261203100000) keeps the mock bank out of the totals and stops
-- leaking module 1. From templates/rpc.sql.
-- 1. "X of Y solved" (summary.total / solved, topics[].total / solved) no longer counts pool = 'mock_reserve'.
--    The filter is applied here, not in private.course_questions: private.course_graded_answers joins that
--    helper, so filtering there would also drop mock answers from graded_answers, trend and mastery.
--    Mock answers still feed mastery, graded_answers, recent_*, skills, domains, weak, trend and topic level.
-- 2. recent_* counted a mock_module as soon as it was submitted, before the group had a mock_results row.
--    That revealed the module 1 score (and so the route) during the gap and module 2. It now uses the same
--    kind rule as private.course_graded_answers.
-- Original header follows.
-- ANL-01b: get_my_skills gains chart data, additive only (nothing removed or renamed). From templates/rpc.sql.
-- Built on 20261202100000_anl01_skills_course_map_fields (keeps recent_* / pass_mark / skills[].correct).
-- summary.strong_at (the pass_mark threshold of the strong band), skills[].accuracy / avg_time_ms /
-- history (weekly means, same 8-week window as trend) and a top-level domains[] with the domain band.
-- Aggregates only: no question ids, stems, answers, explanations or keys (CLAUDE.md rule 1);
-- private.question_keys is never read. Thresholds come from settings (rule 5).
begin;

create or replace function public.get_my_skills(p_course_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid        uuid := auth.uid();
  v_enr        public.enrollments%rowtype;
  v_pass       int := private.setting_int('pass_mark');
  v_weak_below int := private.setting_int('mastery_weak_below');
  v_min        int := private.setting_int('mastery_min_attempts');
  v_trend_min  int := private.setting_int('mastery_trend_min_answers');
  v_today      date := (now() at time zone 'UTC')::date;
  v_from       date := date_trunc('week', v_today::timestamp)::date - 49;
  v_total      int;
  v_solved     int;
  v_graded     int;
  v_window     int := private.setting_int('recent_window_days');
  v_recent     int;
  v_recent_ok  int;
  v_skills     jsonb;
  v_weak       jsonb;
  v_trend      jsonb;
  v_topics     jsonb;
  v_domains    jsonb;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if p_course_id is null then
    raise exception 'invalid_input';
  end if;
  if v_pass is null or v_weak_below is null or v_min is null or v_trend_min is null or v_window is null then
    raise exception 'internal';
  end if;

  -- Same not_enrolled / access_expired split as private.practice_access.
  select e.* into v_enr from public.enrollments e
  where e.user_id = v_uid and e.course_id = p_course_id;
  if not found then
    raise exception 'not_enrolled';
  end if;
  if not public.has_access(p_course_id) then
    raise exception 'access_expired';
  end if;

  select count(*)::int into v_total from private.course_questions(p_course_id) cq where cq.pool <> 'mock_reserve';
  select (count(distinct g.question_id) filter (where g.is_correct and cq.pool <> 'mock_reserve'))::int,
         count(*)::int
    into v_solved, v_graded
  from private.course_graded_answers(v_uid, p_course_id) g
  join private.course_questions(p_course_id) cq on cq.question_id = g.question_id;

  -- Graded answers of the last N days: same rows as private.course_graded_answers, filtered on answered_at.
  select count(*)::int, (count(*) filter (where aa.is_correct))::int
    into v_recent, v_recent_ok
  from public.attempt_answers aa
  join public.attempts a on a.id = aa.attempt_id
  join private.course_questions(p_course_id) cq on cq.question_id = aa.question_id
  where a.user_id = v_uid
    and aa.is_correct is not null
    and (a.kind in ('practice', 'review')
         or (a.kind in ('quiz', 'homework') and a.status = 'submitted')
         or (a.kind = 'mock_module' and a.status = 'submitted'
             and exists (select 1 from public.mock_results r
                         where r.group_id = a.mock_attempt_group and r.user_id = a.user_id)))
    and aa.answered_at >= now() - make_interval(days => v_window);

  select coalesce(jsonb_agg(jsonb_build_object(
           'code', r.code, 'name', r.name, 'domain', r.domain,
           'mastery', r.mastery, 'attempts', r.attempts, 'band', r.band,
           'correct', coalesce(m.correct, 0),
           'accuracy', case when m.attempts > 0 then round(m.correct::numeric * 100 / m.attempts, 1) end,
           'avg_time_ms', m.avg_time_ms,
           'history', h.points)
         order by r.domain, r.name), '[]'::jsonb)
    into v_skills
  from private.course_skill_rows(v_uid, p_course_id) r
  left join public.skill_mastery m on m.skill_id = r.skill_id and m.user_id = v_uid
  cross join lateral (
    select case when count(*) < 2 then '[]'::jsonb
                else jsonb_agg(jsonb_build_object('week_start', w.week_start, 'mastery', w.mastery)
                               order by w.week_start) end as points
    from (
      select date_trunc('week', d.day::timestamp)::date as week_start, round(avg(d.mastery), 1) as mastery
      from public.skill_mastery_daily d
      where d.user_id = v_uid and d.skill_id = r.skill_id and d.day >= v_from
      group by 1
    ) w
  ) h;

  -- Domains: mean mastery of the practised skills, band by the same rule as topics, and coverage.
  select coalesce(jsonb_agg(jsonb_build_object(
           'domain', dm.domain, 'mean', round(dm.mean, 1),
           'band', private.mastery_band(dm.mean, coalesce(dm.att, 0), v_weak_below, v_min, v_pass),
           'practised', dm.practised, 'total', dm.total)
         order by dm.domain), '[]'::jsonb)
    into v_domains
  from (
    select r.domain,
           avg(r.mastery) filter (where r.attempts > 0) as mean,
           sum(r.attempts)::int as att,
           (count(*) filter (where r.attempts > 0))::int as practised,
           count(*)::int as total
    from private.course_skill_rows(v_uid, p_course_id) r
    group by r.domain
  ) dm;

  -- Up to three lowest weak skills; the target topic is the course topic with most practice
  -- questions for the skill (any pool as a fallback, then course order).
  select coalesce(jsonb_agg(jsonb_build_object(
           'code', w.code, 'name', w.name, 'mastery', w.mastery,
           'topic_id', w.topic_id, 'topic_title', w.topic_title)
         order by w.mastery, w.name), '[]'::jsonb)
    into v_weak
  from (
    select sk.code, sk.name, sk.mastery, wt.topic_id, wt.topic_title
    from (select r.* from private.course_skill_rows(v_uid, p_course_id) r
          where r.band = 'weak' order by r.mastery, r.name limit 3) sk
    join lateral (
      select t.id as topic_id, t.title as topic_title
      from private.course_questions(p_course_id) cq
      join public.question_skills qs on qs.question_id = cq.question_id and qs.skill_id = sk.skill_id
      join public.topics t on t.id = cq.topic_id
      join public.units u on u.id = t.unit_id
      group by t.id, t.title, u.sort, t.sort
      order by count(*) filter (where cq.pool = 'practice') desc, count(*) desc, u.sort, t.sort, t.id
      limit 1
    ) wt on true
  ) w;

  -- Weekly mean of the student's daily rows for this course's skills, last 8 weeks.
  -- Empty when there are too few graded answers or fewer than two weeks of points.
  with wk as (
    select date_trunc('week', d.day::timestamp)::date as week_start, round(avg(d.mastery), 1) as mastery
    from public.skill_mastery_daily d
    where d.user_id = v_uid
      and d.skill_id in (select r.skill_id from private.course_skill_rows(v_uid, p_course_id) r)
      and d.day >= v_from
    group by 1
  )
  select case when v_graded < v_trend_min or count(*) < 2 then '[]'::jsonb
              else jsonb_agg(jsonb_build_object('week_start', wk.week_start, 'mastery', wk.mastery)
                             order by wk.week_start) end
    into v_trend
  from wk;

  -- Topics: solved / total and the band of the mean mastery of the skills tagged on the topic.
  with cq as (select * from private.course_questions(p_course_id)),
  solved as (select distinct g.question_id from private.course_graded_answers(v_uid, p_course_id) g where g.is_correct),
  counts as (
    select cq.topic_id, count(*)::int as total,
           (count(*) filter (where cq.question_id in (select s.question_id from solved s)))::int as solved
    from cq where cq.pool <> 'mock_reserve' group by cq.topic_id
  ),
  topic_skills as (
    select cq.topic_id, qs.skill_id
    from cq join public.question_skills qs on qs.question_id = cq.question_id
    group by cq.topic_id, qs.skill_id
  ),
  topic_mastery as (
    select ts.topic_id, avg(m.mastery) as mean, sum(m.attempts)::int as att
    from topic_skills ts
    join public.skill_mastery m on m.skill_id = ts.skill_id and m.user_id = v_uid
    group by ts.topic_id
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'topic_id', t.id, 'title', t.title, 'unit_title', u.title,
           'solved', c.solved, 'total', c.total,
           'level', private.mastery_band(tm.mean, coalesce(tm.att, 0), v_weak_below, v_min, v_pass))
         order by u.sort, t.sort, t.id), '[]'::jsonb)
    into v_topics
  from public.topics t
  join public.units u on u.id = t.unit_id
  join counts c on c.topic_id = t.id
  left join topic_mastery tm on tm.topic_id = t.id;

  return jsonb_build_object(
    'summary', jsonb_build_object('solved', coalesce(v_solved, 0), 'total', v_total,
                                  'graded_answers', coalesce(v_graded, 0), 'trend_min_answers', v_trend_min,
                                  'recent_answers', coalesce(v_recent, 0), 'recent_correct', coalesce(v_recent_ok, 0),
                                  'recent_window_days', v_window, 'pass_mark', v_pass,
                                  'strong_at', v_pass),
    'skills', v_skills,
    'domains', v_domains,
    'weak', v_weak,
    'trend', v_trend,
    'topics', v_topics);
end;
$$;

revoke execute on function public.get_my_skills(uuid) from public, anon;
grant execute on function public.get_my_skills(uuid) to authenticated;

commit;
