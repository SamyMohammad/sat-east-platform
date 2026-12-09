-- PAY-02: students cancel an unpaid order; get_my_orders also returns the course title and slug.
-- From templates/rpc.sql. Needs 'cancelled' from 20261207100300_pay02_order_cancelled.sql.
-- Audit of 'cancelled': the open-order unique index and expire_open_orders() only name awaiting_payment /
-- under_review / rejected, so a cancelled order is neither "open" nor expirable; list_payment_requests
-- lists it only in the unfiltered view.

create or replace function public.cancel_my_order(p_order_id uuid)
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
  perform private.hit_rate_limit('cancel_order:' || v_uid,
    private.setting_int('rate_order_per_hour'), 3600);

  if p_order_id is null then
    raise exception 'invalid_input';
  end if;

  select o.* into v_order from public.orders o
  where o.id = p_order_id and o.user_id = v_uid
  for update;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'order_not_found');
  end if;
  if v_order.status <> 'awaiting_payment' then
    return jsonb_build_object('ok', false, 'error', 'order_not_open');
  end if;

  update public.orders set status = 'cancelled' where id = v_order.id;
  return jsonb_build_object('ok', true, 'order_id', v_order.id, 'status', 'cancelled');
end;
$$;
revoke execute on function public.cancel_my_order(uuid) from public, anon;
grant execute on function public.cancel_my_order(uuid) to authenticated;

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
      'course_title', c.title, 'course_slug', c.slug,
      'amount_minor', o.amount_minor, 'currency', o.currency,
      'payment_method', o.payment_method, 'target_test_date', o.target_test_date,
      'expires_at', o.expires_at, 'created_at', o.created_at, 'decided_at', o.decided_at,
      'reject_reason', case when o.status = 'rejected' then o.reject_reason end,
      'receiver', case when o.status in ('awaiting_payment', 'rejected')
        then (select s.value -> o.payment_method from public.settings s where s.key = 'payment_methods') end)
      order by o.created_at desc, o.id)
    from public.orders o
    join public.courses c on c.id = o.course_id
    where o.user_id = auth.uid() and (p_course_id is null or o.course_id = p_course_id)
  ), '[]'::jsonb);
end;
$$;
revoke execute on function public.get_my_orders(uuid) from public, anon;
grant execute on function public.get_my_orders(uuid) to authenticated;
