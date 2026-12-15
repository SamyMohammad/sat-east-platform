-- PAY-12: once-only payment email claims. From templates/test.sql.
begin;
create extension if not exists pgtap with schema extensions;
select plan(37);

select tests.create_supabase_user('pay72_s1', 'pay72_s1@example.test');
select tests.create_supabase_user('pay72_s2', 'pay72_s2@example.test');
select tests.create_supabase_user('pay72_t', 'pay72_t@example.test');
update public.profiles set role = 'teacher' where id = tests.get_supabase_uid('pay72_t');

insert into public.courses (id, code, title, slug, is_published) values
  ('00000000-0000-0000-0000-0000000072c1', 'SAT', 'Pay72 SAT', 'pay72-sat', true);
insert into public.prices (id, course_id, currency, amount_minor, kind) values
  ('00000000-0000-0000-0000-0000000072a1', '00000000-0000-0000-0000-0000000072c1', 'EGP', 100000, 'full');

-- b1: s1 under_review; b2: s2 approved; b3: s2 rejected with a reason.
insert into public.orders (id, user_id, course_id, price_id, amount_minor, currency, status,
                           payment_method, target_test_date, expires_at, decided_at, reject_reason) values
  ('00000000-0000-0000-0000-0000000072b1', tests.get_supabase_uid('pay72_s1'),
   '00000000-0000-0000-0000-0000000072c1', '00000000-0000-0000-0000-0000000072a1',
   100000, 'EGP', 'under_review', 'instapay', current_date + 100, now() + interval '1 day', null, null),
  ('00000000-0000-0000-0000-0000000072b2', tests.get_supabase_uid('pay72_s2'),
   '00000000-0000-0000-0000-0000000072c1', '00000000-0000-0000-0000-0000000072a1',
   100000, 'EGP', 'approved', 'wallet', current_date + 100, now() + interval '1 day', now(), null),
  ('00000000-0000-0000-0000-0000000072b3', tests.get_supabase_uid('pay72_s2'),
   '00000000-0000-0000-0000-0000000072c1', '00000000-0000-0000-0000-0000000072a1',
   100000, 'EGP', 'rejected', 'wallet', current_date + 100, now() + interval '1 day', now(), 'Blurry proof');

-- Grants -----------------------------------------------------------------------------------------------
select is(has_function_privilege('anon', 'public.claim_payment_email(uuid,text)', 'execute'), false,
  'PAY-12: anon cannot execute claim_payment_email');
select is(has_function_privilege('authenticated', 'public.claim_payment_email(uuid,text)', 'execute'), true,
  'PAY-12: authenticated can execute claim_payment_email');
select is(has_function_privilege('authenticated', 'public.get_payment_email_facts(uuid,text)', 'execute'), false,
  'PAY-12: authenticated cannot execute get_payment_email_facts');
select is(has_function_privilege('authenticated', 'public.release_payment_email(uuid,text)', 'execute'), false,
  'PAY-12: authenticated cannot execute release_payment_email');
select is(has_function_privilege('anon', 'public.get_payment_email_facts(uuid,text)', 'execute'), false,
  'PAY-12: anon cannot execute get_payment_email_facts');
select is(has_function_privilege('anon', 'public.release_payment_email(uuid,text)', 'execute'), false,
  'PAY-12: anon cannot execute release_payment_email');
select is(has_table_privilege('authenticated', 'private.order_emails', 'select'), false,
  'PAY-12: authenticated has no access to private.order_emails');
select policies_are('private', 'order_emails', array['order_emails: no direct access'],
  'PAY-12: private.order_emails has only the deny-all policy');

-- requested: the owner claims; the claim result never carries addresses --------------------------------
select tests.authenticate_as('pay72_s2');
select throws_ok($$ select public.claim_payment_email('00000000-0000-0000-0000-0000000072b1', 'requested') $$,
  'P0001', 'forbidden', 'PAY-12: another student cannot claim a requested email');

select tests.authenticate_as('pay72_s1');
select is((j ->> 'send') || ':' || (j ? 'to')::text, 'true:false',
  'PAY-12: the first claim is send:true and has no recipient list')
  from (select public.claim_payment_email('00000000-0000-0000-0000-0000000072b1', 'requested') as j) q;
select is(public.claim_payment_email('00000000-0000-0000-0000-0000000072b1', 'requested') ->> 'send', 'false',
  'PAY-12: a second claim returns send:false');
select throws_ok($$ select public.get_payment_email_facts('00000000-0000-0000-0000-0000000072b1', 'requested') $$,
  '42501', null, 'PAY-12: a student cannot read the facts and recipients');
select throws_ok($$ select public.release_payment_email('00000000-0000-0000-0000-0000000072b1', 'requested') $$,
  '42501', null, 'PAY-12: a student cannot release a claim');

-- service_role: facts only for a live claim ---------------------------------------------------------------
select tests.clear_authentication();
set local role service_role;
select is((public.get_payment_email_facts('00000000-0000-0000-0000-0000000072b1', 'requested') -> 'to')
  @> '["pay72_t@example.test"]'::jsonb, true, 'PAY-12: facts of a live claim list the teacher emails');
select throws_ok($$ select public.get_payment_email_facts('00000000-0000-0000-0000-0000000072b2', 'approved') $$,
  'P0001', 'forbidden', 'PAY-12: facts without a claim are forbidden');
select lives_ok($$ select public.release_payment_email('00000000-0000-0000-0000-0000000072b1', 'requested') $$,
  'PAY-12: service_role releases the claim');
select throws_ok($$ select public.get_payment_email_facts('00000000-0000-0000-0000-0000000072b1', 'requested') $$,
  'P0001', 'forbidden', 'PAY-12: facts of a released claim are forbidden');
reset role;

-- Retry cap: claim 1 above, then claims 2 and 3 after releases, claim 4 refused -----------------------------
select tests.authenticate_as('pay72_s1');
select is(public.claim_payment_email('00000000-0000-0000-0000-0000000072b1', 'requested') ->> 'send', 'true', 'PAY-12: after a release the claim can be taken again');
select tests.clear_authentication();
set local role service_role;
select lives_ok($$ select public.release_payment_email('00000000-0000-0000-0000-0000000072b1', 'requested') $$, 'PAY-12: second release');
reset role;
select tests.authenticate_as('pay72_s1');
select is(public.claim_payment_email('00000000-0000-0000-0000-0000000072b1', 'requested') ->> 'send', 'true', 'PAY-12: third claim is allowed');
select is(public.claim_payment_email('00000000-0000-0000-0000-0000000072b1', 'requested') ->> 'send', 'false', 'PAY-12: a claim that is not released returns send:false');
select tests.clear_authentication();
set local role service_role;
select lives_ok($$ select public.release_payment_email('00000000-0000-0000-0000-0000000072b1', 'requested') $$, 'PAY-12: third release');
reset role;
select tests.authenticate_as('pay72_s1');
select is(public.claim_payment_email('00000000-0000-0000-0000-0000000072b1', 'requested') ->> 'send', 'false', 'PAY-12: the fourth claim is refused after the cap');
select throws_ok($$ select public.claim_payment_email('00000000-0000-0000-0000-0000000072b1', 'approved') $$,
  'P0001', 'forbidden', 'PAY-12: a student cannot claim a decision email');
select throws_ok($$ select public.claim_payment_email(gen_random_uuid(), 'requested') $$,
  'P0001', 'forbidden', 'PAY-12: an unknown order is forbidden');

-- decisions: reviewer only, status must match, recipient is the student ----------------------------------
select tests.authenticate_as('pay72_t');
select is(public.claim_payment_email('00000000-0000-0000-0000-0000000072b2', 'approved') ->> 'send', 'true', 'PAY-12: a reviewer claims the approved email');
select is(public.claim_payment_email('00000000-0000-0000-0000-0000000072b3', 'rejected') ->> 'send', 'true', 'PAY-12: a reviewer claims the rejected email');
select throws_ok($$ select public.claim_payment_email('00000000-0000-0000-0000-0000000072b3', 'approved') $$,
  'P0001', 'forbidden', 'PAY-12: the event must match the order status');
select throws_ok($$ select public.claim_payment_email('00000000-0000-0000-0000-0000000072b2', 'bogus') $$,
  'P0001', 'invalid_input', 'PAY-12: an unknown event is invalid_input');
select tests.clear_authentication();
set local role service_role;
select is(public.get_payment_email_facts('00000000-0000-0000-0000-0000000072b2', 'approved') -> 'to',
  '["pay72_s2@example.test"]'::jsonb, 'PAY-12: an approved email goes to the student');
select is(public.get_payment_email_facts('00000000-0000-0000-0000-0000000072b3', 'rejected') ->> 'reject_reason',
  'Blurry proof', 'PAY-12: a rejected email carries the reason');
select throws_ok($$ select public.get_payment_email_facts('00000000-0000-0000-0000-0000000072b3', 'approved') $$,
  'P0001', 'forbidden', 'PAY-12: facts need a matching claim and status');
reset role;

-- New rounds: a resubmitted proof and a new decision are emailed again ---------------------------------
-- b1 hit the cap above; a resubmitted proof starts a new round (setup as the test owner).
insert into public.payment_proofs (order_id, method, reference, sender, screenshot_path) values
  ('00000000-0000-0000-0000-0000000072b1', 'instapay', 'PAY72-RESUBMIT', 'S1', 'pay72/b1.png');
select tests.authenticate_as('pay72_s1');
select is(public.claim_payment_email('00000000-0000-0000-0000-0000000072b1', 'requested') ->> 'send', 'true',
  'PAY-12: a resubmitted proof is emailed again after the earlier round hit the cap');
select is(public.claim_payment_email('00000000-0000-0000-0000-0000000072b1', 'requested') ->> 'send', 'false',
  'PAY-12: the new round is still claimed only once');
select tests.authenticate_as('pay72_t');
select is(public.claim_payment_email('00000000-0000-0000-0000-0000000072b3', 'rejected') ->> 'send', 'false',
  'PAY-12: the same rejection is not emailed twice');
select tests.clear_authentication();
reset role;
update public.orders set decided_at = now() + interval '1 minute'
  where id = '00000000-0000-0000-0000-0000000072b3';
select tests.authenticate_as('pay72_t');
select is(public.claim_payment_email('00000000-0000-0000-0000-0000000072b3', 'rejected') ->> 'send', 'true',
  'PAY-12: a later rejection of the same order is emailed again');
select tests.clear_authentication();
reset role;

-- Anonymous -----------------------------------------------------------------------------------------
select tests.clear_authentication();
set local role anon;
select throws_ok($$ select public.claim_payment_email('00000000-0000-0000-0000-0000000072b2', 'approved') $$,
  '42501', null, 'PAY-12: anon is denied');
reset role;

select * from finish();
rollback;
