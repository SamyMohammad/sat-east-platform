-- PAY-02 / PAY-03 / PAY-05 / PAY-11 / ADM-08: order RPCs. From templates/rpc.sql.
-- Errors after a rate-limit hit are RETURNED ({ok:false,error}) so the hit is kept; malformed input
-- is raised (pattern 20261018400000_lane1b_activation.sql). Reviewer/teacher RPCs raise.
-- Sections: 1 student RPCs | 2 reviewer RPCs | 3 teacher RPCs | 4 expiry cron.

-- 1. Student RPCs ---------------------------------------------------------------------------------
create or replace function public.create_order(
  p_course_id uuid,
  p_method text,
  p_target_test_date date,
  p_coupon_code text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid      uuid := auth.uid();
  v_price    jsonb;
  v_price_id uuid;
  v_amount   int;
  v_code     text := nullif(upper(btrim(coalesce(p_coupon_code, ''))), '');
  v_coupon   public.coupons%rowtype;
  v_open     uuid;
  v_order    public.orders%rowtype;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  perform private.hit_rate_limit('create_order:' || v_uid,
    private.setting_int('rate_order_per_hour'), 3600);

  if p_course_id is null or coalesce(p_method, '') not in ('instapay', 'wallet')
     or p_target_test_date is null
     or p_target_test_date < current_date - 1
     or p_target_test_date > current_date + private.setting_int('test_date_max_days') then
    raise exception 'invalid_input';
  end if;

  if not exists (select 1 from public.courses c where c.id = p_course_id and c.is_published) then
    return jsonb_build_object('ok', false, 'error', 'course_not_found');
  end if;
  if exists (select 1 from public.enrollments e
             where e.user_id = v_uid and e.course_id = p_course_id
               and e.status = 'active' and e.expires_at > now()) then
    return jsonb_build_object('ok', false, 'error', 'already_enrolled');
  end if;
  select o.id into v_open from public.orders o
  where o.user_id = v_uid and o.course_id = p_course_id
    and o.status in ('awaiting_payment', 'under_review', 'rejected');
  if found then
    return jsonb_build_object('ok', false, 'error', 'order_open_exists', 'order_id', v_open);
  end if;

  -- The amount comes only from prices (EGP) and the coupon; the client sends neither.
  v_price := private.course_price(p_course_id, 'EGP');
  if v_price is null or v_price ->> 'currency' <> 'EGP' then
    return jsonb_build_object('ok', false, 'error', 'price_unavailable');
  end if;
  v_amount := (v_price ->> 'amount_minor')::int;
  select pr.id into v_price_id from public.prices pr
  where pr.course_id = p_course_id and pr.kind = 'full' and pr.active
    and pr.currency = 'EGP' and pr.amount_minor = v_amount
  order by pr.created_at desc limit 1;

  if v_code is not null then
    select cp.* into v_coupon from public.coupons cp
    where cp.code = v_code and cp.active
      and (cp.course_id is null or cp.course_id = p_course_id)
      and (cp.expires_at is null or cp.expires_at > now())
      and (cp.max_uses is null or cp.used_count < cp.max_uses)
      and (cp.amount_off_minor is null or cp.currency is null or cp.currency = 'EGP');
    if not found then
      return jsonb_build_object('ok', false, 'error', 'invalid_coupon');
    end if;
    if v_coupon.percent_off is not null then
      v_amount := round(v_amount * (100 - v_coupon.percent_off) / 100.0)::int;
    else
      v_amount := greatest(v_amount - v_coupon.amount_off_minor, 0);
    end if;
  end if;

  insert into public.orders
    (user_id, course_id, price_id, coupon_id, amount_minor, currency, status, payment_method,
     target_test_date, expires_at)
  values
    (v_uid, p_course_id, v_price_id, v_coupon.id, v_amount, 'EGP', 'awaiting_payment', p_method,
     p_target_test_date, now() + make_interval(hours => private.setting_int('order_expiry_hours')))
  on conflict (user_id, course_id)
    where status in ('awaiting_payment', 'under_review', 'rejected') do nothing
  returning * into v_order;
  if v_order.id is null then
    return jsonb_build_object('ok', false, 'error', 'order_open_exists');
  end if;

  return jsonb_build_object(
    'ok', true,
    'order', jsonb_build_object(
      'id', v_order.id, 'course_id', v_order.course_id, 'status', v_order.status,
      'amount_minor', v_order.amount_minor, 'currency', v_order.currency,
      'payment_method', v_order.payment_method, 'target_test_date', v_order.target_test_date,
      'expires_at', v_order.expires_at, 'coupon_code', v_coupon.code),
    'receiver', (select s.value -> p_method from public.settings s where s.key = 'payment_methods'));
end;
$$;
revoke execute on function public.create_order(uuid, text, date, text) from public, anon;
grant execute on function public.create_order(uuid, text, date, text) to authenticated;

create or replace function public.submit_payment_proof(
  p_order_id uuid,
  p_reference text,
  p_sender text,
  p_screenshot_path text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid      uuid := auth.uid();
  v_ref      text := btrim(coalesce(p_reference, ''));
  v_sender   text := btrim(coalesce(p_sender, ''));
  v_order    public.orders%rowtype;
  v_existing public.payment_proofs%rowtype;
  v_proof_id uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  perform private.hit_rate_limit('submit_proof:' || v_uid,
    private.setting_int('rate_proof_per_hour'), 3600);

  if p_order_id is null or length(v_ref) not between 4 and 64 or length(v_sender) not between 3 and 64
     or p_screenshot_path is null
     or p_screenshot_path !~ ('^' || v_uid::text || '/' || p_order_id::text || '/[A-Za-z0-9._-]{1,100}$') then
    raise exception 'invalid_input';
  end if;

  select o.* into v_order from public.orders o
  where o.id = p_order_id and o.user_id = v_uid
  for update;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'order_not_found');
  end if;
  if v_order.status not in ('awaiting_payment', 'rejected') then
    return jsonb_build_object('ok', false, 'error', 'order_not_open');
  end if;
  if (v_order.status = 'awaiting_payment' and v_order.expires_at <= now())
     or (v_order.status = 'rejected'
         and coalesce(v_order.decided_at, v_order.created_at)
             + make_interval(hours => private.setting_int('order_expiry_hours')) <= now()) then
    return jsonb_build_object('ok', false, 'error', 'order_expired');
  end if;
  if not exists (select 1 from storage.objects so
                 where so.bucket_id = 'payment-proofs' and so.name = p_screenshot_path) then
    return jsonb_build_object('ok', false, 'error', 'proof_missing');
  end if;

  select pp.* into v_existing from public.payment_proofs pp
  where pp.method = v_order.payment_method and lower(pp.reference) = lower(v_ref);
  if found and v_existing.order_id <> p_order_id then
    return jsonb_build_object('ok', false, 'error', 'duplicate_reference');
  end if;
  if found then
    update public.payment_proofs
    set sender = v_sender, screenshot_path = p_screenshot_path, created_at = now()
    where id = v_existing.id;
  else
    insert into public.payment_proofs (order_id, method, reference, sender, screenshot_path)
    values (p_order_id, v_order.payment_method, v_ref, v_sender, p_screenshot_path)
    on conflict do nothing
    returning id into v_proof_id;
    if v_proof_id is null then
      return jsonb_build_object('ok', false, 'error', 'duplicate_reference');
    end if;
  end if;

  update public.orders
  set status = 'under_review', reject_reason = null, reviewed_by = null, decided_at = null
  where id = p_order_id;

  return jsonb_build_object('ok', true, 'order_id', p_order_id, 'status', 'under_review');
end;
$$;
revoke execute on function public.submit_payment_proof(uuid, text, text, text) from public, anon;
grant execute on function public.submit_payment_proof(uuid, text, text, text) to authenticated;

create or replace function public.get_my_orders(p_course_id uuid default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', o.id, 'course_id', o.course_id, 'status', o.status,
      'amount_minor', o.amount_minor, 'currency', o.currency,
      'payment_method', o.payment_method, 'target_test_date', o.target_test_date,
      'expires_at', o.expires_at, 'created_at', o.created_at, 'decided_at', o.decided_at,
      'reject_reason', case when o.status = 'rejected' then o.reject_reason end,
      'receiver', case when o.status in ('awaiting_payment', 'rejected')
        then (select s.value -> o.payment_method from public.settings s where s.key = 'payment_methods') end)
      order by o.created_at desc, o.id)
    from public.orders o
    where o.user_id = auth.uid() and (p_course_id is null or o.course_id = p_course_id)
  ), '[]'::jsonb);
end;
$$;
revoke execute on function public.get_my_orders(uuid) from public, anon;
grant execute on function public.get_my_orders(uuid) to authenticated;

-- 2. Reviewer RPCs (teacher or assistant) ---------------------------------------------------------
create or replace function public.list_payment_requests(
  p_status text default null,
  p_page int default 1
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_page_size int;
  v_total     bigint;
  v_rows      jsonb;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  if not public.can_review_payments() then
    raise exception 'forbidden';
  end if;
  if p_page is null or p_page < 1
     or (p_status is not null and p_status not in
         ('awaiting_payment', 'under_review', 'approved', 'rejected', 'expired', 'refunded')) then
    raise exception 'invalid_input';
  end if;
  v_page_size := private.setting_int('payment_page_size');

  select count(*) into v_total from public.orders o
  where p_status is null or o.status::text = p_status;

  select coalesce(jsonb_agg(r.row order by r.sort_at desc, r.oid), '[]'::jsonb) into v_rows
  from (
    select o.id as oid, coalesce(pf.created_at, o.created_at) as sort_at,
      jsonb_build_object(
        'order_id', o.id, 'status', o.status, 'student_id', o.user_id,
        'student_name', p.full_name, 'student_email', u.email,
        'course_id', o.course_id, 'course_title', c.title,
        'amount_minor', o.amount_minor, 'currency', o.currency,
        'payment_method', o.payment_method, 'target_test_date', o.target_test_date,
        'created_at', o.created_at, 'decided_at', o.decided_at, 'reject_reason', o.reject_reason,
        'proof', case when pf.id is null then null else jsonb_build_object(
          'reference', pf.reference, 'sender', pf.sender,
          'screenshot_path', pf.screenshot_path, 'created_at', pf.created_at) end) as row
    from public.orders o
    join public.courses c on c.id = o.course_id
    join public.profiles p on p.id = o.user_id
    left join auth.users u on u.id = o.user_id
    left join lateral (
      select x.* from public.payment_proofs x
      where x.order_id = o.id order by x.created_at desc, x.id limit 1
    ) pf on true
    where p_status is null or o.status::text = p_status
    order by coalesce(pf.created_at, o.created_at) desc, o.id
    limit v_page_size offset ((p_page::bigint - 1) * v_page_size)
  ) r;

  return jsonb_build_object('total', v_total, 'page', p_page, 'page_size', v_page_size, 'rows', v_rows);
end;
$$;
revoke execute on function public.list_payment_requests(text, int) from public, anon;
grant execute on function public.list_payment_requests(text, int) to authenticated;

create or replace function public.approve_payment_request(p_order_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid           uuid := auth.uid();
  v_order         public.orders%rowtype;
  v_expires_at    timestamptz;
  v_enrollment_id uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if not public.can_review_payments() then
    raise exception 'forbidden';
  end if;
  if p_order_id is null then
    raise exception 'invalid_input';
  end if;

  select o.* into v_order from public.orders o where o.id = p_order_id for update;
  if not found then
    raise exception 'order_not_found';
  end if;
  if v_order.user_id = v_uid then
    raise exception 'forbidden';  -- nobody decides their own payment
  end if;
  if v_order.status <> 'under_review' then
    raise exception 'invalid_state';
  end if;
  if exists (select 1 from public.enrollments e
             where e.user_id = v_order.user_id and e.course_id = v_order.course_id
               and e.status = 'active' and e.expires_at > now()) then
    raise exception 'already_enrolled';
  end if;

  v_expires_at := private.access_expires_at(v_order.target_test_date);
  -- A refunded or expired enrolment row is re-activated (unique per student and course).
  insert into public.enrollments
    (user_id, course_id, order_id, status, target_test_date, starts_at, expires_at)
  values
    (v_order.user_id, v_order.course_id, v_order.id, 'active', v_order.target_test_date, now(), v_expires_at)
  on conflict (user_id, course_id) do update
    set order_id = excluded.order_id, status = 'active', target_test_date = excluded.target_test_date,
        starts_at = excluded.starts_at, expires_at = excluded.expires_at
  returning id into v_enrollment_id;

  if v_order.coupon_id is not null then
    update public.coupons set used_count = used_count + 1 where id = v_order.coupon_id;
  end if;
  update public.orders
  set status = 'approved', reviewed_by = v_uid, decided_at = now(), paid_at = now(), reject_reason = null
  where id = v_order.id;
  insert into public.audit_log (actor, action, entity, entity_id, diff)
  values (v_uid, 'payment.approve', 'orders', v_order.id,
          jsonb_build_object('amount_minor', v_order.amount_minor, 'enrollment_id', v_enrollment_id));

  return jsonb_build_object('ok', true, 'order_id', v_order.id, 'enrollment_id', v_enrollment_id,
                            'expires_at', v_expires_at);
end;
$$;
revoke execute on function public.approve_payment_request(uuid) from public, anon;
grant execute on function public.approve_payment_request(uuid) to authenticated;

create or replace function public.reject_payment_request(p_order_id uuid, p_reason text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid    uuid := auth.uid();
  v_reason text := btrim(coalesce(p_reason, ''));
  v_order  public.orders%rowtype;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if not public.can_review_payments() then
    raise exception 'forbidden';
  end if;
  if p_order_id is null or v_reason = '' or length(v_reason) > 500 then
    raise exception 'invalid_input';
  end if;

  select o.* into v_order from public.orders o where o.id = p_order_id for update;
  if not found then
    raise exception 'order_not_found';
  end if;
  if v_order.user_id = v_uid then
    raise exception 'forbidden';
  end if;
  if v_order.status <> 'under_review' then
    raise exception 'invalid_state';
  end if;

  update public.orders
  set status = 'rejected', reviewed_by = v_uid, decided_at = now(), reject_reason = v_reason
  where id = v_order.id;
  insert into public.audit_log (actor, action, entity, entity_id, diff)
  values (v_uid, 'payment.reject', 'orders', v_order.id, jsonb_build_object('reason', v_reason));

  return jsonb_build_object('ok', true, 'order_id', v_order.id);
end;
$$;
revoke execute on function public.reject_payment_request(uuid, text) from public, anon;
grant execute on function public.reject_payment_request(uuid, text) to authenticated;

-- 3. Teacher-only RPCs ------------------------------------------------------------------------------
create or replace function public.teacher_refund_order(p_order_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid   uuid := auth.uid();
  v_order public.orders%rowtype;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if not public.is_teacher() then
    raise exception 'forbidden';
  end if;
  if p_order_id is null then
    raise exception 'invalid_input';
  end if;

  select o.* into v_order from public.orders o where o.id = p_order_id for update;
  if not found then
    raise exception 'order_not_found';
  end if;
  if v_order.status <> 'approved' then
    raise exception 'invalid_state';
  end if;
  if now() > v_order.decided_at + make_interval(hours => private.setting_int('refund_window_hours')) then
    raise exception 'refund_window_closed';
  end if;

  update public.orders set status = 'refunded', refunded_at = now(), refunded_by = v_uid
  where id = v_order.id;
  update public.enrollments set status = 'refunded' where order_id = v_order.id;
  insert into public.audit_log (actor, action, entity, entity_id, diff)
  values (v_uid, 'payment.refund', 'orders', v_order.id,
          jsonb_build_object('amount_minor', v_order.amount_minor));

  return jsonb_build_object('ok', true, 'order_id', v_order.id);
end;
$$;
revoke execute on function public.teacher_refund_order(uuid) from public, anon;
grant execute on function public.teacher_refund_order(uuid) to authenticated;

create or replace function public.teacher_set_assistant(p_email text, p_enabled boolean)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid    uuid := auth.uid();
  v_email  text := pg_catalog.lower(pg_catalog.btrim(coalesce(p_email, '')));
  v_target uuid;
  v_role   public.user_role;
  v_new    public.user_role;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if not public.is_teacher() then
    raise exception 'forbidden';
  end if;
  if v_email = '' or p_enabled is null then
    raise exception 'invalid_input';
  end if;

  select u.id, p.role into v_target, v_role
  from auth.users u join public.profiles p on p.id = u.id
  where pg_catalog.lower(pg_catalog.btrim(u.email)) = v_email;
  if v_target is null then
    raise exception 'student_not_found';
  end if;
  if v_role not in ('student', 'assistant') then
    raise exception 'forbidden';  -- teachers and parents are never changed here
  end if;

  v_new := case when p_enabled then 'assistant'::public.user_role else 'student'::public.user_role end;
  update public.profiles set role = v_new where id = v_target;
  -- Counts and ids only: no email in the audit trail.
  insert into public.audit_log (actor, action, entity, entity_id, diff)
  values (v_uid, 'role.assistant_set', 'profiles', v_target,
          jsonb_build_object('enabled', p_enabled, 'from', v_role, 'to', v_new));

  return jsonb_build_object('ok', true, 'user_id', v_target, 'role', v_new);
end;
$$;
revoke execute on function public.teacher_set_assistant(text, boolean) from public, anon;
grant execute on function public.teacher_set_assistant(text, boolean) to authenticated;

create or replace function public.teacher_get_payment_settings()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  if not public.is_teacher() then
    raise exception 'forbidden';
  end if;
  return jsonb_build_object('methods',
    (select s.value from public.settings s where s.key = 'payment_methods'));
end;
$$;
revoke execute on function public.teacher_get_payment_settings() from public, anon;
grant execute on function public.teacher_get_payment_settings() to authenticated;

-- Shape: {instapay:{ipa,receiver_name}, wallet:{number,provider,receiver_name}}, every value a
-- string of at most 100 characters; unknown keys are refused.
create or replace function private.valid_payment_methods(p_methods jsonb)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select pg_catalog.jsonb_typeof(p_methods) = 'object'
    and (select pg_catalog.array_agg(k order by k) from pg_catalog.jsonb_object_keys(p_methods) k)
        = array['instapay', 'wallet']
    and pg_catalog.jsonb_typeof(p_methods -> 'instapay') = 'object'
    and pg_catalog.jsonb_typeof(p_methods -> 'wallet') = 'object'
    and (select pg_catalog.array_agg(k order by k) from pg_catalog.jsonb_object_keys(p_methods -> 'instapay') k)
        = array['ipa', 'receiver_name']
    and (select pg_catalog.array_agg(k order by k) from pg_catalog.jsonb_object_keys(p_methods -> 'wallet') k)
        = array['number', 'provider', 'receiver_name']
    and not exists (
      select 1 from pg_catalog.jsonb_each(p_methods) m, pg_catalog.jsonb_each(m.value) f
      where pg_catalog.jsonb_typeof(f.value) <> 'string' or pg_catalog.length(f.value #>> '{}') > 100);
$$;
revoke execute on function private.valid_payment_methods(jsonb) from public, anon, authenticated;

create or replace function public.teacher_save_payment_settings(p_methods jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if not public.is_teacher() then
    raise exception 'forbidden';
  end if;
  if p_methods is null or not private.valid_payment_methods(p_methods) then
    raise exception 'invalid_input';
  end if;

  update public.settings set value = p_methods, updated_at = now() where key = 'payment_methods';
  insert into public.audit_log (actor, action, entity, entity_id)
  values (v_uid, 'payment.settings_save', 'settings', null);

  return jsonb_build_object('ok', true, 'methods', p_methods);
end;
$$;
revoke execute on function public.teacher_save_payment_settings(jsonb) from public, anon;
grant execute on function public.teacher_save_payment_settings(jsonb) to authenticated;

create or replace function public.teacher_set_price(p_course_id uuid, p_amount_minor int)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_id  uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if not public.is_teacher() then
    raise exception 'forbidden';
  end if;
  if p_course_id is null or p_amount_minor is null or p_amount_minor < 0
     or not exists (select 1 from public.courses c where c.id = p_course_id) then
    raise exception 'invalid_input';
  end if;

  -- Past orders keep their locked amount; only the current EGP full price moves.
  update public.prices set amount_minor = p_amount_minor
  where course_id = p_course_id and currency = 'EGP' and kind = 'full' and active
  returning id into v_id;
  if v_id is null then
    insert into public.prices (course_id, currency, amount_minor, kind)
    values (p_course_id, 'EGP', p_amount_minor, 'full')
    returning id into v_id;
  end if;
  insert into public.audit_log (actor, action, entity, entity_id, diff)
  values (v_uid, 'payment.price_set', 'prices', v_id, jsonb_build_object('amount_minor', p_amount_minor));

  return jsonb_build_object('ok', true, 'price_id', v_id, 'amount_minor', p_amount_minor);
end;
$$;
revoke execute on function public.teacher_set_price(uuid, int) from public, anon;
grant execute on function public.teacher_set_price(uuid, int) to authenticated;

-- 4. Expiry cron (pattern 20261018100000_lane2a_expire_cron.sql) -----------------------------------
create or replace function private.expire_open_orders()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_expired int;
begin
  with due as (
    select o.id from public.orders o
    where (o.status = 'awaiting_payment' and o.expires_at <= pg_catalog.now())
       or (o.status = 'rejected'
           and coalesce(o.decided_at, o.created_at)
               + pg_catalog.make_interval(hours => private.setting_int('order_expiry_hours'))
               <= pg_catalog.now())
    order by o.id
    for update skip locked
  )
  update public.orders o set status = 'expired' from due where o.id = due.id;
  get diagnostics v_expired = row_count;
  return v_expired;
end;
$$;
revoke execute on function private.expire_open_orders() from public, anon, authenticated;

select cron.schedule('expire-orders', '*/10 * * * *', 'select private.expire_open_orders()');
