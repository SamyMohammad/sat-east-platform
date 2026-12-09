-- PAY-02 / PAY-03 / PAY-11 / ADM-08: manual-transfer orders, payment proofs, reviewer helper,
-- settings, proof bucket. From templates/table.sql + setting.sql. No gateway: the Paymob columns stay
-- (gateway is now optional, "reserved for a future gateway").
-- Sections: 1 order_status | 2 orders columns | 3 helpers | 4 payment_proofs | 5 settings |
--           6 redeem refactor | 7 proof bucket.

-- 1. order_status ---------------------------------------------------------------------------------
-- No order rows exist in production, so the type is replaced; the mapping keeps dev rows valid.
alter type public.order_status rename to order_status_old;
create type public.order_status as enum
  ('awaiting_payment', 'under_review', 'approved', 'rejected', 'expired', 'refunded');
alter table public.orders alter column status drop default;
alter table public.orders alter column status type public.order_status using (
  case status::text
    when 'pending' then 'awaiting_payment'
    when 'paid' then 'approved'
    when 'failed' then 'rejected'
    else status::text
  end)::public.order_status;
alter table public.orders alter column status set default 'awaiting_payment';
drop type public.order_status_old;

-- 2. orders columns -------------------------------------------------------------------------------
alter table public.orders
  alter column gateway drop not null,
  add column payment_method text check (payment_method in ('instapay', 'wallet')),
  add column target_test_date date,
  add column expires_at timestamptz,
  add column reviewed_by uuid references public.profiles (id) on delete set null,
  add column decided_at timestamptz,
  add column reject_reason text,
  add column refunded_at timestamptz,
  add column refunded_by uuid references public.profiles (id) on delete set null;
comment on column public.orders.gateway is 'Reserved for a future payment gateway; null for manual transfer.';

-- One open order per student per course.
create unique index orders_one_open_per_course_idx on public.orders (user_id, course_id)
  where status in ('awaiting_payment', 'under_review', 'rejected');
create index orders_status_idx on public.orders (status);
create index orders_reviewed_by_idx on public.orders (reviewed_by);
create index orders_refunded_by_idx on public.orders (refunded_by);

-- Students read the lifecycle columns; reviewed_by / refunded_by / raw_payload stay hidden.
grant select (payment_method, target_test_date, expires_at, decided_at, reject_reason, refunded_at)
  on public.orders to authenticated;

-- 3. Helpers --------------------------------------------------------------------------------------
-- Like is_teacher() (policies run as the caller): reads only the caller's own role.
create function public.can_review_payments()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles
    where id = (select auth.uid()) and role in ('teacher', 'assistant')
  );
$$;
revoke execute on function public.can_review_payments() from public, anon;
grant execute on function public.can_review_payments() to authenticated;

create policy "orders: reviewers select all" on public.orders
  for select to authenticated using ((select public.can_review_payments()));

-- PAY-07 access window, shared by code redemption and order approval.
create or replace function private.access_expires_at(p_target_test_date date)
returns timestamptz
language sql
stable
set search_path = ''
as $$
  select greatest(
    (p_target_test_date + private.setting_int('access_grace_days') + 1)::timestamp
      at time zone 'UTC',
    pg_catalog.now() + pg_catalog.make_interval(days => private.setting_int('access_min_days'))
  );
$$;
revoke execute on function private.access_expires_at(date) from public, anon, authenticated;

-- 4. payment_proofs -------------------------------------------------------------------------------
create table public.payment_proofs (
  id              uuid primary key default gen_random_uuid(),
  order_id        uuid not null references public.orders (id) on delete cascade,
  method          text not null check (method in ('instapay', 'wallet')),
  reference       text not null,
  sender          text not null,
  screenshot_path text not null,
  created_at      timestamptz not null default now()
);
create unique index payment_proofs_method_reference_key
  on public.payment_proofs (method, lower(reference));
create index payment_proofs_order_id_idx on public.payment_proofs (order_id, created_at desc);

alter table public.payment_proofs enable row level security;
revoke all on public.payment_proofs from anon, authenticated;
grant select on public.payment_proofs to authenticated;
create policy "payment_proofs: student selects own" on public.payment_proofs
  for select to authenticated
  using (exists (select 1 from public.orders o
                 where o.id = order_id and o.user_id = (select auth.uid())));
create policy "payment_proofs: reviewers select all" on public.payment_proofs
  for select to authenticated using ((select public.can_review_payments()));

-- 5. Settings (templates/setting.sql) --------------------------------------------------------------
insert into public.settings (key, value) values
  ('payment_methods', '{"instapay":{"ipa":"","receiver_name":""},"wallet":{"number":"","provider":"","receiver_name":""}}'::jsonb),
  ('order_expiry_hours', '48'::jsonb),
  ('proof_retention_days', '90'::jsonb),
  ('refund_window_hours', '24'::jsonb),
  ('rate_order_per_hour', '10'::jsonb),
  ('rate_proof_per_hour', '10'::jsonb),
  ('payment_page_size', '20'::jsonb),
  ('proof_max_mb', '5'::jsonb)
on conflict (key) do nothing;

-- Latest definition (20261120100000_mck09_unlock_all_topics.sql) plus the payment group.
create or replace function private.teacher_setting_spec()
returns table (key text, grp text, label text, unit text, min int, max int, sort int)
language sql
immutable
set search_path = ''
as $$
  values
    ('pass_mark','Quiz','Pass mark','%',1,100,1),
    ('cooldown_h','Quiz','Retake cooldown','hours',0,168,2),
    ('quiz_size','Quiz','Questions per quiz','questions',1,60,3),
    ('quiz_time_per_q_s','Quiz','Time per question','seconds',15,600,4),
    ('quiz_warn_s','Quiz','Time warning at','seconds left',0,1800,5),
    ('practice_min','Practice','Practice before quiz','questions',0,50,6),
    ('homework_size','Practice','Homework size','questions',1,60,7),
    ('review_max','Practice','Review set max','questions',1,30,8),
    ('review_per_skill','Practice','Review per skill','questions',1,10,9),
    ('access_grace_days','Access','Days after test date','days',0,60,10),
    ('access_min_days','Access','Minimum access','days',1,365,11),
    ('test_date_max_days','Access','Latest test date','days ahead',30,730,12),
    ('device_limit','Devices','Devices per student','devices',1,5,13),
    ('ai_daily_cap','AI','AI questions per day','per day',0,200,14),
    ('mock_unlock_require_all_topics','Mock','Require all topics before mocks','1 = yes, 0 = no',0,1,15),
    ('mock_unlock_first_topics','Mock','Topics to unlock mock 1','topics',0,50,16),
    ('mock_unlock_step_topics','Mock','Extra topics per next mock','topics',0,50,17),
    ('mock_gap_s','Mock','Break between modules','seconds',0,900,18),
    ('mock_warn_s','Mock','Mock time warning at','seconds left',0,1800,19),
    ('sat_scale_margin','Mock','Score range margin','points',0,100,20),
    ('order_expiry_hours','Payments','Order expires after','hours',1,168,21),
    ('proof_retention_days','Payments','Keep payment proofs','days',1,365,22),
    ('refund_window_hours','Payments','Refund window','hours',0,168,23);
$$;
revoke all on function private.teacher_setting_spec() from public, anon, authenticated, service_role;

-- 6. redeem_activation_code now uses the shared window (behaviour unchanged) -----------------------
create or replace function public.redeem_activation_code(
  p_code text,
  p_target_test_date date
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_code text;
  v_activation public.activation_codes%rowtype;
  v_course public.courses%rowtype;
  v_enrollment_id uuid;
  v_expires_at timestamptz;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  perform private.hit_rate_limit('redeem:' || v_uid,
    private.setting_int('rate_redeem_per_min'), 60);

  v_code := upper(translate(btrim(p_code), '- ', ''));
  if v_code is null or v_code = '' or p_target_test_date is null
     or p_target_test_date < current_date - 1
     or p_target_test_date > current_date + private.setting_int('test_date_max_days') then
    raise exception 'invalid_input';
  end if;

  select a.* into v_activation
  from public.activation_codes a
  where a.code = v_code
  for update;
  if not found then
    -- Raising would roll back the quota increment, allowing unlimited wrong guesses.
    return jsonb_build_object('ok', false, 'error', 'code_invalid');
  end if;
  select c.* into v_course from public.courses c
  where c.id = v_activation.course_id and c.is_published;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'code_invalid');
  end if;
  if v_activation.redeemed_by is not null or v_activation.redeemed_at is not null then
    return jsonb_build_object('ok', false, 'error', 'code_used');
  end if;

  v_expires_at := private.access_expires_at(p_target_test_date);
  -- The unique constraint also handles concurrent use of DIFFERENT codes for one course.
  -- No exception block: a duplicate must retain its rate-limit increment too.
  insert into public.enrollments
    (user_id, course_id, activation_code_id, status, target_test_date, starts_at, expires_at)
  values
    (v_uid, v_course.id, v_activation.id, 'active', p_target_test_date, now(), v_expires_at)
  on conflict (user_id, course_id) do nothing
  returning id into v_enrollment_id;
  if v_enrollment_id is null then
    return jsonb_build_object('ok', false, 'error', 'already_enrolled');
  end if;

  update public.activation_codes
  set redeemed_by = v_uid, redeemed_at = now()
  where id = v_activation.id;

  return jsonb_build_object(
    'ok', true, 'course_id', v_course.id, 'course_slug', v_course.slug,
    'course_title', v_course.title, 'target_test_date', p_target_test_date,
    'expires_at', v_expires_at
  );
end;
$$;
revoke execute on function public.redeem_activation_code(text, date) from public, anon;
grant execute on function public.redeem_activation_code(text, date) to authenticated;

-- 7. Proof bucket (pattern 20261027100000_l3_notes.sql) --------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
select 'payment-proofs', 'payment-proofs', false, (s.value::bigint) * 1024 * 1024,
       array['image/jpeg', 'image/png', 'image/webp']
from public.settings s where s.key = 'proof_max_mb'
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

-- Object names are {user_id}/{order_id}/{file}. The policies call these functions by OID; private
-- schema USAGE stays revoked.
create function private.proof_object_visible(p_name text)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    return false;
  end if;
  if public.can_review_payments() then
    return true;
  end if;
  return pg_catalog.regexp_match(p_name,
    '^' || v_uid::text || '/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[A-Za-z0-9._-]{1,100}$')
    is not null;
end;
$$;
revoke all on function private.proof_object_visible(text) from public, anon, authenticated, service_role;
grant execute on function private.proof_object_visible(text) to authenticated;

-- Upload only into an own order that still takes a proof: awaiting payment and not lapsed, or rejected
-- less than order_expiry_hours ago (the same window the expiry job uses).
create function private.proof_upload_allowed(p_name text)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_parts text[];
begin
  if v_uid is null then
    return false;
  end if;
  v_parts := pg_catalog.regexp_match(p_name,
    '^' || v_uid::text || '/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})/[A-Za-z0-9._-]{1,100}$');
  if v_parts is null then
    return false;
  end if;
  return exists (
    select 1 from public.orders o
    where o.id = v_parts[1]::uuid and o.user_id = v_uid
      and ((o.status = 'rejected'
            and coalesce(o.decided_at, o.created_at)
                + pg_catalog.make_interval(hours => private.setting_int('order_expiry_hours')) > pg_catalog.now())
           or (o.status = 'awaiting_payment' and o.expires_at > pg_catalog.now())));
end;
$$;
revoke all on function private.proof_upload_allowed(text) from public, anon, authenticated, service_role;
grant execute on function private.proof_upload_allowed(text) to authenticated;

create policy "payment-proofs: read own or review" on storage.objects
  for select to authenticated
  using (bucket_id = 'payment-proofs' and private.proof_object_visible(name));
create policy "payment-proofs: upload to open order" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'payment-proofs' and private.proof_upload_allowed(name));
-- No update or delete policy: clients cannot change or remove proofs.
