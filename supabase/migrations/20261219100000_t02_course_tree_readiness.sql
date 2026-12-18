-- T-02 / CRS-02: per-topic readiness counts in teacher_get_course_tree. From supabase/templates/rpc.sql.
-- Same signature and checks as 20261019100000_lane3a_course_builder.sql; each topic gains `readiness`.
-- The filters mirror the student RPCs exactly so the builder agrees with what a student can reach:
--   assets    get_topic (20261218110000_crs_staff_preview.sql): kind = 'video'|'notes' and ready
--   practice  get_practice_questions (20261027100000_l3_notes.sql): pool 'practice', status 'published'
--   quiz      start_quiz (20261105100000_crs06_free_preview.sql): pool 'quiz', status 'published'
-- Thresholds come from settings (CLAUDE.md rule 5) and are returned so the client hard-codes nothing.
create or replace function public.teacher_get_course_tree(p_course_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_course        jsonb;
  v_practice_min  int := private.setting_int('practice_min');
  v_homework_size int := private.setting_int('homework_size');
  v_quiz_size     int := private.setting_int('quiz_size');
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  if not public.is_teacher() then raise exception 'forbidden'; end if;
  select pg_catalog.jsonb_build_object('id', c.id, 'title', c.title, 'code', c.code)
  into v_course from public.courses c where c.id = p_course_id;
  if not found then raise exception 'invalid_input'; end if;

  return pg_catalog.jsonb_build_object('course', v_course, 'units', (
    select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id', u.id, 'title', u.title, 'sort', u.sort,
      'in_use', private.builder_node_in_use('unit', u.id), 'topics', (
        select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
          'id', t.id, 'title', t.title, 'slug', t.slug, 'sort', t.sort,
          'is_published', t.is_published, 'is_free_preview', t.is_free_preview,
          'subtopic_count', (select count(*) from public.subtopics s
            where s.topic_id = t.id),
          'in_use', private.builder_node_in_use('topic', t.id),
          'readiness', pg_catalog.jsonb_build_object(
            'videos', (select count(*) from public.topic_assets a
              where a.topic_id = t.id and a.kind = 'video' and a.ready),
            'notes', (select count(*) from public.topic_assets a
              where a.topic_id = t.id and a.kind = 'notes' and a.ready),
            'practice', (select count(*) from public.questions q
              where q.topic_id = t.id and q.pool = 'practice' and q.status = 'published'),
            'quiz', (select count(*) from public.questions q
              where q.topic_id = t.id and q.pool = 'quiz' and q.status = 'published'),
            'practice_min', v_practice_min,
            'homework_size', v_homework_size,
            'quiz_size', v_quiz_size),
          'subtopics', (
            select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
              'id', s.id, 'title', s.title, 'sort', s.sort,
              'in_use', private.builder_node_in_use('subtopic', s.id))
              order by s.sort, s.id), '[]'::jsonb)
            from public.subtopics s where s.topic_id = t.id))
          order by t.sort, t.id), '[]'::jsonb)
        from public.topics t where t.unit_id = u.id))
      order by u.sort, u.id), '[]'::jsonb)
    from public.units u where u.course_id = p_course_id));
end;
$$;
revoke execute on function public.teacher_get_course_tree(uuid) from public, anon;
grant execute on function public.teacher_get_course_tree(uuid) to authenticated;
