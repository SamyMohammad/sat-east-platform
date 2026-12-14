-- PAY-05 / ADM-05: coupon admin for the Sales area (teacher only). From templates/rpc.sql.
-- Spec: docs/superpowers/specs/2026-12-07-pay-manual-transfer-design.md (Story 4, S4-2 .. S4-5).
-- Sections: 1 teacher_list_coupons | 2 teacher_save_coupon | 3 create_order (S4-4 zero-amount guard).

-- 1. List -----------------------------------------------------------------------------------------
-- Newest first. status uses the server clock, first match wins; locked = any order uses the coupon.
create or replace function public.teacher_list_coupons()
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

  return coalesce((
    select pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'id', cp.id,
        'code', cp.code,
        'course_id', cp.course_id,
        'course_title', c.title,
        'percent_off', cp.percent_off,
        'amount_off_minor', cp.amount_off_minor,
        'currency', cp.currency,
        'max_uses', cp.max_uses,
        'used_count', cp.used_count,
        'expires_at', cp.expires_at,
        'active', cp.active,
        'status', case
          when not cp.active then 'inactive'
          when cp.expires_at is not null and cp.expires_at <= pg_catalog.now() then 'expired'
          when cp.max_uses is not null and cp.used_count >= cp.max_uses then 'used_up'
          else 'active' end,
        'locked', exists (select 1 from public.orders o where o.coupon_id = cp.id),
        'created_at', cp.created_at)
      order by cp.created_at desc, cp.id)
    from public.coupons cp
    left join public.courses c on c.id = cp.course_id
  ), '[]'::jsonb);
end;
$$;
revoke execute on function public.teacher_list_coupons() from public, anon;
grant execute on function public.teacher_list_coupons() to authenticated;

-- 2. Save -----------------------------------------------------------------------------------------
-- p_id null creates, otherwise edits. The code never changes (S4-2); discount and course lock once an
-- order uses the coupon (S4-3); an active coupon may not cover the whole price (S4-4).
create or replace function public.teacher_save_coupon(
  p_id uuid,
  p_code text,
  p_course_id uuid,
  p_percent_off int,
  p_amount_off_minor int,
  p_max_uses int,
  p_expires_at timestamptz,
  p_active boolean
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid    uuid := auth.uid();
  v_code   text := upper(btrim(coalesce(p_code, '')));
  v_coupon public.coupons%rowtype;
  v_price  int;
  v_id     uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if not public.is_teacher() then
    raise exception 'forbidden';
  end if;

  if p_active is null
     -- Create only: a coupon made in SQL may have another shape and must stay editable.
     or (p_id is null and v_code !~ '^[A-Z0-9_-]{3,32}$')
     or (p_percent_off is null) = (p_amount_off_minor is null)
     or p_percent_off not between 1 and 100
     or p_amount_off_minor < 1 or p_max_uses < 1
     or (p_course_id is not null
         and not exists (select 1 from public.courses c where c.id = p_course_id)) then
    raise exception 'invalid_input';
  end if;

  if p_id is not null then
    select cp.* into v_coupon from public.coupons cp where cp.id = p_id for update;
    if not found then
      raise exception 'coupon_not_found';
    end if;
    if upper(btrim(v_coupon.code)) <> v_code then
      raise exception 'invalid_input';  -- the code never changes (S4-2)
    end if;
    if (v_coupon.course_id, v_coupon.percent_off, v_coupon.amount_off_minor)
         is distinct from (p_course_id, p_percent_off, p_amount_off_minor)
       and exists (select 1 from public.orders o where o.coupon_id = p_id) then
      raise exception 'in_use';
    end if;
  end if;

  if p_active then
    if p_course_id is not null then
      select pr.amount_minor into v_price from public.prices pr
      where pr.course_id = p_course_id and pr.kind = 'full' and pr.active and pr.currency = 'EGP'
      order by pr.created_at desc limit 1;
    else
      select min(pr.amount_minor) into v_price
      from public.prices pr join public.courses c on c.id = pr.course_id
      where c.is_published and pr.kind = 'full' and pr.active and pr.currency = 'EGP';
    end if;
    if p_percent_off = 100 or p_amount_off_minor >= v_price then  -- no price yet: only 100% is refused
      raise exception 'coupon_covers_price';
    end if;
  end if;

  if p_id is null then
    insert into public.coupons
      (code, course_id, percent_off, amount_off_minor, currency, max_uses, expires_at, active)
    values
      (v_code, p_course_id, p_percent_off, p_amount_off_minor,
       case when p_amount_off_minor is null then null else 'EGP' end,
       p_max_uses, p_expires_at, p_active)
    on conflict (code) do nothing
    returning id into v_id;
    if v_id is null then
      raise exception 'coupon_code_taken';
    end if;
  else
    update public.coupons cp
    set course_id = p_course_id,
        percent_off = p_percent_off,
        amount_off_minor = p_amount_off_minor,
        currency = case when p_amount_off_minor is null then null else 'EGP' end,
        max_uses = p_max_uses,
        expires_at = p_expires_at,
        active = p_active
    where cp.id = p_id;
    v_id := p_id;
  end if;

  insert into public.audit_log (actor, action, entity, entity_id, diff)
  values (v_uid, 'payment.coupon_save', 'coupons', v_id,
    jsonb_build_object('created', p_id is null, 'active', p_active, 'percent_off', p_percent_off,
      'amount_off_minor', p_amount_off_minor, 'max_uses', p_max_uses, 'course_id', p_course_id));

  return jsonb_build_object('ok', true, 'id', v_id);
end;
$$;
revoke execute on function public.teacher_save_coupon(uuid, text, uuid, int, int, int, timestamptz, boolean)
  from public, anon;
grant execute on function public.teacher_save_coupon(uuid, text, uuid, int, int, int, timestamptz, boolean)
  to authenticated;

-- 3. create_order -----------------------------------------------------------------------------------
-- Body copied unchanged from 20261207100200_pay02_order_rpcs.sql; the only change is the
-- `v_amount <= 0` check at the end of the coupon branch (S4-4).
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
    if v_amount <= 0 then  -- a free order has nothing to transfer (S4-4)
      return jsonb_build_object('ok', false, 'error', 'invalid_coupon');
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
