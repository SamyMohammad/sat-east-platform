-- Staff course preview (spec 2026-12-16-staff-course-preview-design.md). From templates/test.sql.
begin;
create extension if not exists pgtap with schema extensions;
select plan(22);

select tests.create_supabase_user('sp76_t');
select tests.create_supabase_user('sp76_s');
select tests.create_supabase_user('sp76_a');
update public.profiles set role = 'teacher' where id = tests.get_supabase_uid('sp76_t');
update public.profiles set role = 'assistant' where id = tests.get_supabase_uid('sp76_a');
update public.settings set value = 'false' where key = 'device_header_required';

insert into public.courses (id, code, title, slug, is_published) values
  ('00000000-0000-0000-0000-0000000076c1', 'SAT', 'Draft course', 'sp76-draft', false);
insert into public.units (id, course_id, title, sort) values
  ('00000000-0000-0000-0000-0000000076b1', '00000000-0000-0000-0000-0000000076c1', 'Algebra', 1);
insert into public.topics (id, course_id, unit_id, title, slug, sort, is_published) values
  ('00000000-0000-0000-0000-0000000076d1', '00000000-0000-0000-0000-0000000076c1',
   '00000000-0000-0000-0000-0000000076b1', 'Linear', 'sp76-linear', 1, true),
  ('00000000-0000-0000-0000-0000000076d2', '00000000-0000-0000-0000-0000000076c1',
   '00000000-0000-0000-0000-0000000076b1', 'Quadratics', 'sp76-quad', 2, false);
insert into public.topic_assets (id, topic_id, kind, title, duration_s, provider, ready) values
  ('00000000-0000-0000-0000-0000000076e1', '00000000-0000-0000-0000-0000000076d2', 'video', 'Intro', 600, 'r2_hls', true);
insert into public.topic_assets (id, topic_id, kind, title, storage_path, page_count, ready) values
  ('00000000-0000-0000-0000-0000000076e2', '00000000-0000-0000-0000-0000000076d2', 'notes', 'Notes',
   '00000000-0000-0000-0000-0000000076d2/00000000-0000-0000-0000-0000000076e2.pdf', 2, true),
  ('00000000-0000-0000-0000-0000000076e3', '00000000-0000-0000-0000-0000000076d2', 'notes', 'Unready',
   null, null, false);

-- Permissions ------------------------------------------------------------------------------------
select ok(not has_function_privilege('authenticated', 'private.staff_course_map(text)', 'execute')
  and not has_function_privilege('authenticated', 'private.staff_topic(uuid)', 'execute')
  and not has_function_privilege('authenticated', 'private.staff_topic_order(uuid)', 'execute'),
  'staff preview: the helpers are not callable by API roles');

-- Teacher ------------------------------------------------------------------------------------------
select tests.authenticate_as('sp76_t');
select is(public.get_course_map('sp76-draft') ->> 'access', 'staff', 'staff preview: a teacher opens a course by slug as staff');
select is(jsonb_array_length(public.get_course_map('sp76-draft') -> 'units' -> 0 -> 'topics'), 2,
  'staff preview: an unpublished course and its draft topics are listed');
select is((select array_agg(t ->> 'status') from jsonb_array_elements(public.get_course_map('sp76-draft') -> 'units' -> 0 -> 'topics') t),
  array['open', 'open'], 'staff preview: every topic is open');
select is((select array_agg(t ->> 'sort_label' || ':' || (t ->> 'is_draft'))
           from jsonb_array_elements(public.get_course_map('sp76-draft') -> 'units' -> 0 -> 'topics') t),
  array['1.1:false', '1.2:true'], 'staff preview: topics keep the student order and drafts are marked');
select is(public.get_course_map('sp76-draft') -> 'continue', 'null'::jsonb, 'staff preview: no topic is current');
select throws_ok($$ select public.get_course_map('sp76-missing') $$, 'P0001', 'invalid_input',
  'staff preview: an unknown slug is invalid_input');
select throws_ok($$ select public.get_course_map() $$, 'P0001', 'not_enrolled',
  'staff preview: without a slug a teacher still gets not_enrolled (Courses tab unchanged)');

select is(public.get_topic('00000000-0000-0000-0000-0000000076d2') ->> 'preview', 'true', 'staff preview: get_topic marks the preview');
select is(public.get_topic('00000000-0000-0000-0000-0000000076d2') ->> 'sort_label', '1.2', 'staff preview: the topic keeps its label');
select is(jsonb_array_length(public.get_topic('00000000-0000-0000-0000-0000000076d2') -> 'notes'), 1,
  'staff preview: ready notes are listed, unready ones are not');
select ok((public.get_topic('00000000-0000-0000-0000-0000000076d2') ->> 'video_done')::boolean
  and (public.get_topic('00000000-0000-0000-0000-0000000076d2') ->> 'notes_done')::boolean,
  'staff preview: nothing in the topic is gated');
select is(public.video_playback_grant('00000000-0000-0000-0000-0000000076e1') ->> 'ok', 'true',
  'staff preview: a teacher may play a ready video of a draft topic');
select is(public.save_video_progress('00000000-0000-0000-0000-0000000076e1', 0, 600, 600),
  '{"pct": 0, "done": false}'::jsonb, 'staff preview: saving video progress records nothing');
select ok(public.mark_notes_opened('00000000-0000-0000-0000-0000000076e2') ? 'notes_opened_at',
  'staff preview: opening notes answers like for a student');
select tests.clear_authentication();
reset role;
select is_empty($$ select 1 from public.video_progress where user_id = tests.get_supabase_uid('sp76_t') $$,
  'staff preview: no video progress row for the teacher');
select is_empty($$ select 1 from public.topic_progress where user_id = tests.get_supabase_uid('sp76_t') $$,
  'staff preview: no topic progress row for the teacher');

-- Student and assistant are unchanged ------------------------------------------------------------
select tests.authenticate_as('sp76_s');
select throws_ok($$ select public.get_course_map('sp76-draft') $$, 'P0001', 'invalid_input',
  'staff preview: a student cannot open an unpublished course');
select throws_ok($$ select public.get_topic('00000000-0000-0000-0000-0000000076d1') $$, 'P0001', 'invalid_input',
  'staff preview: a student cannot open a topic of an unpublished course');
select throws_ok($$ select public.video_playback_grant('00000000-0000-0000-0000-0000000076e1') $$, 'P0001', 'forbidden',
  'staff preview: a student cannot play a draft video');
select tests.clear_authentication();
select tests.authenticate_as('sp76_a');
select throws_ok($$ select public.get_course_map('sp76-draft') $$, 'P0001', 'invalid_input',
  'staff preview: an assistant gets no staff preview');
select throws_ok($$ select public.video_playback_grant('00000000-0000-0000-0000-0000000076e1') $$, 'P0001', 'forbidden',
  'staff preview: an assistant cannot play videos');
select tests.clear_authentication();

select * from finish();
rollback;
