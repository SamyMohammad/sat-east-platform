-- PAY-02: a student cancels an order that is still awaiting payment. From templates/test.sql.
begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

select tests.create_supabase_user('pay65_s1', 'pay65_s1@example.test');
select tests.create_supabase_user('pay65_s2', 'pay65_s2@example.test');

insert into public.courses (id, code, title, slug, is_published) values
  ('00000000-0000-0000-0000-0000000065c1', 'SAT', 'Pay65 SAT', 'pay65-sat', true);
insert into public.prices (id, course_id, currency, amount_minor, kind) values
  ('00000000-0000-0000-0000-0000000065a1', '00000000-0000-0000-0000-0000000065c1', 'EGP', 100000, 'full');

-- s1: awaiting_payment (b1); s2: under_review (b2).
insert into public.orders (id, user_id, course_id, price_id, amount_minor, currency, status,
                           payment_method, target_test_date, expires_at) values
  ('00000000-0000-0000-0000-0000000065b1', tests.get_supabase_uid('pay65_s1'),
   '00000000-0000-0000-0000-0000000065c1', '00000000-0000-0000-0000-0000000065a1',
   100000, 'EGP', 'awaiting_payment', 'instapay', current_date + 100, now() + interval '1 day'),
  ('00000000-0000-0000-0000-0000000065b2', tests.get_supabase_uid('pay65_s2'),
   '00000000-0000-0000-0000-0000000065c1', '00000000-0000-0000-0000-0000000065a1',
   100000, 'EGP', 'under_review', 'wallet', current_date + 100, now() + interval '1 day');

-- Grants -----------------------------------------------------------------------------------------------
select is(has_function_privilege('anon', 'public.cancel_my_order(uuid)', 'execute'), false,
  'PAY-02: anon cannot execute cancel_my_order');
select is(has_function_privilege('authenticated', 'public.cancel_my_order(uuid)', 'execute'), true,
  'PAY-02: authenticated can execute cancel_my_order');

-- get_my_orders course fields ----------------------------------------------------------------------------
select tests.authenticate_as('pay65_s1');
select is(public.get_my_orders(null) -> 0 ->> 'course_title', 'Pay65 SAT',
  'PAY-02: get_my_orders returns course_title');
select is(public.get_my_orders(null) -> 0 ->> 'course_slug', 'pay65-sat',
  'PAY-02: get_my_orders returns course_slug');

-- Cancel -------------------------------------------------------------------------------------------------
select is(public.cancel_my_order('00000000-0000-0000-0000-0000000065b1') ->> 'ok', 'true',
  'PAY-02: the owner cancels an order awaiting payment');
select is(public.get_my_orders(null) -> 0 ->> 'status', 'cancelled',
  'PAY-02: the order is cancelled');
select is(public.cancel_my_order('00000000-0000-0000-0000-0000000065b1') ->> 'error', 'order_not_open',
  'PAY-02: a second cancel is order_not_open');
select is(public.cancel_my_order(gen_random_uuid()) ->> 'error', 'order_not_found',
  'PAY-02: an unknown order is order_not_found');

-- After a cancel the student can order again (cancelled is outside the open-order unique index).
select is(public.create_order('00000000-0000-0000-0000-0000000065c1', 'wallet', current_date + 100, null) ->> 'ok',
  'true', 'PAY-02: a new order succeeds after a cancel');

-- Other users / other states ---------------------------------------------------------------------------
select is(public.cancel_my_order('00000000-0000-0000-0000-0000000065b2') ->> 'error', 'order_not_found',
  'PAY-02: another student''s order is order_not_found');
select tests.authenticate_as('pay65_s2');
select is(public.cancel_my_order('00000000-0000-0000-0000-0000000065b2') ->> 'error', 'order_not_open',
  'PAY-02: an order under review cannot be cancelled');
select throws_ok($$ select public.cancel_my_order(null) $$, 'P0001', 'invalid_input',
  'PAY-02: a null order id is invalid_input');

select * from finish();
rollback;
