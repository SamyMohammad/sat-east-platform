-- PAY-03 / ADM-05 / ADM-08: teacher_list_prices and teacher_list_assistants (teacher-only reads).
-- From templates/test.sql.
begin;
create extension if not exists pgtap with schema extensions;
select plan(20);

select tests.create_supabase_user('pay66_teacher', 'pay66_teacher@example.test');
select tests.create_supabase_user('pay66_asst', 'pay66_asst@example.test');
select tests.create_supabase_user('pay66_student', 'pay66_student@example.test');
select tests.create_supabase_user('pay66_other', 'pay66_other@example.test');
update public.profiles set role = 'teacher', full_name = 'Pay66 Teacher'
  where id = tests.get_supabase_uid('pay66_teacher');
update public.profiles set role = 'assistant', full_name = 'Pay66 Asst'
  where id = tests.get_supabase_uid('pay66_asst');
update public.profiles set full_name = 'Pay66 Other' where id = tests.get_supabase_uid('pay66_other');

-- SAT: published, EGP full price (plus an inactive and a USD row that must be ignored).
-- EST: draft, no EGP price.
insert into public.courses (id, code, title, slug, is_published, sort) values
  ('00000000-0000-0000-0000-0000000066c1', 'SAT', 'Pay66 SAT', 'pay66-sat', true, 1),
  ('00000000-0000-0000-0000-0000000066c2', 'EST', 'Pay66 EST Draft', 'pay66-est', false, 2);
insert into public.prices (course_id, currency, amount_minor, kind, active) values
  ('00000000-0000-0000-0000-0000000066c1', 'EGP', 150000, 'full', true),
  ('00000000-0000-0000-0000-0000000066c1', 'EGP', 99900, 'full', false),
  ('00000000-0000-0000-0000-0000000066c1', 'USD', 5000, 'full', true),
  ('00000000-0000-0000-0000-0000000066c2', 'USD', 5000, 'full', true);

-- Teacher: prices ----------------------------------------------------------------------------------
select tests.authenticate_as('pay66_teacher');
select is(jsonb_typeof(public.teacher_list_prices()), 'array', 'ADM-05: teacher_list_prices returns an array');
select is((select count(*)::int from jsonb_array_elements(public.teacher_list_prices()) e
  where e ->> 'course_id' in ('00000000-0000-0000-0000-0000000066c1', '00000000-0000-0000-0000-0000000066c2')),
  2, 'ADM-05: both courses are listed, including the draft');
select is((select (e ->> 'amount_minor')::int from jsonb_array_elements(public.teacher_list_prices()) e
  where e ->> 'course_id' = '00000000-0000-0000-0000-0000000066c1'),
  150000, 'ADM-05: amount comes from the active EGP full price');
select is((select e ->> 'currency' from jsonb_array_elements(public.teacher_list_prices()) e
  where e ->> 'course_id' = '00000000-0000-0000-0000-0000000066c1'),
  'EGP', 'ADM-05: currency is EGP');
select is((select e -> 'amount_minor' from jsonb_array_elements(public.teacher_list_prices()) e
  where e ->> 'course_id' = '00000000-0000-0000-0000-0000000066c2'),
  'null'::jsonb, 'ADM-05: a course without an EGP price has null amount_minor');
select is((select e ->> 'is_published' from jsonb_array_elements(public.teacher_list_prices()) e
  where e ->> 'course_id' = '00000000-0000-0000-0000-0000000066c2'),
  'false', 'ADM-05: the draft course reports is_published false');
select is((select e ->> 'code' from jsonb_array_elements(public.teacher_list_prices()) e
  where e ->> 'course_id' = '00000000-0000-0000-0000-0000000066c1'),
  'SAT', 'ADM-05: code is returned');
select is((select e ->> 'title' from jsonb_array_elements(public.teacher_list_prices()) e
  where e ->> 'course_id' = '00000000-0000-0000-0000-0000000066c1'),
  'Pay66 SAT', 'ADM-05: title is returned');
select is(public.teacher_set_price('00000000-0000-0000-0000-0000000066c2', 80000) ->> 'ok', 'true',
  'ADM-05: teacher_set_price succeeds');
select is((select (e ->> 'amount_minor')::int from jsonb_array_elements(public.teacher_list_prices()) e
  where e ->> 'course_id' = '00000000-0000-0000-0000-0000000066c2'),
  80000, 'ADM-05: a newly set price shows up in the list');

-- Teacher: assistants --------------------------------------------------------------------------------
select is((select count(*)::int from jsonb_array_elements(public.teacher_list_assistants()) e
  where e ->> 'email' = 'pay66_other@example.test'), 0, 'ADM-08: a plain student is not listed');
select is((select e ->> 'email' from jsonb_array_elements(public.teacher_list_assistants()) e
  where e ->> 'user_id' = tests.get_supabase_uid('pay66_asst')::text),
  'pay66_asst@example.test', 'ADM-08: an existing assistant is listed with the auth.users email');
select public.teacher_set_assistant('pay66_other@example.test', true);
select is((select e ->> 'name' from jsonb_array_elements(public.teacher_list_assistants()) e
  where e ->> 'email' = 'pay66_other@example.test'),
  'Pay66 Other', 'ADM-08: a newly appointed assistant appears with name and email');
select isnt((select e ->> 'since' from jsonb_array_elements(public.teacher_list_assistants()) e
  where e ->> 'email' = 'pay66_other@example.test'),
  null, 'ADM-08: since is set from the role.assistant_set audit entry');
select public.teacher_set_assistant('pay66_other@example.test', false);
select is((select count(*)::int from jsonb_array_elements(public.teacher_list_assistants()) e
  where e ->> 'email' = 'pay66_other@example.test'), 0, 'ADM-08: a removed assistant disappears');

-- Assistant and student are refused ------------------------------------------------------------------
select tests.authenticate_as('pay66_asst');
select throws_ok($$ select public.teacher_list_prices() $$, 'P0001', 'forbidden',
  'ADM-05: assistant cannot list prices');
select throws_ok($$ select public.teacher_list_assistants() $$, 'P0001', 'forbidden',
  'ADM-08: assistant cannot list assistants');
select tests.authenticate_as('pay66_student');
select throws_ok($$ select public.teacher_list_prices() $$, 'P0001', 'forbidden',
  'ADM-05: student cannot list prices');
select throws_ok($$ select public.teacher_list_assistants() $$, 'P0001', 'forbidden',
  'ADM-08: student cannot list assistants');

-- Anonymous: no execute ------------------------------------------------------------------------------
select tests.clear_authentication();
select ok(not has_function_privilege('anon', 'public.teacher_list_prices()', 'execute')
  and not has_function_privilege('anon', 'public.teacher_list_assistants()', 'execute'),
  'ADM-05 / ADM-08: anon cannot execute the sales reads');

select * from finish();
rollback;
