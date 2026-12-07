-- PAY-02 / PAY-03 / NFR-08: orders, payment proofs and the proof bucket are visible to the owner
-- and to reviewers only. From templates/test.sql.
begin;
create extension if not exists pgtap with schema extensions;
select plan(24);

select tests.create_supabase_user('pay61_a', 'pay61_a@example.test');
select tests.create_supabase_user('pay61_b', 'pay61_b@example.test');
select tests.create_supabase_user('pay61_asst', 'pay61_asst@example.test');
select tests.create_supabase_user('pay61_teacher', 'pay61_teacher@example.test');
update public.profiles set role = 'assistant' where id = tests.get_supabase_uid('pay61_asst');
update public.profiles set role = 'teacher' where id = tests.get_supabase_uid('pay61_teacher');

insert into public.courses (id, code, title, slug, is_published) values
  ('00000000-0000-0000-0000-0000000061c1', 'SAT', 'Pay61 SAT', 'pay61-sat', true);
insert into public.prices (id, course_id, currency, amount_minor, kind) values
  ('00000000-0000-0000-0000-0000000061a1', '00000000-0000-0000-0000-0000000061c1', 'EGP', 100000, 'full');
insert into public.orders (id, user_id, course_id, price_id, amount_minor, currency, status, payment_method,
                           target_test_date, expires_at) values
  ('00000000-0000-0000-0000-0000000061b1', tests.get_supabase_uid('pay61_a'),
   '00000000-0000-0000-0000-0000000061c1', '00000000-0000-0000-0000-0000000061a1', 100000, 'EGP',
   'rejected', 'instapay', current_date + 30, now() + interval '2 days'),
  ('00000000-0000-0000-0000-0000000061b2', tests.get_supabase_uid('pay61_b'),
   '00000000-0000-0000-0000-0000000061c1', '00000000-0000-0000-0000-0000000061a1', 100000, 'EGP',
   'under_review', 'wallet', current_date + 30, now() + interval '2 days');
insert into public.payment_proofs (id, order_id, method, reference, sender, screenshot_path) values
  ('00000000-0000-0000-0000-0000000061d1', '00000000-0000-0000-0000-0000000061b1', 'instapay',
   'REF-A-1', '01000000001', tests.get_supabase_uid('pay61_a') || '/00000000-0000-0000-0000-0000000061b1/a.png'),
  ('00000000-0000-0000-0000-0000000061d2', '00000000-0000-0000-0000-0000000061b2', 'wallet',
   'REF-B-1', '01000000002', tests.get_supabase_uid('pay61_b') || '/00000000-0000-0000-0000-0000000061b2/b.png');
insert into storage.objects (bucket_id, name, owner) values
  ('payment-proofs', tests.get_supabase_uid('pay61_a') || '/00000000-0000-0000-0000-0000000061b1/a.png',
   tests.get_supabase_uid('pay61_a')),
  ('payment-proofs', tests.get_supabase_uid('pay61_b') || '/00000000-0000-0000-0000-0000000061b2/b.png',
   tests.get_supabase_uid('pay61_b'));

-- Catalogue checks (as postgres)
select is((select relrowsecurity from pg_class where oid = 'public.payment_proofs'::regclass), true,
  'PAY-03: payment_proofs has RLS enabled');
select is((select public from storage.buckets where id = 'payment-proofs'), false,
  'PAY-03: proof bucket is private');
select is((select allowed_mime_types from storage.buckets where id = 'payment-proofs'),
  array['image/jpeg', 'image/png', 'image/webp'], 'PAY-03: bucket accepts only jpeg, png and webp');
select ok((select file_size_limit from storage.buckets where id = 'payment-proofs') > 0,
  'PAY-03: bucket has a size limit');
select is(private.setting_int('order_expiry_hours'), 48, 'PAY-02: orders expire after 48 hours by default');
select is(private.setting_int('refund_window_hours'), 24, 'PAY-11: refund window defaults to 24 hours');
select is(private.setting_int('proof_retention_days'), 90, 'PAY-03: proofs are kept 90 days by default');

-- Student A
select tests.authenticate_as('pay61_a');
select is((select count(*)::int from public.orders), 1, 'PAY-02: student sees only their own order');
select is((select count(*)::int from public.payment_proofs), 1, 'PAY-03: student sees only their own proof');
select throws_ok($$ select raw_payload from public.orders $$, '42501', null,
  'PAY-02: raw payload stays hidden from students');
select throws_ok($$ update public.orders set status = 'approved' $$, '42501', null,
  'PAY-02: student cannot update an order directly');
select throws_ok($$ insert into public.payment_proofs (order_id, method, reference, sender, screenshot_path)
  values ('00000000-0000-0000-0000-0000000061b1', 'instapay', 'X', 'Y', 'z') $$, '42501', null,
  'PAY-03: student cannot insert a proof directly');
select is((select count(*)::int from storage.objects where bucket_id = 'payment-proofs'), 1,
  'PAY-03: student reads only their own proof object');
select lives_ok(format($$ insert into storage.objects (bucket_id, name, owner)
  values ('payment-proofs', %L, auth.uid()) $$, auth.uid() || '/00000000-0000-0000-0000-0000000061b1/new.png'),
  'PAY-03: student uploads under their own folder for an open order');
select throws_ok(format($$ insert into storage.objects (bucket_id, name, owner)
  values ('payment-proofs', %L, auth.uid()) $$, tests.get_supabase_uid('pay61_b') || '/00000000-0000-0000-0000-0000000061b2/evil.png'),
  '42501', null, 'PAY-03: student cannot upload into another student folder');
select throws_ok(format($$ insert into storage.objects (bucket_id, name, owner)
  values ('payment-proofs', %L, auth.uid()) $$, auth.uid() || '/00000000-0000-0000-0000-0000000061b1/../x.png'),
  '42501', null, 'PAY-03: malformed object paths are refused');
select is_empty($$ update storage.objects set metadata = '{}' where bucket_id = 'payment-proofs' returning name $$,
  'PAY-03: student cannot update proof objects');

-- Student B has an order under review: uploads are closed for it (no open slot for a second proof).
select tests.authenticate_as('pay61_b');
select throws_ok(format($$ insert into storage.objects (bucket_id, name, owner)
  values ('payment-proofs', %L, auth.uid()) $$, auth.uid() || '/00000000-0000-0000-0000-0000000061b2/more.png'),
  '42501', null, 'PAY-03: no upload while the order is under review');

-- Assistant and teacher see everything payment-related
select tests.authenticate_as('pay61_asst');
select is((select count(*)::int from public.orders), 2, 'ADM-08: assistant sees all orders');
select is((select count(*)::int from public.payment_proofs), 2, 'ADM-08: assistant sees all proofs');
select ok((select count(*)::int from storage.objects where bucket_id = 'payment-proofs') >= 2,
  'ADM-08: assistant reads all proof objects');
select tests.authenticate_as('pay61_teacher');
select is((select count(*)::int from public.payment_proofs), 2, 'ADM-08: teacher sees all proofs');

-- Anonymous
select tests.clear_authentication();
set local role anon;
select throws_ok($$ select 1 from public.payment_proofs $$, '42501', null, 'PAY-03: anon has no access to proofs');
select throws_ok($$ select 1 from public.orders $$, '42501', null, 'PAY-02: anon has no access to orders');
reset role;

select * from finish();
rollback;
