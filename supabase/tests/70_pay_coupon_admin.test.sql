-- PAY-05 / ADM-05: coupon admin RPCs (teacher_list_coupons, teacher_save_coupon) and the zero-amount
-- guard in create_order. From templates/test.sql.
begin;
create extension if not exists pgtap with schema extensions;
select plan(54);

select tests.create_supabase_user('pay70_teacher', 'pay70_teacher@example.test');
select tests.create_supabase_user('pay70_asst', 'pay70_asst@example.test');
select tests.create_supabase_user('pay70_s1', 'pay70_s1@example.test');
select tests.create_supabase_user('pay70_s2', 'pay70_s2@example.test');
update public.profiles set role = 'teacher' where id = tests.get_supabase_uid('pay70_teacher');
update public.profiles set role = 'assistant' where id = tests.get_supabase_uid('pay70_asst');

-- SAT: published, EGP 1000.00. EST: draft, no price.
insert into public.courses (id, code, title, slug, is_published, sort) values
  ('00000000-0000-0000-0000-0000000070c1', 'SAT', 'Pay70 SAT', 'pay70-sat', true, 1),
  ('00000000-0000-0000-0000-0000000070c2', 'EST', 'Pay70 EST Draft', 'pay70-est', false, 2);
insert into public.prices (course_id, currency, amount_minor, kind, active) values
  ('00000000-0000-0000-0000-0000000070c1', 'EGP', 100000, 'full', true);

-- Coupons made in SQL: odd code, status cases, and a 100% coupon (S4-4 safety net).
insert into public.coupons (code, course_id, percent_off, amount_off_minor, currency, max_uses, used_count, expires_at, active) values
  ('OLD CODE', null, 10, null, null, null, 0, null, true),
  ('ST_ACTIVE', null, 10, null, null, 5, 1, now() + interval '1 day', true),
  ('ST_INACTIVE', null, 10, null, null, null, 0, now() - interval '1 day', false),
  ('ST_EXPIRED', null, 10, null, null, null, 0, now() - interval '1 day', true),
  ('ST_USEDUP', null, 10, null, null, 2, 2, null, true),
  ('FREE100', null, 100, null, null, null, 0, null, true);

-- Teacher: create ----------------------------------------------------------------------------------
select tests.authenticate_as('pay70_teacher');
select set_config('test.c1', public.teacher_save_coupon(null, ' spring10 ', null, 10, null, null, null, true)::text, true);
select is(current_setting('test.c1')::jsonb -> 'ok', 'true'::jsonb, 'PAY-05: teacher creates a percent coupon');
select is((select cp.code from public.coupons cp where cp.id = (current_setting('test.c1')::jsonb ->> 'id')::uuid),
  'SPRING10', 'PAY-05: the code is trimmed and stored in capitals');
select is((select cp.currency from public.coupons cp where cp.id = (current_setting('test.c1')::jsonb ->> 'id')::uuid),
  null, 'PAY-05: a percent coupon has no currency');
select set_config('test.c2', public.teacher_save_coupon(null, 'off200', '00000000-0000-0000-0000-0000000070c1',
  null, 20000, 3, null, true)::text, true);
select is(current_setting('test.c2')::jsonb -> 'ok', 'true'::jsonb, 'PAY-05: teacher creates a fixed coupon for a course');
select is((select cp.currency from public.coupons cp where cp.id = (current_setting('test.c2')::jsonb ->> 'id')::uuid),
  'EGP', 'PAY-05: a fixed coupon is stored in EGP');
select is((select cp.max_uses from public.coupons cp where cp.id = (current_setting('test.c2')::jsonb ->> 'id')::uuid),
  3, 'PAY-05: max uses is stored');

-- invalid_input ------------------------------------------------------------------------------------
select throws_ok($$ select public.teacher_save_coupon(null, 'BOTH', null, 10, 5000, null, null, true) $$,
  'P0001', 'invalid_input', 'PAY-05: both discounts is invalid_input');
select throws_ok($$ select public.teacher_save_coupon(null, 'NEITHER', null, null, null, null, null, true) $$,
  'P0001', 'invalid_input', 'PAY-05: no discount is invalid_input');
select throws_ok($$ select public.teacher_save_coupon(null, 'ZERO', null, 0, null, null, null, true) $$,
  'P0001', 'invalid_input', 'PAY-05: percent 0 is invalid_input');
select throws_ok($$ select public.teacher_save_coupon(null, 'OVER', null, 101, null, null, null, true) $$,
  'P0001', 'invalid_input', 'PAY-05: percent 101 is invalid_input');
select throws_ok($$ select public.teacher_save_coupon(null, 'AMT0', null, null, 0, null, null, true) $$,
  'P0001', 'invalid_input', 'PAY-05: amount 0 is invalid_input');
select throws_ok($$ select public.teacher_save_coupon(null, 'USES0', null, 10, null, 0, null, true) $$,
  'P0001', 'invalid_input', 'PAY-05: max uses 0 is invalid_input');
select throws_ok($$ select public.teacher_save_coupon(null, 'HAS SPACE', null, 10, null, null, null, true) $$,
  'P0001', 'invalid_input', 'PAY-05: a code with a space inside is invalid_input');
select throws_ok($$ select public.teacher_save_coupon(null, 'AB', null, 10, null, null, null, true) $$,
  'P0001', 'invalid_input', 'PAY-05: a 2-character code is invalid_input');
select throws_ok($$ select public.teacher_save_coupon(null, 'NOCOURSE', gen_random_uuid(), 10, null, null, null, true) $$,
  'P0001', 'invalid_input', 'PAY-05: an unknown course is invalid_input');
select throws_ok($$ select public.teacher_save_coupon(null, 'NOACTIVE', null, 10, null, null, null, null) $$,
  'P0001', 'invalid_input', 'PAY-05: a null active flag is invalid_input');

-- Duplicate, unknown id, code changes -----------------------------------------------------------------
select throws_ok($$ select public.teacher_save_coupon(null, 'spring10', null, 20, null, null, null, true) $$,
  'P0001', 'coupon_code_taken', 'PAY-05: a duplicate code in another case is coupon_code_taken');
select throws_ok($$ select public.teacher_save_coupon(gen_random_uuid(), 'WHATEVER', null, 10, null, null, null, true) $$,
  'P0001', 'coupon_not_found', 'PAY-05: an unknown id is coupon_not_found');
select throws_ok(format($$ select public.teacher_save_coupon(%L, 'RENAMED', null, 10, null, null, null, true) $$,
  current_setting('test.c1')::jsonb ->> 'id'),
  'P0001', 'invalid_input', 'PAY-05: an update that changes the code is invalid_input');
select is(public.teacher_save_coupon((select cp.id from public.coupons cp where cp.code = 'OLD CODE'),
  'OLD CODE', null, 10, null, null, null, false) -> 'ok', 'true'::jsonb,
  'PAY-05: a coupon made in SQL with an odd code can still be deactivated');
select is((select cp.code from public.coupons cp where cp.active = false and cp.code like 'OLD%'), 'OLD CODE',
  'PAY-05: the odd code stays as it was');

-- coupon_covers_price ---------------------------------------------------------------------------------
select throws_ok($$ select public.teacher_save_coupon(null, 'FREE1', '00000000-0000-0000-0000-0000000070c1', 100, null, null, null, true) $$,
  'P0001', 'coupon_covers_price', 'PAY-05: an active 100% coupon is refused');
select throws_ok($$ select public.teacher_save_coupon(null, 'FREE2', '00000000-0000-0000-0000-0000000070c1', null, 100000, null, null, true) $$,
  'P0001', 'coupon_covers_price', 'PAY-05: an active fixed coupon equal to the price is refused');
select throws_ok($$ select public.teacher_save_coupon(null, 'FREE3', null, null, 100000, null, null, true) $$,
  'P0001', 'coupon_covers_price', 'PAY-05: an All courses fixed coupon at the cheapest price is refused');
select throws_ok($$ select public.teacher_save_coupon(null, 'FREE4', null, 100, null, null, null, true) $$,
  'P0001', 'coupon_covers_price', 'PAY-05: an All courses 100% coupon is refused');
select is(public.teacher_save_coupon(null, 'FREE5', '00000000-0000-0000-0000-0000000070c1', 100, null, null, null, false) -> 'ok',
  'true'::jsonb, 'PAY-05: the same coupon saves when it is inactive');
select is(public.teacher_save_coupon(null, 'DRAFTONLY', '00000000-0000-0000-0000-0000000070c2', null, 999999, null, null, true) -> 'ok',
  'true'::jsonb, 'PAY-05: a coupon for a course without a price only refuses 100%');

-- A student uses SPRING10: the coupon locks -------------------------------------------------------------
select tests.authenticate_as('pay70_s1');
select is((public.create_order('00000000-0000-0000-0000-0000000070c1', 'instapay', current_date + 60, 'spring10')
  -> 'order' ->> 'amount_minor')::int, 90000, 'PAY-05: a lowercase coupon code gives the discounted amount');
select tests.authenticate_as('pay70_teacher');
select is((select e ->> 'locked' from jsonb_array_elements(public.teacher_list_coupons()) e where e ->> 'code' = 'SPRING10'),
  'true', 'PAY-05: a coupon used by an order is locked');
select is((select e ->> 'locked' from jsonb_array_elements(public.teacher_list_coupons()) e where e ->> 'code' = 'OFF200'),
  'false', 'PAY-05: an unused coupon is not locked');
select throws_ok(format($$ select public.teacher_save_coupon(%L, 'SPRING10', null, 20, null, null, null, true) $$,
  current_setting('test.c1')::jsonb ->> 'id'),
  'P0001', 'in_use', 'PAY-05: changing the percent of a locked coupon is in_use');
select throws_ok(format($$ select public.teacher_save_coupon(%L, 'SPRING10', null, null, 5000, null, null, true) $$,
  current_setting('test.c1')::jsonb ->> 'id'),
  'P0001', 'in_use', 'PAY-05: changing the amount of a locked coupon is in_use');
select throws_ok(format($$ select public.teacher_save_coupon(%L, 'SPRING10', '00000000-0000-0000-0000-0000000070c1', 10, null, null, null, true) $$,
  current_setting('test.c1')::jsonb ->> 'id'),
  'P0001', 'in_use', 'PAY-05: changing the course of a locked coupon is in_use');
select is(public.teacher_save_coupon((current_setting('test.c1')::jsonb ->> 'id')::uuid, 'spring10', null, 10, null, 7,
  '2030-01-01T00:00:00Z', true) -> 'ok', 'true'::jsonb, 'PAY-05: max uses and expiry of a locked coupon can change');
select is((select e ->> 'max_uses' from jsonb_array_elements(public.teacher_list_coupons()) e where e ->> 'code' = 'SPRING10'),
  '7', 'PAY-05: the new max uses is listed');
select is(public.teacher_save_coupon((current_setting('test.c1')::jsonb ->> 'id')::uuid, 'SPRING10', null, 10, null, 7,
  '2030-01-01T00:00:00Z', false) -> 'ok', 'true'::jsonb, 'PAY-05: a locked coupon can be deactivated');
select is((select e ->> 'status' from jsonb_array_elements(public.teacher_list_coupons()) e where e ->> 'code' = 'SPRING10'),
  'inactive', 'PAY-05: the deactivated coupon is inactive');
select is((select o.amount_minor from public.orders o
  where o.coupon_id = (current_setting('test.c1')::jsonb ->> 'id')::uuid), 90000,
  'PAY-05: the open order keeps its locked amount');

-- Status ----------------------------------------------------------------------------------------------
select is((select e ->> 'status' from jsonb_array_elements(public.teacher_list_coupons()) e where e ->> 'code' = 'ST_ACTIVE'),
  'active', 'PAY-05: status active');
select is((select e ->> 'status' from jsonb_array_elements(public.teacher_list_coupons()) e where e ->> 'code' = 'ST_EXPIRED'),
  'expired', 'PAY-05: status expired');
select is((select e ->> 'status' from jsonb_array_elements(public.teacher_list_coupons()) e where e ->> 'code' = 'ST_USEDUP'),
  'used_up', 'PAY-05: status used_up');
select is((select e ->> 'status' from jsonb_array_elements(public.teacher_list_coupons()) e where e ->> 'code' = 'ST_INACTIVE'),
  'inactive', 'PAY-05: inactive wins over expired');
select is((select e ->> 'course_title' from jsonb_array_elements(public.teacher_list_coupons()) e where e ->> 'code' = 'OFF200'),
  'Pay70 SAT', 'PAY-05: the list carries the course title');

-- A 100% coupon made in SQL cannot create a free order -------------------------------------------------
select tests.authenticate_as('pay70_s2');
select is(public.create_order('00000000-0000-0000-0000-0000000070c1', 'instapay', current_date + 60, 'FREE100'),
  '{"ok":false,"error":"invalid_coupon"}'::jsonb, 'PAY-05: a coupon that makes the order free is invalid_coupon');
select tests.clear_authentication();
reset role;
select is((select count(*)::int from public.orders where user_id = tests.get_supabase_uid('pay70_s2')), 0,
  'PAY-05: no order is left behind');

-- Audit -----------------------------------------------------------------------------------------------
select is((select count(*)::int from public.audit_log
  where action = 'payment.coupon_save' and entity = 'coupons'
    and entity_id = (current_setting('test.c2')::jsonb ->> 'id')::uuid), 1,
  'PAY-05: one audit row per save');
select is((select a.diff ->> 'created' from public.audit_log a
  where a.action = 'payment.coupon_save' and a.entity_id = (current_setting('test.c2')::jsonb ->> 'id')::uuid),
  'true', 'PAY-05: the audit diff records the creation');

-- Assistant, student, anon ----------------------------------------------------------------------------
select tests.authenticate_as('pay70_asst');
select throws_ok($$ select public.teacher_list_coupons() $$, 'P0001', 'forbidden',
  'PAY-05: assistant cannot list coupons');
select throws_ok($$ select public.teacher_save_coupon(null, 'ASSTCODE', null, 10, null, null, null, true) $$,
  'P0001', 'forbidden', 'PAY-05: assistant cannot save a coupon');
select is((select count(*)::int from public.coupons), 0, 'PAY-05: assistant reads no coupon rows');
select tests.authenticate_as('pay70_s1');
select throws_ok($$ select public.teacher_list_coupons() $$, 'P0001', 'forbidden',
  'PAY-05: student cannot list coupons');
select throws_ok($$ select public.teacher_save_coupon(null, 'STUDENTCODE', null, 10, null, null, null, true) $$,
  'P0001', 'forbidden', 'PAY-05: student cannot save a coupon');
select tests.clear_authentication();
select ok(not has_function_privilege('anon', 'public.teacher_list_coupons()', 'execute')
  and not has_function_privilege('anon',
    'public.teacher_save_coupon(uuid,text,uuid,integer,integer,integer,timestamp with time zone,boolean)', 'execute'),
  'PAY-05: anon cannot execute the coupon RPCs');
select ok(has_function_privilege('authenticated', 'public.teacher_list_coupons()', 'execute'),
  'PAY-05: authenticated can execute the coupon list');

select * from finish();
rollback;
