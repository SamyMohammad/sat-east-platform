-- A5 / AUTH-03: self-service account deletion, 7-day grace, order anonymisation.
-- From templates/test.sql.
begin;
create extension if not exists pgtap with schema extensions;
select plan(34);

select tests.create_supabase_user('a5_a', 'a5_a@example.test');
select tests.create_supabase_user('a5_b', 'a5_b@example.test');
select tests.create_supabase_user('a5_c', 'a5_c@example.test');
select tests.create_supabase_user('a5_d', 'a5_d@example.test');
select tests.create_supabase_user('a5_t', 'a5_t@example.test');
update public.profiles set role = 'teacher' where id = tests.get_supabase_uid('a5_t');
update public.profiles set full_name = 'A5 Student A' where id = tests.get_supabase_uid('a5_a');
update auth.users set encrypted_password = extensions.crypt('Right-Pass-1', extensions.gen_salt('bf'))
where id in (tests.get_supabase_uid('a5_a'), tests.get_supabase_uid('a5_b'), tests.get_supabase_uid('a5_c'),
             tests.get_supabase_uid('a5_d'), tests.get_supabase_uid('a5_t'));

insert into public.courses (id, code, title, slug, is_published) values
  ('00000000-0000-0000-0000-0000000074c1', 'SAT', 'A5 SAT', 'a5-sat', true),
  ('00000000-0000-0000-0000-0000000074c2', 'EST', 'A5 EST', 'a5-est', true);
insert into public.prices (id, course_id, currency, amount_minor, kind) values
  ('00000000-0000-0000-0000-0000000074a1', '00000000-0000-0000-0000-0000000074c1', 'EGP', 100000, 'full'),
  ('00000000-0000-0000-0000-0000000074a2', '00000000-0000-0000-0000-0000000074c2', 'EGP', 100000, 'full');

-- A: one approved order (kept, anonymised) with a proof, one unpaid order (cancelled on request).
-- C: an order under review (blocks deletion).
insert into public.orders (id, user_id, course_id, price_id, amount_minor, currency, status, payment_method,
                           target_test_date, expires_at, decided_at, raw_payload) values
  ('00000000-0000-0000-0000-0000000074b1', tests.get_supabase_uid('a5_a'), '00000000-0000-0000-0000-0000000074c1',
   '00000000-0000-0000-0000-0000000074a1', 100000, 'EGP', 'approved', 'instapay', current_date + 60,
   null, now() - interval '1 day', '{"x":1}'),
  ('00000000-0000-0000-0000-0000000074b2', tests.get_supabase_uid('a5_a'), '00000000-0000-0000-0000-0000000074c2',
   '00000000-0000-0000-0000-0000000074a2', 100000, 'EGP', 'awaiting_payment', 'instapay', current_date + 60,
   now() + interval '1 day', null, null),
  ('00000000-0000-0000-0000-0000000074b3', tests.get_supabase_uid('a5_c'), '00000000-0000-0000-0000-0000000074c1',
   '00000000-0000-0000-0000-0000000074a1', 100000, 'EGP', 'under_review', 'instapay', current_date + 60,
   null, null, null);
insert into storage.objects (bucket_id, name, owner)
values ('payment-proofs', tests.get_supabase_uid('a5_a') || '/00000000-0000-0000-0000-0000000074b1/proof.png',
        tests.get_supabase_uid('a5_a'));
insert into public.payment_proofs (order_id, method, reference, sender, screenshot_path)
values ('00000000-0000-0000-0000-0000000074b1', 'instapay', 'A5-REF-1', '01000000000',
        tests.get_supabase_uid('a5_a') || '/00000000-0000-0000-0000-0000000074b1/proof.png');
insert into public.notifications (user_id, kind) values (tests.get_supabase_uid('a5_a'), 'x');

select set_config('test.a5_a', tests.get_supabase_uid('a5_a')::text, true);

-- Who can call ------------------------------------------------------------------------------------
set local role anon;
select throws_ok($$ select public.request_account_deletion('Right-Pass-1') $$,
  '42501', null, 'A5: anon cannot execute request_account_deletion');
select throws_ok($$ select public.get_my_account_deletion() $$,
  '42501', null, 'A5: anon cannot execute get_my_account_deletion');
select throws_ok($$ select public.cancel_account_deletion() $$,
  '42501', null, 'A5: anon cannot execute cancel_account_deletion');
reset role;

select tests.authenticate_as('a5_t');
select throws_ok($$ select public.request_account_deletion('Right-Pass-1') $$,
  'P0001', 'forbidden', 'A5: a teacher cannot self-delete');

select tests.authenticate_as('a5_a');
select throws_ok($$ select private.run_account_deletions() $$,
  '42501', null, 'A5: a student cannot run the deletion job');
select throws_ok($$ select * from private.account_deletions $$,
  '42501', null, 'A5: the requests table is not readable');
select throws_ok($$ select public.request_account_deletion('') $$,
  'P0001', 'invalid_input', 'A5: empty password is invalid_input');
select is(public.request_account_deletion('Wrong-Pass') ->> 'error', 'wrong_password',
  'A5: a wrong password is wrong_password');
select is(public.get_my_account_deletion(), '{"scheduled_for": null, "grace_days": 7}'::jsonb,
  'A5: nothing is scheduled before a request; grace_days comes from settings');

-- Request --------------------------------------------------------------------------------------------
select set_config('test.req', public.request_account_deletion('Right-Pass-1')::text, true);
select is(current_setting('test.req')::jsonb -> 'ok', 'true'::jsonb, 'A5: the right password schedules');
select ok((current_setting('test.req')::jsonb ->> 'scheduled_for')::timestamptz
    between now() + interval '7 days' - interval '1 minute' and now() + interval '7 days' + interval '1 minute',
  'A5: scheduled account_deletion_grace_days (7) ahead');
select is(public.get_my_account_deletion() ->> 'scheduled_for',
  current_setting('test.req')::jsonb ->> 'scheduled_for', 'A5: get_my_account_deletion returns the date');
select is(public.request_account_deletion('Right-Pass-1') ->> 'scheduled_for',
  current_setting('test.req')::jsonb ->> 'scheduled_for', 'A5: asking again keeps the same date');

select tests.authenticate_as('a5_b');
select is(public.get_my_account_deletion() -> 'scheduled_for', 'null'::jsonb,
  'A5: another student does not see the request');
select is(public.cancel_account_deletion() -> 'ok', 'true'::jsonb,
  'A5: cancelling with nothing scheduled is ok');

select tests.authenticate_as('a5_c');
select is(public.request_account_deletion('Right-Pass-1') ->> 'error', 'account_has_open_payment',
  'A5: an order under review blocks the request');

select tests.clear_authentication();
reset role;
select is((select status::text from public.orders where id = '00000000-0000-0000-0000-0000000074b2'),
  'cancelled', 'A5: the unpaid order is cancelled on request');
select is((select count(*)::int from private.account_deletions where user_id = tests.get_supabase_uid('a5_b')), 0,
  'A5: B has no request (cancel by B touched nothing)');

-- Guard: no new or paid orders while pending -------------------------------------------------------
select throws_ok($$
  insert into public.orders (user_id, course_id, price_id, amount_minor, currency, status, payment_method,
                             target_test_date, expires_at)
  values (current_setting('test.a5_a')::uuid, '00000000-0000-0000-0000-0000000074c2',
          '00000000-0000-0000-0000-0000000074a2', 100000, 'EGP', 'awaiting_payment', 'instapay',
          current_date + 60, now() + interval '1 day') $$,
  'P0001', 'deletion_scheduled', 'A5: no new order while deletion is pending');
select throws_ok($$
  update public.orders set status = 'under_review' where id = '00000000-0000-0000-0000-0000000074b2' $$,
  'P0001', 'deletion_scheduled', 'A5: no proof submission while deletion is pending');

-- Cancel ---------------------------------------------------------------------------------------------
select tests.authenticate_as('a5_a');
select is(public.cancel_account_deletion() -> 'ok', 'true'::jsonb, 'A5: the student cancels');
select is(public.get_my_account_deletion() -> 'scheduled_for', 'null'::jsonb, 'A5: nothing scheduled after cancel');
select is(public.request_account_deletion('Right-Pass-1') -> 'ok', 'true'::jsonb, 'A5: the student asks again');

-- Rate limit: rate_account_deletion_per_hour (5) attempts, right or wrong -----------------------------
select tests.authenticate_as('a5_d');
do $$ begin perform public.request_account_deletion('Wrong-Pass') from generate_series(1, 5); end $$;
select throws_ok($$ select public.request_account_deletion('Right-Pass-1') $$,
  'P0001', 'rate_limited', 'A5: the sixth attempt in an hour is rate_limited');

-- Cron -----------------------------------------------------------------------------------------------
select tests.clear_authentication();
reset role;
select is((select count(*)::int from cron.job where jobname = 'account-deletions'), 1,
  'A5: the account-deletions job is scheduled');
select is(private.run_account_deletions(), 0, 'A5: nothing is deleted inside the grace period');

update private.account_deletions set scheduled_for = now() - interval '1 minute'
where user_id = tests.get_supabase_uid('a5_a');
insert into private.account_deletions (user_id, scheduled_for)
values (tests.get_supabase_uid('a5_c'), now() - interval '1 minute');

select is(private.run_account_deletions(), 1, 'A5: the due account is deleted, the one under review is not');
select is_empty($$ select 1 from auth.users where id = current_setting('test.a5_a')::uuid $$,
  'A5: the auth user is gone');
select is_empty($$ select 1 from public.notifications where user_id = current_setting('test.a5_a')::uuid $$,
  'A5: learning data is gone');
select ok((select user_id is null and status = 'approved' and amount_minor = 100000 and raw_payload is null
  from public.orders where id = '00000000-0000-0000-0000-0000000074b1'),
  'A5: the paid order stays, anonymised, with its amount');
select is((select sender from public.payment_proofs where order_id = '00000000-0000-0000-0000-0000000074b1'),
  '', 'A5: the proof sender is blanked');
select ok(current_setting('test.a5_a') || '/00000000-0000-0000-0000-0000000074b1/proof.png'
    in (select private.due_proof_objects(100)),
  'A5: the screenshot is due for the purge job at once');
select ok((select actor is null and entity_id = current_setting('test.a5_a')::uuid
    and diff::text !~* '(a5_a|example\.test|A5 Student A)'
  from public.audit_log where action = 'account_self_deleted'),
  'A5: one audit row with counts only');
select is((select count(*)::int from private.account_deletions where user_id = tests.get_supabase_uid('a5_c')), 1,
  'A5: the request under review waits for the next run');

select * from finish();
rollback;
