-- LRN-02 topic page redesign (spec docs/superpowers/specs/2026-12-19-topic-page-redesign-design.md).
-- get_topic gives the student topic page what it needs without client-held thresholds: the next topic,
-- the pass mark and a per-video done flag. Homework stays visible after the quiz is passed.
-- Built from supabase/templates/rpc.sql; each function is copied from its latest migration and only the
-- lines marked "LRN-02" change:
--   public.get_topic, private.staff_topic  20261218110000_crs_staff_preview.sql
--   private.homework_state                 20261102100000_p1_homework.sql
-- private.quiz_state (20261102100000_p1_homework.sql) is NOT replaced. It reads homework_state as a
-- gate only when topic_progress.homework_submitted_at is null, and in that case homework_state still
-- returns 'skipped' for a passed student, so a passed student never gets homework_needed.
--
-- Sections: 1 staff topic | 2 homework state | 3 get_topic.

-- 1. Staff topic: the get_topic shape, plus the new keys (next_topic null, done false) -----------------
create or replace function private.staff_topic(p_topic_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_topic  record;
  v_label  text;
  v_min    int := private.setting_int('practice_min');
  v_notes  jsonb;
  v_videos jsonb;
begin
  if not public.is_teacher() then
    raise exception 'forbidden';
  end if;
  select o.* into v_topic from public.topics t
  cross join lateral private.staff_topic_order(t.course_id) o
  where t.id = p_topic_id and o.topic_id = t.id;
  if not found then
    raise exception 'invalid_input';
  end if;
  v_label := case when v_topic.unit_id is null then v_topic.topic_no::text
                  else v_topic.unit_no || '.' || v_topic.topic_no end;
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('asset_id', a.id, 'title', a.title,
    'subtopic_title', s.title, 'page_count', a.page_count) order by a.sort, a.id), '[]'::jsonb)
  into v_notes from public.topic_assets a left join public.subtopics s on s.id = a.subtopic_id
  where a.topic_id = p_topic_id and a.kind = 'notes' and a.ready;
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'asset_id', a.id, 'title', a.title, 'subtopic_title', s.title, 'duration_s', a.duration_s,
    'provider', a.provider, 'pct', 0, 'last_position_s', 0, 'done', false) order by a.sort, a.id), '[]'::jsonb)
  into v_videos from public.topic_assets a left join public.subtopics s on s.id = a.subtopic_id
  where a.topic_id = p_topic_id and a.kind = 'video' and a.ready;
  return pg_catalog.jsonb_build_object('id', p_topic_id, 'title', v_topic.title, 'slug', v_topic.slug,
    'sort_label', v_label, 'status', 'open', 'preview', true, 'is_draft', v_topic.is_draft,
    'practice', pg_catalog.jsonb_build_object('count', 0, 'min', v_min),
    'quiz', pg_catalog.jsonb_build_object('state', 'available', 'practice_count', 0, 'practice_min', v_min,
      'best_score_pct', null, 'passed', false),
    'videos', v_videos, 'video_done', true, 'notes', v_notes, 'notes_done', true,
    'next_topic', null, 'pass_mark', private.setting_int('pass_mark'));
end;
$$;
revoke all on function private.staff_topic(uuid) from public, anon, authenticated, service_role;

-- 2. Homework state: a passed student who submitted homework still sees it --------------------------
create or replace function private.homework_state(p_uid uuid, p_topic_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_progress public.topic_progress%rowtype;
  v_att public.attempts%rowtype;
  v_total int;
  v_answered int;
begin
  perform private.practice_access(p_uid, p_topic_id);
  select tp.* into v_progress from public.topic_progress tp
  where tp.user_id = p_uid and tp.topic_id = p_topic_id;
  -- LRN-02: a passed student who submitted homework still sees it; quiz_state's gate stays closed
  -- for them because it only consults this function while homework_submitted_at is null.
  if (v_progress.quiz_passed_at is not null and v_progress.homework_submitted_at is null) or not exists (
    select 1 from public.questions q
    where q.topic_id = p_topic_id and q.pool = 'practice' and q.status = 'published'
  ) then
    return pg_catalog.jsonb_build_object('state', 'skipped');
  end if;
  select a.* into v_att from public.attempts a
  where a.user_id = p_uid and a.topic_id = p_topic_id and a.kind = 'homework'
  order by a.started_at, a.id limit 1;
  if found then
    select pg_catalog.count(*)::int, pg_catalog.count(*) filter (where aa.answer ->> 'value' is not null)::int
    into v_total, v_answered from public.attempt_questions aq
    left join public.attempt_answers aa on aa.attempt_id = aq.attempt_id and aa.question_id = aq.question_id
    where aq.attempt_id = v_att.id;
    return pg_catalog.jsonb_build_object(
      'state', case when v_att.status = 'submitted' then 'submitted' else 'in_progress' end,
      'attempt_id', v_att.id, 'score_pct', v_att.score_pct, 'total', v_total, 'answered', v_answered);
  end if;
  if coalesce(v_progress.practice_count, 0) < private.setting_int('practice_min') then
    return pg_catalog.jsonb_build_object('state', 'locked_by_practice');
  end if;
  return pg_catalog.jsonb_build_object('state', 'available');
end;
$fn$;
revoke execute on function private.homework_state(uuid, uuid) from public, anon, authenticated;

-- 3. get_topic with next_topic, pass_mark and videos[].done ---------------------------------------
create or replace function public.get_topic(p_topic_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_uid uuid := auth.uid();
  v_quiz jsonb;
  v_topic record;
  v_label text;
  v_notes jsonb;
  v_videos jsonb;
  v_next jsonb;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if p_topic_id is null then
    raise exception 'invalid_input';
  end if;
  if public.is_teacher() then
    return private.staff_topic(p_topic_id);
  end if;
  perform private.expire_quiz(v_uid, p_topic_id);
  perform private.practice_access(v_uid, p_topic_id);
  v_quiz := private.quiz_state(v_uid, p_topic_id);
  select ts.* into v_topic from public.topics t
  cross join lateral private.topic_states(v_uid, t.course_id) ts
  where t.id = p_topic_id and ts.topic_id = t.id;
  v_label := v_topic.topic_no::text;
  if v_topic.unit_id is not null then
    v_label := v_topic.unit_no || '.' || v_topic.topic_no;
  end if;
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('asset_id', a.id, 'title', a.title,
    'subtopic_title', s.title, 'page_count', a.page_count) order by a.sort, a.id), '[]'::jsonb)
  into v_notes from public.topic_assets a left join public.subtopics s on s.id = a.subtopic_id
  where a.topic_id = p_topic_id and a.kind = 'notes' and a.ready;
  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
    'asset_id',a.id,'title',a.title,'subtopic_title',s.title,'duration_s',a.duration_s,
    'provider',a.provider,'pct',coalesce(p.pct,0),'last_position_s',coalesce(p.last_position_s,0),
    'done',coalesce(p.pct,0) >= private.setting_int('video_done_pct')
    ) order by a.sort,a.id),'[]'::jsonb)
  into v_videos from public.topic_assets a
  left join public.subtopics s on s.id=a.subtopic_id
  left join public.video_progress p on p.asset_id=a.id and p.user_id=v_uid
  where a.topic_id=p_topic_id and a.kind='video' and a.ready;
  -- LRN-02: the next topic in course order, when this student may enter it (open or completed).
  -- A topic that is locked or needs access gives null. The label follows v_label above.
  select pg_catalog.jsonb_build_object('id', n.topic_id, 'title', n.title,
    'sort_label', case when n.unit_id is null then n.topic_no::text else n.unit_no || '.' || n.topic_no end)
  into v_next from public.topics t
  cross join lateral private.topic_states(v_uid, t.course_id) n
  where t.id = p_topic_id and n.pos = v_topic.pos + 1 and n.status in ('open', 'completed');
  return pg_catalog.jsonb_build_object('id', p_topic_id, 'title', v_topic.title, 'slug', v_topic.slug,
    'sort_label', v_label, 'status', v_topic.status,
    'practice', pg_catalog.jsonb_build_object('count', v_quiz -> 'practice_count', 'min', v_quiz -> 'practice_min'),
    'quiz', v_quiz, 'homework', private.homework_state(v_uid, p_topic_id),
    'videos',v_videos,'video_done',private.video_satisfied(v_uid,p_topic_id),
    'notes', v_notes, 'notes_done', private.notes_satisfied(v_uid, p_topic_id),
    'next_topic', v_next, 'pass_mark', private.setting_int('pass_mark'));
end;
$fn$;
revoke execute on function public.get_topic(uuid) from public, anon;
grant execute on function public.get_topic(uuid) to authenticated;
