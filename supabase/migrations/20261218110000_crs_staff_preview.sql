-- Staff course preview (lane C, spec docs/superpowers/specs/2026-12-16-staff-course-preview-design.md).
-- Teachers open any course, published or not, as a student sees it: every topic open, drafts marked,
-- videos and notes readable, and nothing recorded. Built from supabase/templates/rpc.sql.
--
-- get_course_map (slug), get_topic, video_playback_grant, save_video_progress and mark_notes_opened are
-- copied from their latest migrations; only the teacher branch near the top of each changes:
--   get_course_map       20261202100000_anl01_skills_course_map_fields.sql
--   get_topic            20261105100000_crs06_free_preview.sql
--   video_playback_grant 20261120110000_vid01_remove_youtube.sql
--   save_video_progress  20261030100000_l2a_video.sql
--   mark_notes_opened    20261027100000_l3_notes.sql
-- Practice, homework, quiz and mock stay student-only (their start RPCs check the enrolment); the app
-- hides them in preview.
--
-- Sections: 1 topic order | 2 staff map | 3 staff topic | 4 copied RPCs.

-- 1. Every topic of a course in course order (as private.topic_states, drafts included) --------------
create or replace function private.staff_topic_order(p_course_id uuid)
returns table (topic_id uuid, unit_id uuid, unit_title text, title text, slug text, is_free_preview boolean,
               is_draft boolean, pos int, unit_no int, topic_no int)
language sql
stable
security definer
set search_path = ''
as $$
  select t.id, t.unit_id, u.title, t.title, t.slug, t.is_free_preview, not t.is_published,
         (row_number() over (order by (t.unit_id is null), u.sort, u.title, t.unit_id, t.sort, t.title, t.id))::int,
         (dense_rank() over (partition by (t.unit_id is null) order by u.sort, u.title, t.unit_id))::int,
         (row_number() over (partition by t.unit_id order by t.sort, t.title, t.id))::int
  from public.topics t
  left join public.units u on u.id = t.unit_id
  where t.course_id = p_course_id;
$$;
revoke all on function private.staff_topic_order(uuid) from public, anon, authenticated, service_role;

-- 2. Staff map: the get_course_map shape with access 'staff' -----------------------------------------
create or replace function private.staff_course_map(p_slug text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_course public.courses%rowtype;
  v_units  jsonb;
begin
  if not public.is_teacher() then
    raise exception 'forbidden';
  end if;
  select c.* into v_course from public.courses c where c.slug = p_slug;
  if not found then
    raise exception 'invalid_input';
  end if;
  with grouped as (
    select o.unit_id, o.unit_title, min(o.pos) as first_pos,
           pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
             'id', o.topic_id, 'slug', o.slug, 'title', o.title,
             'sort_label', case when o.unit_id is null then o.topic_no::text else o.unit_no || '.' || o.topic_no end,
             'is_free_preview', o.is_free_preview, 'is_draft', o.is_draft,
             'status', 'open', 'locked_reason', null, 'after_title', null, 'best_score_pct', null
           ) order by o.pos) as topics
    from private.staff_topic_order(v_course.id) o
    group by o.unit_id, o.unit_title
  )
  select coalesce((select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('title', g.unit_title, 'topics', g.topics)
                     order by g.first_pos) from grouped g), '[]'::jsonb)
  into v_units;
  return pg_catalog.jsonb_build_object(
    'access', 'staff',
    'course', pg_catalog.jsonb_build_object('id', v_course.id, 'slug', v_course.slug, 'title', v_course.title),
    'continue', null, -- no current topic: the teacher has no progress
    'units', v_units);
end;
$$;
revoke all on function private.staff_course_map(text) from public, anon, authenticated, service_role;

-- 3. Staff topic: the get_topic shape, nothing gated, no progress, no homework ------------------------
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
    'provider', a.provider, 'pct', 0, 'last_position_s', 0) order by a.sort, a.id), '[]'::jsonb)
  into v_videos from public.topic_assets a left join public.subtopics s on s.id = a.subtopic_id
  where a.topic_id = p_topic_id and a.kind = 'video' and a.ready;
  return pg_catalog.jsonb_build_object('id', p_topic_id, 'title', v_topic.title, 'slug', v_topic.slug,
    'sort_label', v_label, 'status', 'open', 'preview', true, 'is_draft', v_topic.is_draft,
    'practice', pg_catalog.jsonb_build_object('count', 0, 'min', v_min),
    'quiz', pg_catalog.jsonb_build_object('state', 'available', 'practice_count', 0, 'practice_min', v_min,
      'best_score_pct', null, 'passed', false),
    'videos', v_videos, 'video_done', true, 'notes', v_notes, 'notes_done', true);
end;
$$;
revoke all on function private.staff_topic(uuid) from public, anon, authenticated, service_role;

-- 4. Copied RPCs with the teacher branch -------------------------------------------------------------
create or replace function public.get_course_map(p_slug text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid    uuid := auth.uid();
  v_course public.courses%rowtype;
  v_enr    public.enrollments%rowtype;
  v_units  jsonb;
  v_cont   jsonb;
  v_access text := 'full';
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  -- Staff preview: a teacher opening a course by slug sees every topic, open, with no progress.
  if p_slug is not null and public.is_teacher() then
    return private.staff_course_map(p_slug);
  end if;

  if p_slug is not null then
    select c.* into v_course
    from public.courses c
    where c.slug = p_slug and c.is_published;
    if not found then
      raise exception 'invalid_input';
    end if;

    select e.* into v_enr
    from public.enrollments e
    where e.user_id = v_uid and e.course_id = v_course.id;
    if not found then
      v_access := 'preview';
    end if;
  else
    -- Slice assumption: one enrolment. Latest of any status, so an ended one reports access_expired.
    select e.* into v_enr
    from public.enrollments e
    where e.user_id = v_uid
    order by e.starts_at desc, e.created_at desc, e.id
    limit 1;
    if not found then
      raise exception 'not_enrolled';
    end if;

    select c.* into v_course
    from public.courses c
    where c.id = v_enr.course_id and c.is_published;
    if not found then
      raise exception 'invalid_input';
    end if;
  end if;

  if v_access = 'full' and (v_enr.status <> 'active' or v_enr.expires_at <= now()) then
    raise exception 'access_expired';
  end if;

  with shaped as (
    select ts.*,
           case when v_access = 'full' then round(tp.quiz_best_score)::int end as best_score
    from private.topic_states(v_uid, v_course.id) ts
    left join public.topic_progress tp on tp.topic_id = ts.topic_id and tp.user_id = v_uid
  ),
  grouped as (
    select s.unit_id, s.unit_title, min(s.pos) as first_pos,
           jsonb_agg(
             jsonb_build_object(
               'id', s.topic_id,
               'slug', s.slug,
               'title', s.title,
               'sort_label', case when s.unit_id is null then s.topic_no::text
                                  else s.unit_no || '.' || s.topic_no end,
               'is_free_preview', s.is_free_preview,
               'status', s.status,
               'locked_reason', s.locked_reason,
               'after_title', s.after_title,
               'best_score_pct', s.best_score
             ) order by s.pos
           ) as topics
    from shaped s
    group by s.unit_id, s.unit_title
  )
  select
    coalesce((select jsonb_agg(
                jsonb_build_object('title', g.unit_title, 'topics', g.topics) order by g.first_pos)
              from grouped g), '[]'::jsonb),
    (select jsonb_build_object('topic_id', s.topic_id, 'slug', s.slug, 'title', s.title, 'unit_title', s.unit_title)
     from shaped s
     where s.status = 'open'
     order by s.pos
     limit 1)
  into v_units, v_cont;

  return jsonb_build_object(
    'access',   v_access,
    'course',   jsonb_build_object('id', v_course.id, 'slug', v_course.slug, 'title', v_course.title),
    'continue', v_cont,
    'units',    v_units
  );
end;
$$;

revoke execute on function public.get_course_map(text) from public, anon;
grant execute on function public.get_course_map(text) to authenticated;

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
    'provider',a.provider,'pct',coalesce(p.pct,0),'last_position_s',coalesce(p.last_position_s,0)
    ) order by a.sort,a.id),'[]'::jsonb)
  into v_videos from public.topic_assets a
  left join public.subtopics s on s.id=a.subtopic_id
  left join public.video_progress p on p.asset_id=a.id and p.user_id=v_uid
  where a.topic_id=p_topic_id and a.kind='video' and a.ready;
  return pg_catalog.jsonb_build_object('id', p_topic_id, 'title', v_topic.title, 'slug', v_topic.slug,
    'sort_label', v_label, 'status', v_topic.status,
    'practice', pg_catalog.jsonb_build_object('count', v_quiz -> 'practice_count', 'min', v_quiz -> 'practice_min'),
    'quiz', v_quiz, 'homework', private.homework_state(v_uid, p_topic_id),
    'videos',v_videos,'video_done',private.video_satisfied(v_uid,p_topic_id),
    'notes', v_notes, 'notes_done', private.notes_satisfied(v_uid, p_topic_id));
end;
$fn$;
revoke execute on function public.get_topic(uuid) from public, anon;
grant execute on function public.get_topic(uuid) to authenticated;

create or replace function public.video_playback_grant(p_asset_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $fn$
declare
 v_uid uuid := auth.uid();
 v_asset public.topic_assets%rowtype;
 v_limit int;
 v_count int;
 v_resume int;
 v_name text;
 v_key text;
begin
 if v_uid is null then raise exception 'not_authenticated'; end if;
 select a.* into v_asset from public.topic_assets a where a.id=p_asset_id and a.kind='video' and a.ready;
 if not found then raise exception 'forbidden'; end if;
 -- Staff preview: teachers may play any ready video (the rate limit and watermark still apply).
 if not public.is_teacher() then
  if not public.has_access_topic(v_asset.topic_id) then raise exception 'forbidden'; end if;
  perform private.practice_access(v_uid,v_asset.topic_id);
 end if;
 if not private.device_allowed() then raise exception 'device_revoked'; end if;
 if v_asset.provider is distinct from 'r2_hls' then raise exception 'forbidden'; end if;
 v_limit := private.setting_int('rate_video_otp_per_min');
 if v_limit is null or v_limit<0 then raise exception 'invalid_input'; end if;
 v_key := 'video_playback_grant:'||v_uid;
 -- Count without raising so denied calls retain the increment (C-6 pattern).
 perform private.hit_rate_limit(v_key,null,60);
 select r.count into v_count from private.rate_limits r where r.key=v_key
  and r.window_start=pg_catalog.to_timestamp(pg_catalog.floor(extract(epoch from pg_catalog.now())/60)*60);
 if v_count>v_limit then return pg_catalog.jsonb_build_object('ok',false,'error','rate_limited'); end if;
 select p.last_position_s into v_resume from public.video_progress p where p.user_id=v_uid and p.asset_id=p_asset_id;
 select p.full_name into v_name from public.profiles p where p.id=v_uid;
 return pg_catalog.jsonb_build_object('ok',true,'provider','r2_hls','asset_id',p_asset_id,'user_id',v_uid,
  'watermark',pg_catalog.jsonb_build_object('name',v_name,
   'short_id',pg_catalog.upper(pg_catalog.left(pg_catalog.replace(v_uid::text,'-',''),6))),
  'key_ttl_s',private.setting_int('video_key_ttl_s'),
  'playlist_ttl_s',private.setting_int('video_playlist_ttl_s'),'resume_s',coalesce(v_resume,0));
end;
$fn$;
revoke execute on function public.video_playback_grant(uuid) from public,anon;
grant execute on function public.video_playback_grant(uuid) to authenticated;

create or replace function public.save_video_progress(p_asset_id uuid,p_from_s int,p_to_s int,p_position_s int)
returns jsonb language plpgsql security definer set search_path='' as $fn$
declare
 v_uid uuid := auth.uid();
 v_asset public.topic_assets%rowtype;
 v_from int;
 v_to int;
 v_ranges int4range[];
 v_merged int4range[];
 v_covered bigint;
 v_pct int;
 v_interval int;
begin
 if v_uid is null then raise exception 'not_authenticated'; end if;
 -- Staff preview records no progress.
 if public.is_teacher() then return pg_catalog.jsonb_build_object('pct',0,'done',false); end if;
 select a.* into v_asset from public.topic_assets a where a.id=p_asset_id and a.kind='video' and a.ready for share;
 if not found then raise exception 'forbidden'; end if;
 if not public.has_access_topic(v_asset.topic_id) then raise exception 'forbidden'; end if;
 perform private.practice_access(v_uid,v_asset.topic_id);
 if not private.device_allowed() then raise exception 'device_revoked'; end if;
 v_interval := private.setting_int('video_progress_interval_s');
 if p_from_s is null or p_to_s is null or p_position_s is null or v_asset.duration_s is null
  or v_asset.duration_s<=0 or v_interval is null or v_interval<=0
  or p_to_s<p_from_s or p_to_s::bigint-p_from_s::bigint>2::bigint*v_interval+5 then
  raise exception 'invalid_input';
 end if;
 v_from := greatest(0,least(p_from_s,v_asset.duration_s));
 v_to := greatest(0,least(p_to_s,v_asset.duration_s));
 -- The unique row plus row lock prevents concurrent heartbeats losing coverage.
 insert into public.video_progress(user_id,asset_id) values(v_uid,p_asset_id) on conflict(user_id,asset_id) do nothing;
 select p.watched_ranges into v_ranges from public.video_progress p
 where p.user_id=v_uid and p.asset_id=p_asset_id for update;
 select coalesce(pg_catalog.array_agg(r order by pg_catalog.lower(r)),'{}'::int4range[]),
  coalesce(sum(pg_catalog.upper(r)::bigint-pg_catalog.lower(r)),0)
 into v_merged,v_covered
 from pg_catalog.unnest((select pg_catalog.range_agg(x.r)
  from pg_catalog.unnest(v_ranges||array[pg_catalog.int4range(v_from,v_to,'[)')]) x(r))) r;
 v_pct := least(100,(v_covered*100/v_asset.duration_s)::int);
 update public.video_progress set watched_ranges=v_merged,pct=v_pct,
  last_position_s=greatest(0,least(p_position_s,v_asset.duration_s)),updated_at=pg_catalog.now()
 where user_id=v_uid and asset_id=p_asset_id;
 return pg_catalog.jsonb_build_object('pct',v_pct,'done',v_pct>=private.setting_int('video_done_pct'));
end;
$fn$;
revoke execute on function public.save_video_progress(uuid,int,int,int) from public,anon;
grant execute on function public.save_video_progress(uuid,int,int,int) to authenticated;

create or replace function public.mark_notes_opened(p_asset_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 v_uid uuid := auth.uid();
 v_topic uuid;
 v_opened timestamptz;
begin
 if v_uid is null then raise exception 'not_authenticated'; end if;
 -- Staff preview records no progress.
 if public.is_teacher() then return pg_catalog.jsonb_build_object('notes_opened_at',pg_catalog.now()); end if;
 select a.topic_id into v_topic from public.topic_assets a
 where a.id=p_asset_id and a.kind='notes' and a.ready for share;
 if not found then raise exception 'invalid_input'; end if;
 perform private.practice_access(v_uid,v_topic);
 insert into public.topic_progress as p(user_id,topic_id,notes_opened_at)
 values(v_uid,v_topic,now()) on conflict(user_id,topic_id)
 do update set notes_opened_at=coalesce(p.notes_opened_at,excluded.notes_opened_at)
 returning notes_opened_at into v_opened;
 return pg_catalog.jsonb_build_object('notes_opened_at',v_opened);
end;
$$;
revoke execute on function public.mark_notes_opened(uuid) from public,anon;
grant execute on function public.mark_notes_opened(uuid) to authenticated;
