-- PAY-06 / ADM-05: activation code batches (teacher_generate_activation_codes,
-- teacher_list_code_batches, teacher_get_code_batch) and batch_id on the private generator.
-- From templates/test.sql.
begin;
create extension if not exists pgtap with schema extensions;
select plan(47);

select tests.create_supabase_user('pay71_teacher', 'pay71_teacher@example.test');
select tests.create_supabase_user('pay71_asst', 'pay71_asst@example.test');
select tests.create_supabase_user('pay71_s1', 'pay71_s1@example.test');
update public.profiles set role = 'teacher' where id = tests.get_supabase_uid('pay71_teacher');
update public.profiles set role = 'assistant' where id = tests.get_supabase_uid('pay71_asst');
update public.profiles set full_name = 'Pay71 Student' where id = tests.get_supabase_uid('pay71_s1');

insert into public.courses (id, code, title, slug, is_published, sort) values
  ('00000000-0000-0000-0000-0000000071c1', 'SAT', 'Pay71 SAT', 'pay71-sat', true, 1),
  ('00000000-0000-0000-0000-0000000071c2', 'EST', 'Pay71 EST Draft', 'pay71-est', false, 2);

-- Teacher generates a batch ------------------------------------------------------------------------
select tests.authenticate_as('pay71_teacher');
select set_config('test.b1', public.teacher_generate_activation_codes(
  '00000000-0000-0000-0000-0000000071c1', 5, '  Beta group  ')::text, true);
select is(current_setting('test.b1')::jsonb -> 'ok', 'true'::jsonb, 'PAY-06: teacher generates a batch');
select is(current_setting('test.b1')::jsonb -> 'count', '5'::jsonb, 'PAY-06: the response carries the count');
select tests.clear_authentication();
reset role;
select is((select count(*)::int from public.activation_codes
  where batch_id = (current_setting('test.b1')::jsonb ->> 'batch_id')::uuid), 5,
  'PAY-06: the five codes share one batch id');
select is((select count(*)::int from public.activation_codes where course_id = '00000000-0000-0000-0000-0000000071c1'), 5,
  'PAY-06: no other codes were created');
select is((select min(note) from public.activation_codes where course_id = '00000000-0000-0000-0000-0000000071c1'),
  'Beta group', 'PAY-06: the label is trimmed');
select is((select count(*)::int from public.activation_codes
  where created_by = tests.get_supabase_uid('pay71_teacher')), 5, 'PAY-06: created_by is the teacher');
select ok((select bool_and(code ~ '^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{12}$') from public.activation_codes),
  'PAY-06: codes have twelve characters from the alphabet');

-- A student redeems one code with dashes and lowercase -------------------------------------------------
select set_config('test.code', (select code from public.activation_codes
  where batch_id = (current_setting('test.b1')::jsonb ->> 'batch_id')::uuid order by code limit 1), true);
select tests.authenticate_as('pay71_s1');
select is(public.redeem_activation_code(
  lower(substr(current_setting('test.code'), 1, 4) || '-' || substr(current_setting('test.code'), 5, 4)
    || '-' || substr(current_setting('test.code'), 9, 4)), current_date + 60) -> 'ok',
  'true'::jsonb, 'PAY-06: the student redeems a generated code');

select tests.authenticate_as('pay71_teacher');
select set_config('test.d1', public.teacher_get_code_batch((current_setting('test.b1')::jsonb ->> 'batch_id')::uuid)::text, true);
select is(current_setting('test.d1')::jsonb -> 'batch' ->> 'redeemed_count', '1', 'PAY-06: one code is redeemed');
select is(current_setting('test.d1')::jsonb -> 'batch' ->> 'code_count', '5', 'PAY-06: the batch has five codes');
select is(current_setting('test.d1')::jsonb -> 'batch' ->> 'note', 'Beta group', 'PAY-06: the batch carries the label');
select is(current_setting('test.d1')::jsonb -> 'batch' ->> 'course_title', 'Pay71 SAT', 'PAY-06: the batch carries the course title');
select is(jsonb_array_length(current_setting('test.d1')::jsonb -> 'codes'), 5, 'PAY-06: every code is listed');
select is(current_setting('test.d1')::jsonb -> 'codes' -> 0 ->> 'code', current_setting('test.code'),
  'PAY-06: the redeemed code is listed first');
select is(current_setting('test.d1')::jsonb -> 'codes' -> 0 ->> 'student_name', 'Pay71 Student',
  'PAY-06: the redeemer name is shown');
select is(current_setting('test.d1')::jsonb -> 'codes' -> 0 ->> 'student_email', 'pay71_s1@example.test',
  'PAY-06: the redeemer email is shown');
select is(current_setting('test.d1')::jsonb -> 'codes' -> 1 -> 'redeemed_at', 'null'::jsonb,
  'PAY-06: an unused code has no redemption');

-- A deleted student still counts as redeemed --------------------------------------------------------------
select tests.clear_authentication();
reset role;
update public.activation_codes set redeemed_by = null where code = current_setting('test.code');
select tests.authenticate_as('pay71_teacher');
select is(public.teacher_get_code_batch((current_setting('test.b1')::jsonb ->> 'batch_id')::uuid) -> 'batch' ->> 'redeemed_count',
  '1', 'PAY-06: a code with redeemed_at and no student still counts as redeemed');
select is(public.teacher_get_code_batch((current_setting('test.b1')::jsonb ->> 'batch_id')::uuid) -> 'codes' -> 0 -> 'student_name',
  'null'::jsonb, 'PAY-06: the deleted student has no name');
select is(public.teacher_get_code_batch((current_setting('test.b1')::jsonb ->> 'batch_id')::uuid) -> 'codes' -> 0 -> 'student_email',
  'null'::jsonb, 'PAY-06: the deleted student has no email');

-- Draft course ------------------------------------------------------------------------------------------
select is(public.teacher_generate_activation_codes('00000000-0000-0000-0000-0000000071c2', 2, 'Draft batch') -> 'ok',
  'true'::jsonb, 'PAY-06: a draft course is accepted');

-- Direct calls to the private generator (SQL editor path) -----------------------------------------------
select tests.clear_authentication();
reset role;
create temporary table pay71_gen_0 as
select private.generate_activation_codes('00000000-0000-0000-0000-0000000071c1', 1, 'direct a') as code;
create temporary table pay71_gen_1 as
select private.generate_activation_codes('00000000-0000-0000-0000-0000000071c1', 1, 'direct b') as code;
create temporary table pay71_gen_2 as
select private.generate_activation_codes('00000000-0000-0000-0000-0000000071c1', 3, 'direct c') as code;
select is((select count(distinct batch_id)::int from public.activation_codes where note in ('direct a', 'direct b')), 2,
  'PAY-06: two direct generator calls make two batches');
select is((select count(distinct batch_id)::int from public.activation_codes where note = 'direct c'), 1,
  'PAY-06: the codes of one direct call share a batch id');
select is((select count(*)::int from public.activation_codes where note like 'direct %' and created_by is null), 5,
  'PAY-06: direct generator calls keep created_by null');

-- Paging: 5 batches (beta, draft, direct a, b, c), page size 1 ---------------------------------------------------
update public.settings set value = '1'::jsonb where key = 'payment_page_size';
select tests.authenticate_as('pay71_teacher');
select is(public.teacher_list_code_batches(1) ->> 'total', '5', 'PAY-06: total counts batches, not codes');
select is(public.teacher_list_code_batches(1) ->> 'page_size', '1', 'PAY-06: page size comes from payment_page_size');
select is(public.teacher_list_code_batches(1) ->> 'max_count', '100', 'PAY-06: max_count comes from code_batch_max');
select is(jsonb_array_length(public.teacher_list_code_batches(2) -> 'rows'), 1, 'PAY-06: page 2 has one row');
select isnt(public.teacher_list_code_batches(1) -> 'rows' -> 0 ->> 'batch_id',
  public.teacher_list_code_batches(2) -> 'rows' -> 0 ->> 'batch_id', 'PAY-06: pages do not repeat a batch');
select is(jsonb_array_length(public.teacher_list_code_batches(6) -> 'rows'), 0, 'PAY-06: a page past the end is empty');
select throws_ok($$ select public.teacher_list_code_batches(0) $$, 'P0001', 'invalid_input',
  'PAY-06: page 0 is invalid_input');
select tests.clear_authentication();
reset role;
update public.settings set value = '20'::jsonb where key = 'payment_page_size';

-- invalid_input -------------------------------------------------------------------------------------------
select tests.authenticate_as('pay71_teacher');
select throws_ok($$ select public.teacher_generate_activation_codes('00000000-0000-0000-0000-0000000071c1', 0, 'x') $$,
  'P0001', 'invalid_input', 'PAY-06: count 0 is invalid_input');
select throws_ok($$ select public.teacher_generate_activation_codes('00000000-0000-0000-0000-0000000071c1', 101, 'x') $$,
  'P0001', 'invalid_input', 'PAY-06: more than code_batch_max is invalid_input');
select throws_ok($$ select public.teacher_generate_activation_codes('00000000-0000-0000-0000-0000000071c1', 1, '   ') $$,
  'P0001', 'invalid_input', 'PAY-06: a blank label is invalid_input');
select throws_ok($$ select public.teacher_generate_activation_codes('00000000-0000-0000-0000-0000000071c1', 1, repeat('x', 121)) $$,
  'P0001', 'invalid_input', 'PAY-06: a 121-character label is invalid_input');
select throws_ok($$ select public.teacher_generate_activation_codes(gen_random_uuid(), 1, 'x') $$,
  'P0001', 'invalid_input', 'PAY-06: an unknown course is invalid_input');
select throws_ok($$ select public.teacher_get_code_batch(gen_random_uuid()) $$,
  'P0001', 'invalid_input', 'PAY-06: an unknown batch is invalid_input');

-- Assistant and student are refused ------------------------------------------------------------------------
select tests.authenticate_as('pay71_asst');
select throws_ok($$ select public.teacher_generate_activation_codes('00000000-0000-0000-0000-0000000071c1', 1, 'x') $$,
  'P0001', 'forbidden', 'PAY-06: assistant cannot generate codes');
select throws_ok($$ select public.teacher_list_code_batches(1) $$, 'P0001', 'forbidden',
  'PAY-06: assistant cannot list batches');
select throws_ok($$ select public.teacher_get_code_batch(gen_random_uuid()) $$, 'P0001', 'forbidden',
  'PAY-06: assistant cannot read a batch');
select is((select count(*)::int from public.activation_codes), 0, 'PAY-06: assistant reads no code rows');
select tests.authenticate_as('pay71_s1');
select throws_ok($$ select public.teacher_generate_activation_codes('00000000-0000-0000-0000-0000000071c1', 1, 'x') $$,
  'P0001', 'forbidden', 'PAY-06: student cannot generate codes');
select throws_ok($$ select public.teacher_list_code_batches(1) $$, 'P0001', 'forbidden',
  'PAY-06: student cannot list batches');
select throws_ok($$ select public.teacher_get_code_batch(gen_random_uuid()) $$, 'P0001', 'forbidden',
  'PAY-06: student cannot read a batch');

-- Anonymous, privileges, audit -----------------------------------------------------------------------------
select tests.clear_authentication();
select ok(not has_function_privilege('anon', 'public.teacher_generate_activation_codes(uuid,integer,text)', 'execute')
  and not has_function_privilege('anon', 'public.teacher_list_code_batches(integer)', 'execute')
  and not has_function_privilege('anon', 'public.teacher_get_code_batch(uuid)', 'execute'),
  'PAY-06: anon cannot execute the batch RPCs');
reset role;  -- resolving a private function name needs usage on the schema
select ok(not has_function_privilege('authenticated', 'private.generate_activation_codes(uuid,integer,text)', 'execute'),
  'PAY-06: authenticated still cannot execute the private generator');
select is((select array(select k from jsonb_object_keys(a.diff) k order by k) from public.audit_log a
  where a.action = 'codes.generate' and a.entity_id = (current_setting('test.b1')::jsonb ->> 'batch_id')::uuid),
  array['count', 'course_id'], 'PAY-06: the audit diff has only count and course_id');

select * from finish();
rollback;
