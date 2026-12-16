-- PAY-02: proof screenshots are deleted proof_retention_days after the decision (spec D5, S5-4).
-- From templates/test.sql.
begin;
create extension if not exists pgtap with schema extensions;
select plan(22);

select tests.create_supabase_user('pay73_a', 'pay73_a@example.test');
select tests.create_supabase_user('pay73_b', 'pay73_b@example.test');
select tests.create_supabase_user('pay73_t', 'pay73_t@example.test');
update public.profiles set role = 'teacher' where id = tests.get_supabase_uid('pay73_t');

insert into public.courses (id, code, title, slug, is_published) values
  ('00000000-0000-0000-0000-0000000073c1', 'SAT', 'Pay73 SAT', 'pay73-sat', true);
insert into public.prices (id, course_id, currency, amount_minor, kind) values
  ('00000000-0000-0000-0000-0000000073a1', '00000000-0000-0000-0000-0000000073c1', 'EGP', 100000, 'full');

-- b1 approved 91 days ago (due) · b2 approved 10 days ago · b3 refunded 91 days ago (due)
-- b4 expired unpaid, deadline 91 days ago (due) · b5 under review for months
-- b6 rejected 100 days ago (student B: one open order per student and course)
insert into public.orders (id, user_id, course_id, price_id, amount_minor, currency, status, payment_method,
                           target_test_date, created_at, expires_at, decided_at, refunded_at) values
  ('00000000-0000-0000-0000-0000000073b1', tests.get_supabase_uid('pay73_a'), '00000000-0000-0000-0000-0000000073c1',
   '00000000-0000-0000-0000-0000000073a1', 100000, 'EGP', 'approved', 'instapay', current_date + 60,
   now() - interval '120 days', null, now() - interval '91 days', null),
  ('00000000-0000-0000-0000-0000000073b2', tests.get_supabase_uid('pay73_a'), '00000000-0000-0000-0000-0000000073c1',
   '00000000-0000-0000-0000-0000000073a1', 100000, 'EGP', 'approved', 'instapay', current_date + 60,
   now() - interval '120 days', null, now() - interval '10 days', null),
  ('00000000-0000-0000-0000-0000000073b3', tests.get_supabase_uid('pay73_a'), '00000000-0000-0000-0000-0000000073c1',
   '00000000-0000-0000-0000-0000000073a1', 100000, 'EGP', 'refunded', 'instapay', current_date + 60,
   now() - interval '120 days', null, now() - interval '92 days', now() - interval '91 days'),
  ('00000000-0000-0000-0000-0000000073b4', tests.get_supabase_uid('pay73_a'), '00000000-0000-0000-0000-0000000073c1',
   '00000000-0000-0000-0000-0000000073a1', 100000, 'EGP', 'expired', 'instapay', current_date + 60,
   now() - interval '120 days', now() - interval '91 days', null, null),
  ('00000000-0000-0000-0000-0000000073b5', tests.get_supabase_uid('pay73_a'), '00000000-0000-0000-0000-0000000073c1',
   '00000000-0000-0000-0000-0000000073a1', 100000, 'EGP', 'under_review', 'instapay', current_date + 60,
   now() - interval '120 days', null, null, null),
  ('00000000-0000-0000-0000-0000000073b6', tests.get_supabase_uid('pay73_b'), '00000000-0000-0000-0000-0000000073c1',
   '00000000-0000-0000-0000-0000000073a1', 100000, 'EGP', 'rejected', 'instapay', current_date + 60,
   now() - interval '120 days', null, now() - interval '100 days', null);

-- Objects: one per order, an older replaced screenshot of b1, and two of an order that is gone.
insert into storage.objects (bucket_id, name, owner, created_at)
select 'payment-proofs', tests.get_supabase_uid('pay73_a') || '/' || x.order_id || '/' || x.file,
       tests.get_supabase_uid('pay73_a'), now() - x.age
from (values
  ('00000000-0000-0000-0000-0000000073b1', 'proof.png', interval '100 days'),
  ('00000000-0000-0000-0000-0000000073b1', 'old.png', interval '110 days'),
  ('00000000-0000-0000-0000-0000000073b2', 'proof.png', interval '100 days'),
  ('00000000-0000-0000-0000-0000000073b3', 'proof.png', interval '100 days'),
  ('00000000-0000-0000-0000-0000000073b4', 'proof.png', interval '100 days'),
  ('00000000-0000-0000-0000-0000000073b5', 'proof.png', interval '100 days'),
  ('00000000-0000-0000-0000-0000000073b6', 'proof.png', interval '100 days'),
  ('00000000-0000-0000-0000-0000000073f1', 'gone-old.png', interval '91 days'),
  ('00000000-0000-0000-0000-0000000073f1', 'gone-new.png', interval '10 days')
) as x(order_id, file, age);

insert into public.payment_proofs (order_id, method, reference, sender, screenshot_path)
select o.id, 'instapay', 'PAY73-' || right(o.id::text, 2), '01000000000',
       tests.get_supabase_uid('pay73_a') || '/' || o.id || '/proof.png'
from public.orders o where o.id::text like '00000000-0000-0000-0000-0000000073b%';

create temp table expected_due (name text) on commit drop;
insert into expected_due
select tests.get_supabase_uid('pay73_a') || '/' || x
from unnest(array[
  '00000000-0000-0000-0000-0000000073b1/proof.png', '00000000-0000-0000-0000-0000000073b1/old.png',
  '00000000-0000-0000-0000-0000000073b3/proof.png', '00000000-0000-0000-0000-0000000073b4/proof.png',
  '00000000-0000-0000-0000-0000000073f1/gone-old.png']) x;

-- Permissions ------------------------------------------------------------------------------------
select ok(not has_function_privilege('authenticated', 'public.service_due_payment_proofs()', 'execute')
  and not has_function_privilege('anon', 'public.service_due_payment_proofs()', 'execute')
  and has_function_privilege('service_role', 'public.service_due_payment_proofs()', 'execute'),
  'PAY-02: only the service role lists due proof screenshots');
select ok(not has_function_privilege('authenticated', 'public.service_mark_purged_proofs()', 'execute')
  and not has_function_privilege('anon', 'public.service_mark_purged_proofs()', 'execute')
  and has_function_privilege('service_role', 'public.service_mark_purged_proofs()', 'execute'),
  'PAY-02: only the service role marks purged proofs');
select ok(not has_function_privilege('authenticated', 'private.request_proof_purge()', 'execute')
  and not has_function_privilege('service_role', 'private.request_proof_purge()', 'execute')
  and not has_function_privilege('authenticated', 'private.due_proof_objects(int)', 'execute')
  and not has_function_privilege('authenticated', 'private.mark_purged_proofs()', 'execute'),
  'PAY-02: the purge helpers are not callable by API roles');

select tests.authenticate_as('pay73_t');
select throws_ok($$ select public.service_due_payment_proofs() $$, '42501', null,
  'PAY-02: a teacher cannot list due proofs');
select tests.clear_authentication();
reset role;

-- Due list ---------------------------------------------------------------------------------------
select is(private.setting_int('proof_purge_batch'), 200, 'PAY-02: the purge deletes 200 screenshots per run by default');
select set_eq($$ select jsonb_array_elements_text(public.service_due_payment_proofs()) $$,
  $$ select name from expected_due $$,
  'PAY-02: due = approved, refunded and expired orders past retention, replaced screenshots, and orphans');
select ok(not public.service_due_payment_proofs() ? (tests.get_supabase_uid('pay73_a') || '/00000000-0000-0000-0000-0000000073b6/proof.png'),
  'PAY-02: a rejected order keeps its screenshot (the student may still resubmit)');

update public.settings set value = '1'::jsonb where key = 'proof_purge_batch';
select is(jsonb_array_length(public.service_due_payment_proofs()), 1, 'PAY-02: one run deletes at most proof_purge_batch');
select is(public.service_due_payment_proofs() ->> 0,
  tests.get_supabase_uid('pay73_a') || '/00000000-0000-0000-0000-0000000073b1/old.png',
  'PAY-02: the oldest screenshot goes first');
update public.settings set value = '200'::jsonb where key = 'proof_purge_batch';

update public.settings set value = '120'::jsonb where key = 'proof_retention_days';
select is(jsonb_array_length(public.service_due_payment_proofs()), 0,
  'PAY-02: a longer proof_retention_days keeps every screenshot');
update public.settings set value = '90'::jsonb where key = 'proof_retention_days';

-- Cron request -----------------------------------------------------------------------------------
select is(private.request_proof_purge(), null::bigint, 'PAY-02: without the vault secrets the job sends nothing');
select is((select count(*)::int from net.http_request_queue), 0, 'PAY-02: no HTTP request is queued without secrets');

select vault.create_secret('http://api.example.test/', 'project_url');
select vault.create_secret('pay73-cron-secret', 'cron_secret');
select ok(public.service_cron_secret_ok('pay73-cron-secret'), 'PAY-02: the Vault cron secret is accepted');
select ok(not public.service_cron_secret_ok('wrong') and not public.service_cron_secret_ok('')
  and not public.service_cron_secret_ok(null), 'PAY-02: a wrong or empty cron secret is refused');
select ok(not has_function_privilege('authenticated', 'public.service_cron_secret_ok(text)', 'execute')
  and not has_function_privilege('anon', 'public.service_cron_secret_ok(text)', 'execute')
  and has_function_privilege('service_role', 'public.service_cron_secret_ok(text)', 'execute'),
  'PAY-02: only the service role checks the cron secret');
select isnt(private.request_proof_purge(), null::bigint, 'PAY-02: with the secrets the job calls the Edge Function');
select is((select url || ' ' || (headers ->> 'x-cron-secret') from net.http_request_queue),
  'http://api.example.test/functions/v1/api/cron/purge-proofs pay73-cron-secret',
  'PAY-02: the job posts to the purge route with the cron secret');

-- Mark after the Storage API deleted the due objects (simulated: SQL delete is otherwise blocked) --
set local storage.allow_delete_query = 'true';
delete from storage.objects where bucket_id = 'payment-proofs' and name in (select name from expected_due);
reset storage.allow_delete_query;
select is(public.service_mark_purged_proofs() ->> 'marked', '3', 'PAY-02: the three deleted proof rows are marked');
select set_eq($$ select order_id::text from public.payment_proofs where screenshot_purged_at is not null $$,
  array['00000000-0000-0000-0000-0000000073b1', '00000000-0000-0000-0000-0000000073b3',
        '00000000-0000-0000-0000-0000000073b4'],
  'PAY-02: only proofs whose file is gone are marked');
select is(public.service_mark_purged_proofs() ->> 'marked', '0', 'PAY-02: marking is idempotent');

delete from net.http_request_queue;
select is(private.request_proof_purge(), null::bigint, 'PAY-02: with nothing due the job sends no request');

select is((select count(*)::int from cron.job where jobname = 'purge-payment-proofs' and schedule = '30 3 * * *'), 1,
  'PAY-02: purge-payment-proofs runs daily at 03:30 UTC');

select * from finish();
rollback;
