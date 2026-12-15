-- PAY-12 / story 5 PR (b): payment emails (spec D7). The client asks the `api` Edge Function to
-- notify after an action commits; the function calls claim_payment_email as the caller. The claim
-- is a once-only guard (one email per order and event) and returns the recipients and the facts
-- for the email, so the client never supplies content or addresses. Built from supabase/templates/.

-- 1. Claims (secret data: recipient lists never leave through the Data API) -------------------------
create table private.order_emails (
  order_id   uuid not null references public.orders (id) on delete cascade,
  event      text not null check (event in ('requested', 'approved', 'rejected')),
  attempts   int not null default 1,
  released   boolean not null default false,
  -- The round this claim belongs to: the latest proof's time for 'requested', decided_at for a
  -- decision. A resubmitted proof or a new decision starts a new round, so it is emailed again.
  round_at   timestamptz,
  created_at timestamptz not null default now(),
  primary key (order_id, event)
);
alter table private.order_emails enable row level security;
-- No grants and a deny-all policy: only the security definer functions below touch it.
revoke all on private.order_emails from public, anon, authenticated;
create policy "order_emails: no direct access"
  on private.order_emails as restrictive for all
  to public
  using (false)
  with check (false);

-- 2. Shared check: caller may notify this event for this order ---------------------------------------
create or replace function private.payment_email_allowed(p_order_id uuid, p_event text)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid    uuid := auth.uid();
  v_order  public.orders%rowtype;
begin
  select * into v_order from public.orders where id = p_order_id;
  if not found then
    return false;
  end if;
  if p_event = 'requested' then
    return v_order.user_id = v_uid and v_order.status = 'under_review';
  end if;
  return public.can_review_payments() and v_order.status::text = p_event;
end;
$$;
revoke all on function private.payment_email_allowed(uuid, text) from public, anon, authenticated, service_role;

-- 3. Claim (any caller who may notify; returns only whether to send) --------------------------------
create or replace function public.claim_payment_email(p_order_id uuid, p_event text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid     uuid := auth.uid();
  v_claimed int;
  v_round   timestamptz;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if p_order_id is null or p_event is null or p_event not in ('requested', 'approved', 'rejected') then
    raise exception 'invalid_input';
  end if;
  if not private.payment_email_allowed(p_order_id, p_event) then
    raise exception 'forbidden';
  end if;

  if p_event = 'requested' then
    select max(pp.created_at) into v_round from public.payment_proofs pp where pp.order_id = p_order_id;
  else
    select o.decided_at into v_round from public.orders o where o.id = p_order_id;
  end if;

  -- A new round (resubmitted proof, new decision) starts a fresh claim. Within a round, a released
  -- claim (failed send) may be taken again, at most 3 sends per order, event and round.
  insert into private.order_emails as e (order_id, event, round_at) values (p_order_id, p_event, v_round)
  on conflict (order_id, event) do update
    set released = false,
        attempts = case when e.round_at is distinct from excluded.round_at then 1 else e.attempts + 1 end,
        round_at = excluded.round_at
    where e.round_at is distinct from excluded.round_at
       or (e.released and e.attempts < 3);
  get diagnostics v_claimed = row_count;
  return jsonb_build_object('send', v_claimed > 0);
end;
$$;
revoke execute on function public.claim_payment_email(uuid, text) from public, anon;
grant execute on function public.claim_payment_email(uuid, text) to authenticated;

-- 4. Facts (service_role only: recipient addresses never reach a client) ---------------------------
create or replace function public.get_payment_email_facts(p_order_id uuid, p_event text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_order  public.orders%rowtype;
  v_to     jsonb;
  v_name   text;
  v_title  text;
begin
  if p_order_id is null or p_event is null or p_event not in ('requested', 'approved', 'rejected') then
    raise exception 'invalid_input';
  end if;
  -- Only for a live (claimed, not released) email whose order is still in the matching state.
  if not exists (select 1 from private.order_emails e
                 where e.order_id = p_order_id and e.event = p_event and not e.released) then
    raise exception 'forbidden';
  end if;
  select * into v_order from public.orders where id = p_order_id;
  if not found
     or v_order.status::text <> (case p_event when 'requested' then 'under_review' else p_event end) then
    raise exception 'forbidden';
  end if;

  select p.full_name into v_name from public.profiles p where p.id = v_order.user_id;
  select c.title into v_title from public.courses c where c.id = v_order.course_id;

  if p_event = 'requested' then
    select coalesce(jsonb_agg(u.email order by u.email), '[]'::jsonb) into v_to
    from public.profiles p
    join auth.users u on u.id = p.id
    where p.role = 'teacher' and u.email is not null;
  else
    select coalesce(jsonb_agg(u.email), '[]'::jsonb) into v_to
    from auth.users u
    where u.id = v_order.user_id and u.email is not null;
  end if;

  return jsonb_build_object(
    'to', v_to, 'student_name', v_name, 'course_title', v_title,
    'amount_minor', v_order.amount_minor, 'currency', v_order.currency,
    'method', v_order.payment_method, 'reject_reason', v_order.reject_reason,
    'decided_at', v_order.decided_at);
end;
$$;
revoke execute on function public.get_payment_email_facts(uuid, text) from public, anon, authenticated;
grant execute on function public.get_payment_email_facts(uuid, text) to service_role;

-- 5. Release (service_role only; a failed send can be retried, the row stays to count attempts) -----
create or replace function public.release_payment_email(p_order_id uuid, p_event text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_order_id is null or p_event is null or p_event not in ('requested', 'approved', 'rejected') then
    raise exception 'invalid_input';
  end if;
  update private.order_emails set released = true
  where order_id = p_order_id and event = p_event and not released;
end;
$$;
revoke execute on function public.release_payment_email(uuid, text) from public, anon, authenticated;
grant execute on function public.release_payment_email(uuid, text) to service_role;
