-- PAY-02: lapsed orders expire on a schedule. From templates/test.sql.
begin;
create extension if not exists pgtap with schema extensions;
select plan(12);

select tests.create_supabase_user('pay64_a', 'pay64_a@example.test');
select tests.create_supabase_user('pay64_b', 'pay64_b@example.test');
select tests.create_supabase_user('pay64_c', 'pay64_c@example.test');
select tests.create_supabase_user('pay64_d', 'pay64_d@example.test');
select tests.create_supabase_user('pay64_e', 'pay64_e@example.test');

insert into public.courses (id, code, title, slug, is_published) values
  ('00000000-0000-0000-0000-0000000064c1', 'SAT', 'Pay64 SAT', 'pay64-sat', true);
insert into public.prices (id, course_id, currency, amount_minor, kind) values
  ('00000000-0000-0000-0000-0000000064a1', '00000000-0000-0000-0000-0000000064c1', 'EGP', 100000, 'full');
insert into public.orders (id, user_id, course_id, price_id, amount_minor, currency, status, payment_method,
                           target_test_date, expires_at, decided_at) values
  ('00000000-0000-0000-0000-0000000064b1', tests.get_supabase_uid('pay64_a'), '00000000-0000-0000-0000-0000000064c1',
   '00000000-0000-0000-0000-0000000064a1', 100000, 'EGP', 'awaiting_payment', 'instapay', current_date + 60, now() - interval '1 minute', null),
  ('00000000-0000-0000-0000-0000000064b2', tests.get_supabase_uid('pay64_b'), '00000000-0000-0000-0000-0000000064c1',
   '00000000-0000-0000-0000-0000000064a1', 100000, 'EGP', 'awaiting_payment', 'instapay', current_date + 60, now() + interval '1 hour', null),
  ('00000000-0000-0000-0000-0000000064b3', tests.get_supabase_uid('pay64_c'), '00000000-0000-0000-0000-0000000064c1',
   '00000000-0000-0000-0000-0000000064a1', 100000, 'EGP', 'under_review', 'instapay', current_date + 60, now() - interval '1 day', null),
  ('00000000-0000-0000-0000-0000000064b4', tests.get_supabase_uid('pay64_d'), '00000000-0000-0000-0000-0000000064c1',
   '00000000-0000-0000-0000-0000000064a1', 100000, 'EGP', 'rejected', 'instapay', current_date + 60, now() - interval '5 days', now() - interval '49 hours'),
  ('00000000-0000-0000-0000-0000000064b5', tests.get_supabase_uid('pay64_e'), '00000000-0000-0000-0000-0000000064c1',
   '00000000-0000-0000-0000-0000000064a1', 100000, 'EGP', 'rejected', 'instapay', current_date + 60, now() - interval '5 days', now() - interval '1 hour');

select ok(not has_function_privilege('authenticated', 'private.expire_open_orders()', 'execute')
  and not has_function_privilege('anon', 'private.expire_open_orders()', 'execute'),
  'PAY-02: the expiry job is not callable by API roles');
select is(private.expire_open_orders(), 2, 'PAY-02: the lapsed unpaid order and the lapsed rejected order expire');
select is((select status::text from public.orders where id = '00000000-0000-0000-0000-0000000064b1'), 'expired',
  'PAY-02: an unpaid lapsed order is expired');
select is((select status::text from public.orders where id = '00000000-0000-0000-0000-0000000064b2'), 'awaiting_payment',
  'PAY-02: an order inside its window is untouched');
select is((select status::text from public.orders where id = '00000000-0000-0000-0000-0000000064b3'), 'under_review',
  'PAY-02: an order under review never expires');
select is((select status::text from public.orders where id = '00000000-0000-0000-0000-0000000064b4'), 'expired',
  'PAY-02: a rejected order expires order_expiry_hours after the rejection');
select is((select status::text from public.orders where id = '00000000-0000-0000-0000-0000000064b5'), 'rejected',
  'PAY-02: a rejected order inside the window stays rejected');
select is(private.expire_open_orders(), 0, 'PAY-02: the job is idempotent');
select is((select count(*)::int from cron.job where jobname = 'expire-orders' and schedule = '*/10 * * * *'), 1,
  'PAY-02: expire-orders is scheduled every 10 minutes');

-- An expired order frees the slot: the student can order again (unpaid and rejected alike).
select tests.authenticate_as('pay64_a');
select is(public.create_order('00000000-0000-0000-0000-0000000064c1', 'instapay', current_date + 60, null) ->> 'ok',
  'true', 'PAY-02: after expiry the student can create a new order');
select tests.authenticate_as('pay64_d');
select is(public.create_order('00000000-0000-0000-0000-0000000064c1', 'instapay', current_date + 60, null) ->> 'ok',
  'true', 'PAY-02: after a rejected order expires the student can order the course again');

-- Upload and submit follow the same window.
select tests.clear_authentication();
reset role;
update public.orders set status = 'rejected', decided_at = now() - interval '49 hours', expires_at = now() - interval '5 days'
  where id = '00000000-0000-0000-0000-0000000064b5';
select tests.authenticate_as('pay64_e');
select throws_ok(format($$ insert into storage.objects (bucket_id, name, owner)
  values ('payment-proofs', %L, auth.uid()) $$, auth.uid() || '/00000000-0000-0000-0000-0000000064b5/late.png'),
  '42501', null, 'PAY-03: a rejected order past the window takes no upload');

select * from finish();
rollback;
