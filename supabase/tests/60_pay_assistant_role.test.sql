-- PAY-02 / ADM-08: the assistant role reviews payments and nothing else. From templates/test.sql.
begin;
create extension if not exists pgtap with schema extensions;
select plan(24);

select tests.create_supabase_user('pay60_asst', 'pay60_asst@example.test');
select tests.create_supabase_user('pay60_student', 'pay60_student@example.test');
select tests.create_supabase_user('pay60_teacher', 'pay60_teacher@example.test');
select tests.create_supabase_user('pay60_other', 'pay60_other@example.test');
update public.profiles set role = 'assistant' where id = tests.get_supabase_uid('pay60_asst');
update public.profiles set role = 'teacher' where id = tests.get_supabase_uid('pay60_teacher');

-- Helper predicates ------------------------------------------------------------------------------
select tests.authenticate_as('pay60_asst');
select is(public.is_teacher(), false, 'ADM-08: assistant does not pass is_teacher()');
select is(public.can_review_payments(), true, 'ADM-08: assistant can review payments');
select tests.authenticate_as('pay60_teacher');
select is(public.can_review_payments(), true, 'ADM-08: teacher can review payments');
select tests.authenticate_as('pay60_student');
select is(public.can_review_payments(), false, 'ADM-08: student cannot review payments');

-- Assistant is locked out of every teacher RPC ---------------------------------------------------
select tests.authenticate_as('pay60_asst');
select throws_ok($$ select public.teacher_refund_order(gen_random_uuid()) $$,
  'P0001', 'forbidden', 'PAY-11: assistant cannot refund');
select throws_ok($$ select public.teacher_set_price(gen_random_uuid(), 1000) $$,
  'P0001', 'forbidden', 'ADM-08: assistant cannot set prices');
select throws_ok($$ select public.teacher_get_payment_settings() $$,
  'P0001', 'forbidden', 'ADM-08: assistant cannot read transfer details');
select throws_ok($$ select public.teacher_save_payment_settings('{}'::jsonb) $$,
  'P0001', 'forbidden', 'ADM-08: assistant cannot save transfer details');
select throws_ok($$ select public.teacher_set_assistant('pay60_other@example.test', true) $$,
  'P0001', 'forbidden', 'ADM-08: assistant cannot appoint assistants');
select throws_ok($$ select public.teacher_get_settings() $$,
  'P0001', 'forbidden', 'ADM-08: assistant cannot read teacher settings');
select throws_ok($$ select public.teacher_list_questions('{}'::jsonb, 1) $$,
  'P0001', 'forbidden', 'ADM-08: assistant cannot manage content');

-- Assistant sees only its own rows elsewhere ----------------------------------------------------
select is((select count(*)::int from public.profiles), 1, 'ADM-08: assistant sees only its own profile');
select is((select count(*)::int from public.audit_log), 0, 'ADM-08: assistant cannot read the audit log');
select lives_ok($$ select public.list_payment_requests(null, 1) $$,
  'ADM-08: assistant can list payment requests');

-- Anonymous: no execute on any new RPC -----------------------------------------------------------
select tests.clear_authentication();
select ok(not has_function_privilege('anon', 'public.can_review_payments()', 'execute')
  and not has_function_privilege('anon', 'public.teacher_set_assistant(text,boolean)', 'execute'),
  'ADM-08: anon cannot execute the role helpers');

-- teacher_set_assistant --------------------------------------------------------------------------
select tests.authenticate_as('pay60_student');
select throws_ok($$ select public.teacher_set_assistant('pay60_other@example.test', true) $$,
  'P0001', 'forbidden', 'ADM-08: student cannot appoint assistants');

select tests.authenticate_as('pay60_teacher');
select is(public.teacher_set_assistant(' PAY60_OTHER@example.test ', true) ->> 'role', 'assistant',
  'ADM-08: teacher appoints an existing student by email (trimmed, case-insensitive)');
select is((select role::text from public.profiles where id = tests.get_supabase_uid('pay60_other')),
  'assistant', 'ADM-08: the profile role becomes assistant');
select is(public.teacher_set_assistant('pay60_other@example.test', false) ->> 'role', 'student',
  'ADM-08: removing an assistant returns the account to student');
select throws_ok($$ select public.teacher_set_assistant('pay60_teacher@example.test', true) $$,
  'P0001', 'forbidden', 'ADM-08: a teacher account can never be changed');
select throws_ok($$ select public.teacher_set_assistant('nobody@example.test', true) $$,
  'P0001', 'student_not_found', 'ADM-08: unknown email is student_not_found');
select throws_ok($$ select public.teacher_set_assistant('', true) $$,
  'P0001', 'invalid_input', 'ADM-08: blank email is invalid_input');
select is((select count(*)::int from public.audit_log
  where action = 'role.assistant_set' and actor = tests.get_supabase_uid('pay60_teacher')), 2,
  'ADM-08: every role change is audited');

-- Removing the role takes the review powers away at once.
select tests.authenticate_as('pay60_other');
select is(public.can_review_payments(), false, 'ADM-08: a removed assistant can no longer review');

select * from finish();
rollback;
