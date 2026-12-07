-- PAY-02 / PAY-03 / PAY-07 / PAY-11 / ADM-08: reviewing, approving, rejecting and refunding payment
-- requests. From templates/test.sql.
begin;
create extension if not exists pgtap with schema extensions;
select plan(49);

select tests.create_supabase_user('pay63_s1', 'pay63_s1@example.test');
select tests.create_supabase_user('pay63_s2', 'pay63_s2@example.test');
select tests.create_supabase_user('pay63_s3', 'pay63_s3@example.test');
select tests.create_supabase_user('pay63_s4', 'pay63_s4@example.test');
select tests.create_supabase_user('pay63_s5', 'pay63_s5@example.test');
select tests.create_supabase_user('pay63_asst', 'pay63_asst@example.test');
select tests.create_supabase_user('pay63_teacher', 'pay63_teacher@example.test');
update public.profiles set role = 'assistant' where id = tests.get_supabase_uid('pay63_asst');
update public.profiles set role = 'teacher', full_name = 'Pay63 Teacher'
  where id = tests.get_supabase_uid('pay63_teacher');
update public.profiles set full_name = 'Pay63 One' where id = tests.get_supabase_uid('pay63_s1');

insert into public.courses (id, code, title, slug, is_published) values
  ('00000000-0000-0000-0000-0000000063c1', 'SAT', 'Pay63 SAT', 'pay63-sat', true);
insert into public.prices (id, course_id, currency, amount_minor, kind) values
  ('00000000-0000-0000-0000-0000000063a1', '00000000-0000-0000-0000-0000000063c1', 'EGP', 100000, 'full');
insert into public.coupons (id, code, percent_off) values
  ('00000000-0000-0000-0000-0000000063e1', 'PAY63TEN', 10);

-- Orders under review (as postgres): s1 with a coupon, s2, s3, the teacher herself, s5 (already enrolled);
-- s4 is still awaiting payment.
insert into public.orders (id, user_id, course_id, price_id, coupon_id, amount_minor, currency, status,
                           payment_method, target_test_date, expires_at) values
  ('00000000-0000-0000-0000-0000000063b1', tests.get_supabase_uid('pay63_s1'),
   '00000000-0000-0000-0000-0000000063c1', '00000000-0000-0000-0000-0000000063a1',
   '00000000-0000-0000-0000-0000000063e1', 90000, 'EGP', 'under_review', 'instapay', current_date + 100, now() + interval '1 day'),
  ('00000000-0000-0000-0000-0000000063b2', tests.get_supabase_uid('pay63_s2'),
   '00000000-0000-0000-0000-0000000063c1', '00000000-0000-0000-0000-0000000063a1',
   null, 100000, 'EGP', 'under_review', 'wallet', current_date + 100, now() + interval '1 day'),
  ('00000000-0000-0000-0000-0000000063b3', tests.get_supabase_uid('pay63_s3'),
   '00000000-0000-0000-0000-0000000063c1', '00000000-0000-0000-0000-0000000063a1',
   null, 100000, 'EGP', 'under_review', 'wallet', current_date + 100, now() + interval '1 day'),
  ('00000000-0000-0000-0000-0000000063b4', tests.get_supabase_uid('pay63_teacher'),
   '00000000-0000-0000-0000-0000000063c1', '00000000-0000-0000-0000-0000000063a1',
   null, 100000, 'EGP', 'under_review', 'wallet', current_date + 100, now() + interval '1 day'),
  ('00000000-0000-0000-0000-0000000063b5', tests.get_supabase_uid('pay63_s4'),
   '00000000-0000-0000-0000-0000000063c1', '00000000-0000-0000-0000-0000000063a1',
   null, 100000, 'EGP', 'awaiting_payment', 'instapay', current_date + 100, now() + interval '1 day'),
  ('00000000-0000-0000-0000-0000000063b6', tests.get_supabase_uid('pay63_s5'),
   '00000000-0000-0000-0000-0000000063c1', '00000000-0000-0000-0000-0000000063a1',
   null, 100000, 'EGP', 'under_review', 'wallet', current_date + 100, now() + interval '1 day');
insert into public.payment_proofs (order_id, method, reference, sender, screenshot_path)
select o.id, o.payment_method, 'PAY63-' || right(o.id::text, 2), '0100000006' || right(o.id::text, 1),
       o.user_id || '/' || o.id || '/p.png'
from public.orders o where o.status = 'under_review';
insert into public.enrollments (user_id, course_id, status, starts_at, expires_at) values
  (tests.get_supabase_uid('pay63_s5'), '00000000-0000-0000-0000-0000000063c1', 'active', now(), now() + interval '30 days');
update public.settings set value = '2'::jsonb where key = 'payment_page_size';

-- Listing --------------------------------------------------------------------------------------------
select tests.authenticate_as('pay63_s1');
select throws_ok($$ select public.list_payment_requests(null, 1) $$, 'P0001', 'forbidden',
  'ADM-08: a student cannot list requests');
select throws_ok($$ select public.approve_payment_request('00000000-0000-0000-0000-0000000063b2') $$,
  'P0001', 'forbidden', 'PAY-02: a student cannot approve');
select throws_ok($$ select public.reject_payment_request('00000000-0000-0000-0000-0000000063b2', 'no') $$,
  'P0001', 'forbidden', 'PAY-02: a student cannot reject');

select tests.authenticate_as('pay63_asst');
select is((public.list_payment_requests('under_review', 1) ->> 'total')::int, 5,
  'ADM-08: total counts the requests under review');
select is(jsonb_array_length(public.list_payment_requests('under_review', 1) -> 'rows'), 2,
  'ADM-08: a page holds payment_page_size rows');
select is(jsonb_array_length(public.list_payment_requests('under_review', 3) -> 'rows'), 1,
  'ADM-08: the last page holds the remainder');
select tests.clear_authentication();
reset role;
update public.settings set value = '50'::jsonb where key = 'payment_page_size';
select tests.authenticate_as('pay63_asst');
select is((select r -> 'proof' ->> 'reference' from jsonb_array_elements(public.list_payment_requests('under_review', 1) -> 'rows') r
  where r ->> 'order_id' = '00000000-0000-0000-0000-0000000063b1'),
  'PAY63-b1', 'ADM-08: each row carries the newest proof');
select is((select r ->> 'student_email' from jsonb_array_elements(public.list_payment_requests('under_review', 1) -> 'rows') r
  where r ->> 'order_id' = '00000000-0000-0000-0000-0000000063b1'),
  'pay63_s1@example.test', 'ADM-08: each row carries the student email');
select is((select r ->> 'student_name' from jsonb_array_elements(public.list_payment_requests('under_review', 1) -> 'rows') r
  where r ->> 'order_id' = '00000000-0000-0000-0000-0000000063b1'),
  'Pay63 One', 'ADM-08: each row carries the student name');
select is((public.list_payment_requests('awaiting_payment', 1) ->> 'total')::int, 1,
  'ADM-08: the status filter works');
select throws_ok($$ select public.list_payment_requests('bogus', 1) $$, 'P0001', 'invalid_input',
  'ADM-08: an unknown status filter is invalid_input');
select throws_ok($$ select public.list_payment_requests(null, 0) $$, 'P0001', 'invalid_input',
  'ADM-08: page must be at least 1');

-- Approve (assistant) ---------------------------------------------------------------------------------
select throws_ok($$ select public.approve_payment_request('00000000-0000-0000-0000-0000000063b5') $$,
  'P0001', 'invalid_state', 'PAY-02: only requests under review can be approved');
select throws_ok($$ select public.approve_payment_request(gen_random_uuid()) $$,
  'P0001', 'order_not_found', 'PAY-02: unknown order is order_not_found');
select throws_ok($$ select public.approve_payment_request('00000000-0000-0000-0000-0000000063b6') $$,
  'P0001', 'already_enrolled', 'PAY-02: approval never double-enrols a student with active access');
select is(public.approve_payment_request('00000000-0000-0000-0000-0000000063b1') ->> 'ok', 'true',
  'PAY-02: assistant approves a request');
select tests.clear_authentication();
reset role;
select is((select count(*)::int from public.enrollments
  where user_id = tests.get_supabase_uid('pay63_s1') and course_id = '00000000-0000-0000-0000-0000000063c1'), 1,
  'PAY-02: approval creates exactly one enrolment');
select is((select expires_at from public.enrollments where user_id = tests.get_supabase_uid('pay63_s1')),
  (current_date + 100 + 14 + 1)::timestamp at time zone 'UTC',
  'PAY-07: the enrolment gets the test-date access window');
select is((select order_id from public.enrollments where user_id = tests.get_supabase_uid('pay63_s1')),
  '00000000-0000-0000-0000-0000000063b1'::uuid, 'PAY-02: the enrolment references the order');
select is((select status::text from public.orders where id = '00000000-0000-0000-0000-0000000063b1'), 'approved',
  'PAY-02: the order is approved');
select is((select reviewed_by from public.orders where id = '00000000-0000-0000-0000-0000000063b1'),
  tests.get_supabase_uid('pay63_asst'), 'ADM-08: the reviewer is recorded');
select is((select decided_at from public.orders where id = '00000000-0000-0000-0000-0000000063b1'), now(),
  'ADM-08: the decision time is recorded');
select is((select used_count from public.coupons where code = 'PAY63TEN'), 1,
  'PAY-05: the coupon use count is incremented on approval');
select is((select count(*)::int from public.audit_log where action = 'payment.approve'
  and actor = tests.get_supabase_uid('pay63_asst') and entity_id = '00000000-0000-0000-0000-0000000063b1'), 1,
  'ADM-08: approval is audited');
select tests.authenticate_as('pay63_s1');
select is(public.has_access('00000000-0000-0000-0000-0000000063c1'), true, 'PAY-02: the student now has access');
select tests.authenticate_as('pay63_asst');
select throws_ok($$ select public.approve_payment_request('00000000-0000-0000-0000-0000000063b1') $$,
  'P0001', 'invalid_state', 'PAY-02: a request cannot be approved twice');
select tests.authenticate_as('pay63_teacher');
select throws_ok($$ select public.approve_payment_request('00000000-0000-0000-0000-0000000063b4') $$,
  'P0001', 'forbidden', 'ADM-08: a reviewer cannot decide their own order');

-- Reject, resubmit, approve (teacher) ------------------------------------------------------------------
select tests.authenticate_as('pay63_teacher');
select throws_ok($$ select public.reject_payment_request('00000000-0000-0000-0000-0000000063b2', '  ') $$,
  'P0001', 'invalid_input', 'PAY-02: a reject reason is required');
select is(public.reject_payment_request('00000000-0000-0000-0000-0000000063b2', ' Blurry receipt ') ->> 'ok', 'true',
  'PAY-02: teacher rejects with a reason');
select throws_ok($$ select public.reject_payment_request('00000000-0000-0000-0000-0000000063b2', 'again') $$,
  'P0001', 'invalid_state', 'PAY-02: only requests under review can be rejected');
select is((select count(*)::int from public.audit_log where action = 'payment.reject'
  and entity_id = '00000000-0000-0000-0000-0000000063b2'), 1, 'ADM-08: rejection is audited');
select tests.authenticate_as('pay63_s2');
select is(public.get_my_orders(null) -> 0 ->> 'reject_reason', 'Blurry receipt',
  'PAY-02: the student sees the reject reason');
select is(public.get_my_orders(null) -> 0 ->> 'status', 'rejected', 'PAY-02: the order is rejected');
select tests.clear_authentication();
reset role;
insert into storage.objects (bucket_id, name, owner) values
  ('payment-proofs', tests.get_supabase_uid('pay63_s2') || '/00000000-0000-0000-0000-0000000063b2/second.png',
   tests.get_supabase_uid('pay63_s2'));
select tests.authenticate_as('pay63_s2');
select is(public.submit_payment_proof('00000000-0000-0000-0000-0000000063b2', 'PAY63-NEW', '01000000099',
  tests.get_supabase_uid('pay63_s2') || '/00000000-0000-0000-0000-0000000063b2/second.png') ->> 'status',
  'under_review', 'PAY-03: a rejected order can be resubmitted');
select is(public.get_my_orders(null) -> 0 -> 'reject_reason', 'null'::jsonb,
  'PAY-03: resubmitting clears the old reject reason');
select tests.authenticate_as('pay63_teacher');
select is(public.approve_payment_request('00000000-0000-0000-0000-0000000063b2') ->> 'ok', 'true',
  'PAY-02: the resubmitted request can be approved');
select tests.clear_authentication();
reset role;
select is((select count(*)::int from public.payment_proofs where order_id = '00000000-0000-0000-0000-0000000063b2'
  and reference in ('PAY63-b2', 'PAY63-NEW')), 2, 'PAY-03: both proofs are kept');

-- Refund ----------------------------------------------------------------------------------------------
select tests.authenticate_as('pay63_asst');
select throws_ok($$ select public.teacher_refund_order('00000000-0000-0000-0000-0000000063b1') $$,
  'P0001', 'forbidden', 'PAY-11: an assistant cannot refund');
select tests.authenticate_as('pay63_teacher');
select throws_ok($$ select public.teacher_refund_order('00000000-0000-0000-0000-0000000063b5') $$,
  'P0001', 'invalid_state', 'PAY-11: only approved orders can be refunded');
select is(public.teacher_refund_order('00000000-0000-0000-0000-0000000063b1') ->> 'ok', 'true',
  'PAY-11: teacher refunds inside the window');
select tests.clear_authentication();
reset role;
select is((select status::text from public.orders where id = '00000000-0000-0000-0000-0000000063b1'), 'refunded',
  'PAY-11: the order is refunded');
select is((select status::text from public.enrollments where user_id = tests.get_supabase_uid('pay63_s1')), 'refunded',
  'PAY-11: the enrolment is revoked');
select is((select refunded_by from public.orders where id = '00000000-0000-0000-0000-0000000063b1'),
  tests.get_supabase_uid('pay63_teacher'), 'PAY-11: the refunding teacher is recorded');
select tests.authenticate_as('pay63_s1');
select is(public.has_access('00000000-0000-0000-0000-0000000063c1'), false, 'PAY-11: access is gone after the refund');
select tests.authenticate_as('pay63_teacher');
select throws_ok($$ select public.teacher_refund_order('00000000-0000-0000-0000-0000000063b1') $$,
  'P0001', 'invalid_state', 'PAY-11: a refunded order cannot be refunded again');

-- Outside the window (s2's order approved above) -------------------------------------------------------
select tests.clear_authentication();
reset role;
update public.orders set decided_at = now() - interval '25 hours' where id = '00000000-0000-0000-0000-0000000063b2';
select tests.authenticate_as('pay63_teacher');
select throws_ok($$ select public.teacher_refund_order('00000000-0000-0000-0000-0000000063b2') $$,
  'P0001', 'refund_window_closed', 'PAY-11: the server refuses a refund after the window');

-- Re-buying after a refund re-activates the same enrolment row -----------------------------------------
select tests.authenticate_as('pay63_s1');
select set_config('test.rebuy', public.create_order('00000000-0000-0000-0000-0000000063c1', 'instapay',
  current_date + 100, null)::text, true);
select is(current_setting('test.rebuy')::jsonb -> 'ok', 'true'::jsonb, 'PAY-02: a refunded student can order again');
select tests.clear_authentication();
reset role;
update public.orders set status = 'under_review'
  where id = (current_setting('test.rebuy')::jsonb -> 'order' ->> 'id')::uuid;
select tests.authenticate_as('pay63_teacher');
select is(public.approve_payment_request((current_setting('test.rebuy')::jsonb -> 'order' ->> 'id')::uuid) ->> 'ok',
  'true', 'PAY-02: the re-purchase is approved');
select tests.clear_authentication();
reset role;
select is((select status::text from public.enrollments where user_id = tests.get_supabase_uid('pay63_s1')), 'active',
  'PAY-02: the refunded enrolment is active again (still one row)');

select * from finish();
rollback;
