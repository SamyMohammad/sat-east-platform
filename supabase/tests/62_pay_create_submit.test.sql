-- PAY-02 / PAY-03 / PAY-05: create_order locks the amount on the server; submit_payment_proof
-- validates the proof. From templates/test.sql.
begin;
create extension if not exists pgtap with schema extensions;
select plan(38);

select tests.create_supabase_user('pay62_a', 'pay62_a@example.test');
select tests.create_supabase_user('pay62_b', 'pay62_b@example.test');
select tests.create_supabase_user('pay62_c', 'pay62_c@example.test');
select tests.create_supabase_user('pay62_rate', 'pay62_rate@example.test');

insert into public.courses (id, code, title, slug, is_published) values
  ('00000000-0000-0000-0000-0000000062c1', 'SAT', 'Pay62 SAT', 'pay62-sat', true),
  ('00000000-0000-0000-0000-0000000062c2', 'EST', 'Pay62 No Price', 'pay62-noprice', true);
insert into public.prices (id, course_id, currency, amount_minor, kind) values
  ('00000000-0000-0000-0000-0000000062a1', '00000000-0000-0000-0000-0000000062c1', 'EGP', 100000, 'full'),
  ('00000000-0000-0000-0000-0000000062a2', '00000000-0000-0000-0000-0000000062c1', 'USD', 5000, 'full'),
  ('00000000-0000-0000-0000-0000000062a3', '00000000-0000-0000-0000-0000000062c2', 'USD', 5000, 'full');
insert into public.coupons (code, course_id, percent_off, amount_off_minor, currency, max_uses, used_count, expires_at, active) values
  ('TEN', null, 10, null, null, null, 0, null, true),
  ('OFF200', '00000000-0000-0000-0000-0000000062c1', null, 20000, 'EGP', null, 0, null, true),
  ('ONCE', null, 50, null, null, 1, 1, null, true),
  ('OLD', null, 10, null, null, null, 0, now() - interval '1 day', true),
  ('DEAD', null, 10, null, null, null, 0, null, false),
  ('OTHERCOURSE', '00000000-0000-0000-0000-0000000062c2', 10, null, null, null, 0, null, true);

-- Student A: order creation ------------------------------------------------------------------------
select tests.authenticate_as('pay62_a');
select set_config('test.o1', public.create_order('00000000-0000-0000-0000-0000000062c1', 'instapay',
  current_date + 60, null)::text, true);
select is(current_setting('test.o1')::jsonb -> 'ok', 'true'::jsonb, 'PAY-02: student creates an order');
select is((current_setting('test.o1')::jsonb -> 'order' ->> 'amount_minor')::int, 100000,
  'PAY-02: amount comes from the EGP price, not from the client');
select is(current_setting('test.o1')::jsonb -> 'order' ->> 'currency', 'EGP', 'PAY-02: order is in EGP');
select is(current_setting('test.o1')::jsonb -> 'order' ->> 'status', 'awaiting_payment',
  'PAY-02: new order awaits payment');
select is((current_setting('test.o1')::jsonb -> 'order' ->> 'expires_at')::timestamptz,
  now() + interval '48 hours', 'PAY-02: expiry comes from order_expiry_hours');
select ok(current_setting('test.o1')::jsonb ? 'receiver', 'PAY-02: response carries the receiver details');
select is(public.create_order('00000000-0000-0000-0000-0000000062c1', 'wallet', current_date + 60, null),
  jsonb_build_object('ok', false, 'error', 'order_open_exists',
    'order_id', current_setting('test.o1')::jsonb -> 'order' -> 'id'),
  'PAY-02: a second open order for the same course is refused');
select is(public.create_order('00000000-0000-0000-0000-0000000062c2', 'instapay', current_date + 60, null),
  '{"ok":false,"error":"price_unavailable"}'::jsonb, 'PAY-02: a course with no EGP price is price_unavailable');
select is(public.create_order(gen_random_uuid(), 'instapay', current_date + 60, null),
  '{"ok":false,"error":"course_not_found"}'::jsonb, 'PAY-02: an unknown course is course_not_found');
select throws_ok($$ select public.create_order('00000000-0000-0000-0000-0000000062c1', 'paypal', current_date + 60, null) $$,
  'P0001', 'invalid_input', 'PAY-02: unknown method is invalid_input');
select throws_ok($$ select public.create_order('00000000-0000-0000-0000-0000000062c1', 'wallet', current_date - 5, null) $$,
  'P0001', 'invalid_input', 'PAY-07: a past test date is invalid_input');
select throws_ok($$ select public.create_order('00000000-0000-0000-0000-0000000062c1', 'wallet', null, null) $$,
  'P0001', 'invalid_input', 'PAY-07: a missing test date is invalid_input');

-- Coupons (checked in a second student's name so the first order does not interfere)
select tests.authenticate_as('pay62_b');
select is((public.create_order('00000000-0000-0000-0000-0000000062c1', 'wallet', current_date + 60, ' ten ')
  -> 'order' ->> 'amount_minor')::int, 90000, 'PAY-05: percent coupon is applied server-side');
select tests.authenticate_as('pay62_c');
select is((public.create_order('00000000-0000-0000-0000-0000000062c1', 'wallet', current_date + 60, 'OFF200')
  -> 'order' ->> 'amount_minor')::int, 80000, 'PAY-05: fixed-amount coupon is applied server-side');
select tests.clear_authentication();
reset role;
select is((select used_count from public.coupons where code = 'TEN'), 0,
  'PAY-05: coupon use count is not incremented at creation');
delete from public.orders where user_id in (tests.get_supabase_uid('pay62_b'), tests.get_supabase_uid('pay62_c'));

select tests.authenticate_as('pay62_b');
select is(public.create_order('00000000-0000-0000-0000-0000000062c1', 'wallet', current_date + 60, 'ONCE'),
  '{"ok":false,"error":"invalid_coupon"}'::jsonb, 'PAY-05: a used-up coupon is invalid_coupon');
select is(public.create_order('00000000-0000-0000-0000-0000000062c1', 'wallet', current_date + 60, 'OLD'),
  '{"ok":false,"error":"invalid_coupon"}'::jsonb, 'PAY-05: an expired coupon is invalid_coupon');
select is(public.create_order('00000000-0000-0000-0000-0000000062c1', 'wallet', current_date + 60, 'DEAD'),
  '{"ok":false,"error":"invalid_coupon"}'::jsonb, 'PAY-05: an inactive coupon is invalid_coupon');
select is(public.create_order('00000000-0000-0000-0000-0000000062c1', 'wallet', current_date + 60, 'OTHERCOURSE'),
  '{"ok":false,"error":"invalid_coupon"}'::jsonb, 'PAY-05: a coupon for another course is invalid_coupon');
select is(public.create_order('00000000-0000-0000-0000-0000000062c1', 'wallet', current_date + 60, 'NOPE'),
  '{"ok":false,"error":"invalid_coupon"}'::jsonb, 'PAY-05: an unknown coupon is invalid_coupon');
select is((select count(*)::int from public.orders), 0, 'PAY-05: failed coupon attempts leave no order');

-- Active enrolment blocks a new order
select tests.clear_authentication();
reset role;
insert into public.enrollments (user_id, course_id, status, starts_at, expires_at) values
  (tests.get_supabase_uid('pay62_b'), '00000000-0000-0000-0000-0000000062c1', 'active', now(), now() + interval '30 days');
select tests.authenticate_as('pay62_b');
select is(public.create_order('00000000-0000-0000-0000-0000000062c1', 'wallet', current_date + 60, null),
  '{"ok":false,"error":"already_enrolled"}'::jsonb, 'PAY-02: an active enrolment blocks a new order');

-- Rate limit ---------------------------------------------------------------------------------------
select tests.clear_authentication();
reset role;
update public.settings set value = '2'::jsonb where key = 'rate_order_per_hour';
select tests.authenticate_as('pay62_rate');
select public.create_order('00000000-0000-0000-0000-0000000062c2', 'wallet', current_date + 60, null);
select public.create_order('00000000-0000-0000-0000-0000000062c2', 'wallet', current_date + 60, null);
select throws_ok($$ select public.create_order('00000000-0000-0000-0000-0000000062c2', 'wallet', current_date + 60, null) $$,
  'P0001', 'rate_limited', 'PAY-02: order creation is rate limited');

-- Proof submission (student A, order o1 awaiting payment) ----------------------------------------------
select tests.clear_authentication();
reset role;
select set_config('test.a_uid', tests.get_supabase_uid('pay62_a')::text, true);
select set_config('test.a_path', current_setting('test.a_uid') || '/' ||
  (current_setting('test.o1')::jsonb -> 'order' ->> 'id') || '/receipt.png', true);
select set_config('test.a_oid', current_setting('test.o1')::jsonb -> 'order' ->> 'id', true);
select tests.authenticate_as('pay62_a');

select is(public.submit_payment_proof(current_setting('test.a_oid')::uuid, 'TXN-1001', '01000000001',
  current_setting('test.a_path')), '{"ok":false,"error":"proof_missing"}'::jsonb,
  'PAY-03: the screenshot object must exist');

select tests.clear_authentication();
reset role;
insert into storage.objects (bucket_id, name, owner) values
  ('payment-proofs', current_setting('test.a_path'), tests.get_supabase_uid('pay62_a')),
  ('payment-proofs', tests.get_supabase_uid('pay62_b') || '/00000000-0000-0000-0000-0000000062ff/x.png',
   tests.get_supabase_uid('pay62_b'));
select tests.authenticate_as('pay62_a');

select throws_ok(format($$ select public.submit_payment_proof(%L, 'TXN-1001', '01000000001', %L) $$,
  current_setting('test.a_oid'), tests.get_supabase_uid('pay62_b') || '/00000000-0000-0000-0000-0000000062ff/x.png'),
  'P0001', 'invalid_input', 'PAY-03: a path outside the caller''s order folder is invalid_input');
select throws_ok(format($$ select public.submit_payment_proof(%L, '  ', '01000000001', %L) $$,
  current_setting('test.a_oid'), current_setting('test.a_path')),
  'P0001', 'invalid_input', 'PAY-03: a blank reference is invalid_input');
select is((select public.submit_payment_proof(x.id, 'TXN-1001', '01000000001',
  current_setting('test.a_uid') || '/' || x.id || '/r.png') from (select gen_random_uuid() as id) x),
  '{"ok":false,"error":"order_not_found"}'::jsonb, 'PAY-03: unknown order is order_not_found');
select tests.authenticate_as('pay62_b');
select is(public.submit_payment_proof(current_setting('test.a_oid')::uuid, 'TXN-1001', '01000000001',
  tests.get_supabase_uid('pay62_b') || '/' || current_setting('test.a_oid') || '/r.png'),
  '{"ok":false,"error":"order_not_found"}'::jsonb,
  'PAY-03: another student''s order is order_not_found');

select tests.authenticate_as('pay62_a');
select is(public.submit_payment_proof(current_setting('test.a_oid')::uuid, ' txn-1001 ', '01000000001',
  current_setting('test.a_path')), jsonb_build_object('ok', true, 'order_id', current_setting('test.a_oid')::uuid, 'status', 'under_review'),
  'PAY-03: a valid proof moves the order to under_review');
select tests.clear_authentication();
reset role;
select is((select status::text from public.orders where id = current_setting('test.a_oid')::uuid), 'under_review',
  'PAY-03: order status is under_review');
select is((select reference from public.payment_proofs where order_id = current_setting('test.a_oid')::uuid),
  'txn-1001', 'PAY-03: reference is stored trimmed');
select tests.authenticate_as('pay62_a');
select is(public.submit_payment_proof(current_setting('test.a_oid')::uuid, 'TXN-1002', '01000000001',
  current_setting('test.a_path')), '{"ok":false,"error":"order_not_open"}'::jsonb,
  'PAY-03: an order under review accepts no second proof');

-- A reference can be used once per method, across orders
select tests.clear_authentication();
reset role;
select tests.authenticate_as('pay62_c');
select set_config('test.c_oid', public.create_order('00000000-0000-0000-0000-0000000062c1', 'instapay',
  current_date + 60, null) -> 'order' ->> 'id', true);
select tests.clear_authentication();
reset role;
insert into storage.objects (bucket_id, name, owner) values
  ('payment-proofs', tests.get_supabase_uid('pay62_c') || '/' || current_setting('test.c_oid') || '/r.png',
   tests.get_supabase_uid('pay62_c'));
select tests.authenticate_as('pay62_c');
select is(public.submit_payment_proof(current_setting('test.c_oid')::uuid, 'TXN-1001', '01000000003',
  tests.get_supabase_uid('pay62_c') || '/' || current_setting('test.c_oid') || '/r.png'),
  '{"ok":false,"error":"duplicate_reference"}'::jsonb, 'PAY-03: a reused reference is duplicate_reference');

-- Expired order
select tests.clear_authentication();
reset role;
update public.orders set expires_at = now() - interval '1 minute' where id = current_setting('test.c_oid')::uuid;
select tests.authenticate_as('pay62_c');
select is(public.submit_payment_proof(current_setting('test.c_oid')::uuid, 'TXN-2002', '01000000003',
  tests.get_supabase_uid('pay62_c') || '/' || current_setting('test.c_oid') || '/r.png'),
  '{"ok":false,"error":"order_expired"}'::jsonb, 'PAY-02: a lapsed order is order_expired');

-- A rejected order past order_expiry_hours takes no proof either
select tests.clear_authentication();
reset role;
update public.orders set status = 'rejected', decided_at = now() - interval '49 hours', expires_at = now() + interval '1 day'
  where id = current_setting('test.c_oid')::uuid;
select tests.authenticate_as('pay62_c');
select is(public.submit_payment_proof(current_setting('test.c_oid')::uuid, 'TXN-3003', '01000000003',
  tests.get_supabase_uid('pay62_c') || '/' || current_setting('test.c_oid') || '/r.png'),
  '{"ok":false,"error":"order_expired"}'::jsonb, 'PAY-02: a rejected order past the window is order_expired');

-- get_my_orders and anon -------------------------------------------------------------------------
select tests.authenticate_as('pay62_a');
select is(jsonb_array_length(public.get_my_orders(null)), 1, 'PAY-02: get_my_orders lists own orders');
select is(jsonb_array_length(public.get_my_orders('00000000-0000-0000-0000-0000000062c2')), 0,
  'PAY-02: get_my_orders filters by course');
select tests.clear_authentication();
select ok(not has_function_privilege('anon', 'public.create_order(uuid,text,date,text)', 'execute')
  and not has_function_privilege('anon', 'public.submit_payment_proof(uuid,text,text,text)', 'execute')
  and not has_function_privilege('anon', 'public.get_my_orders(uuid)', 'execute'),
  'PAY-02: anon cannot execute the student RPCs');

select * from finish();
rollback;
