-- A5 / AUTH-03 / NFR-12: self-service account deletion with a grace period, and order
-- anonymisation (spec 2026-12-10-android-play-store-design.md, A5 decisions).
-- Built from supabase/templates/table.sql + rpc.sql + setting.sql.
--
-- A student asks to delete their own account (password checked here), the request waits
-- account_deletion_grace_days, and an hourly cron then deletes it. Learning data, profile and devices
-- go with auth.users (cascade). Orders stay for accounting with user_id null; the proof's sender is
-- blanked and its screenshot becomes due for the proof purge job at once. admin_delete_student uses
-- the same step, so a student with orders can now be deleted by the teacher too.
--
-- Sections: 1 orders FK | 2 settings | 3 requests table | 4 delete step | 5 student RPCs |
--           6 order guard | 7 teacher delete | 8 cron | 9 proof purge | 10 sales list.

-- 1. Orders outlive the account: user_id becomes null when the profile goes -------------------------
alter table public.orders alter column user_id drop not null;
alter table public.orders drop constraint orders_user_id_fkey;
alter table public.orders add constraint orders_user_id_fkey
  foreign key (user_id) references public.profiles (id) on delete set null;

-- 2. Settings (templates/setting.sql). Not teacher-editable: the grace period is published policy. ---
insert into public.settings (key, value) values
  ('account_deletion_grace_days', '7'::jsonb),
  ('rate_account_deletion_per_hour', '5'::jsonb),
  ('account_deletion_batch', '50'::jsonb)
on conflict (key) do nothing;

-- 3. Pending requests ---------------------------------------------------------------------------------
-- Private: only the security definer functions below read or write it. The row goes with the profile.
create table private.account_deletions (
  user_id       uuid primary key references public.profiles (id) on delete cascade,
  requested_at  timestamptz not null default now(),
  scheduled_for timestamptz not null
);
create index account_deletions_scheduled_for_idx on private.account_deletions (scheduled_for);
alter table private.account_deletions enable row level security;
revoke all on private.account_deletions from public, anon, authenticated;
create policy "account_deletions: no direct access"
  on private.account_deletions as restrictive for all
  to public using (false) with check (false);

-- 4. The delete step (self-service cron and teacher delete) -------------------------------------------
-- Refuses while an order is under review (money was sent and is not decided yet). Cancels open
-- unpaid orders, blanks proof senders and drops gateway payloads, writes one audit row with row
-- counts only, then deletes auth.users (cascade to the profile and every user_id table).
create or replace function private.delete_student_account(p_uid uuid, p_actor uuid, p_action text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_counts jsonb;
begin
  if exists (select 1 from public.orders o where o.user_id = p_uid and o.status = 'under_review') then
    raise exception 'account_has_open_payment';
  end if;

  update public.orders set status = 'cancelled'
  where user_id = p_uid and status in ('awaiting_payment', 'rejected');

  update public.payment_proofs pf set sender = ''
  from public.orders o
  where o.id = pf.order_id and o.user_id = p_uid;

  update public.orders set raw_payload = null where user_id = p_uid and raw_payload is not null;

  v_counts := pg_catalog.jsonb_build_object(
    'devices',          (select count(*) from public.devices where user_id = p_uid),
    'enrollments',      (select count(*) from public.enrollments where user_id = p_uid),
    'attempts',         (select count(*) from public.attempts where user_id = p_uid),
    'topic_progress',   (select count(*) from public.topic_progress where user_id = p_uid),
    'video_progress',   (select count(*) from public.video_progress where user_id = p_uid),
    'mock_results',     (select count(*) from public.mock_results where user_id = p_uid),
    'mistake_notebook', (select count(*) from public.mistake_notebook where user_id = p_uid),
    'skill_mastery',    (select count(*) from public.skill_mastery where user_id = p_uid),
    'ai_threads',       (select count(*) from public.ai_threads where user_id = p_uid),
    'notifications',    (select count(*) from public.notifications where user_id = p_uid),
    'orders',           (select count(*) from public.orders where user_id = p_uid));

  -- Counts only: no name, email or phone in the audit trail.
  insert into public.audit_log (actor, action, entity, entity_id, diff)
  values (p_actor, p_action, 'profiles', p_uid, v_counts);

  delete from auth.users where id = p_uid;
  return v_counts;
end;
$$;
revoke all on function private.delete_student_account(uuid, uuid, text)
  from public, anon, authenticated, service_role;

-- 5. Student RPCs -----------------------------------------------------------------------------------
-- The caller's pending deletion ({scheduled_for: null} when none) and the grace period in days.
create or replace function public.get_my_account_deletion()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  return pg_catalog.jsonb_build_object(
    'scheduled_for', (select d.scheduled_for from private.account_deletions d where d.user_id = v_uid),
    'grace_days', private.setting_int('account_deletion_grace_days'));
end;
$$;
revoke execute on function public.get_my_account_deletion() from public, anon;
grant execute on function public.get_my_account_deletion() to authenticated;

-- Schedules the caller's deletion after re-checking their password. A wrong password is returned,
-- not raised, so the rate-limit hit is kept. Asking again while scheduled returns the same date.
create or replace function public.request_account_deletion(p_password text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid      uuid := auth.uid();
  v_role     public.user_role;
  v_hash     text;
  v_existing timestamptz;
  v_when     timestamptz;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;

  select p.role into v_role from public.profiles p where p.id = v_uid;
  if v_role is distinct from 'student' then
    raise exception 'forbidden';
  end if;

  if coalesce(p_password, '') = '' then
    raise exception 'invalid_input';
  end if;

  perform private.hit_rate_limit('account_deletion:' || v_uid,
    private.setting_int('rate_account_deletion_per_hour'), 3600);

  select u.encrypted_password into v_hash from auth.users u where u.id = v_uid;
  if coalesce(v_hash, '') = '' or extensions.crypt(p_password, v_hash) <> v_hash then
    return pg_catalog.jsonb_build_object('ok', false, 'error', 'wrong_password');
  end if;

  select d.scheduled_for into v_existing from private.account_deletions d where d.user_id = v_uid;
  if v_existing is not null then
    return pg_catalog.jsonb_build_object('ok', true, 'scheduled_for', v_existing);
  end if;

  if exists (select 1 from public.orders o where o.user_id = v_uid and o.status = 'under_review') then
    return pg_catalog.jsonb_build_object('ok', false, 'error', 'account_has_open_payment');
  end if;

  -- Unpaid requests can't be paid any more once the account is going.
  update public.orders set status = 'cancelled'
  where user_id = v_uid and status in ('awaiting_payment', 'rejected');

  v_when := pg_catalog.now()
    + pg_catalog.make_interval(days => private.setting_int('account_deletion_grace_days'));
  insert into private.account_deletions (user_id, scheduled_for) values (v_uid, v_when);

  insert into public.audit_log (actor, action, entity, entity_id, diff)
  values (v_uid, 'account_deletion_requested', 'profiles', v_uid,
          pg_catalog.jsonb_build_object('scheduled_for', v_when));

  return pg_catalog.jsonb_build_object('ok', true, 'scheduled_for', v_when);
end;
$$;
revoke execute on function public.request_account_deletion(text) from public, anon;
grant execute on function public.request_account_deletion(text) to authenticated;

-- Cancels the caller's pending deletion. No password: cancelling keeps the account.
create or replace function public.cancel_account_deletion()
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
  delete from private.account_deletions where user_id = v_uid;
  if found then
    insert into public.audit_log (actor, action, entity, entity_id, diff)
    values (v_uid, 'account_deletion_cancelled', 'profiles', v_uid, '{}'::jsonb);
  end if;
  return pg_catalog.jsonb_build_object('ok', true);
end;
$$;
revoke execute on function public.cancel_account_deletion() from public, anon;
grant execute on function public.cancel_account_deletion() to authenticated;

-- 6. No new or paid orders while a deletion is pending ------------------------------------------------
-- One guard for create_order (insert, or reopening an old row) and submit_payment_proof (status to
-- under_review), so neither function is redefined here.
create or replace function private.orders_block_pending_deletion()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.user_id is not null
     and new.status in ('awaiting_payment', 'under_review')
     and (tg_op = 'INSERT' or old.status is distinct from new.status)
     and exists (select 1 from private.account_deletions d where d.user_id = new.user_id) then
    raise exception 'deletion_scheduled';
  end if;
  return new;
end;
$$;
revoke all on function private.orders_block_pending_deletion() from public, anon, authenticated, service_role;

create trigger orders_block_pending_deletion
  before insert or update of status on public.orders
  for each row execute function private.orders_block_pending_deletion();

-- 7. Teacher delete: same step, no grace; orders no longer block it -----------------------------------
create or replace function public.admin_delete_student(p_email text)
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
  v_counts jsonb;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;

  if not public.is_teacher() then
    raise exception 'forbidden';
  end if;

  if v_email = '' then
    raise exception 'invalid_input';
  end if;

  perform private.hit_rate_limit(
    'admin_delete_student:' || v_uid,
    private.setting_int('rate_delete_student_per_hour'), 3600);

  select u.id, p.role into v_target, v_role
  from auth.users u
  join public.profiles p on p.id = u.id
  where pg_catalog.lower(pg_catalog.btrim(u.email)) = v_email;

  if v_target is null then
    raise exception 'student_not_found';
  end if;

  -- Teachers, assistants and parents are never deleted here; this also covers the caller.
  if v_role <> 'student' or v_target = v_uid then
    raise exception 'forbidden';
  end if;

  v_counts := private.delete_student_account(v_target, v_uid, 'student_deleted');

  return pg_catalog.jsonb_build_object(
    'ok', true, 'deleted_user_id', v_target, 'counts', v_counts);
end;
$$;
revoke execute on function public.admin_delete_student(text) from public, anon;
grant execute on function public.admin_delete_student(text) to authenticated;

-- 8. Cron (hourly): delete accounts whose grace period is over -------------------------------------------------
-- Each account runs in its own sub-transaction, so one failure (an order that went under review
-- anyway) leaves that request for the next run and doesn't stop the rest. Returns the count deleted.
create or replace function private.run_account_deletions()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row  record;
  v_done int := 0;
begin
  for v_row in
    select d.user_id from private.account_deletions d
    where d.scheduled_for <= pg_catalog.now()
    order by d.scheduled_for, d.user_id
    limit private.setting_int('account_deletion_batch')
  loop
    begin
      perform private.delete_student_account(v_row.user_id, null, 'account_self_deleted');
      v_done := v_done + 1;
    exception when others then
      raise warning 'account deletion postponed: %', sqlerrm;
    end;
  end loop;
  return v_done;
end;
$$;
revoke all on function private.run_account_deletions() from public, anon, authenticated, service_role;

-- Hourly, so an account goes within the hour after scheduled_for, on the date the student was shown.
-- Its screenshots go at the next purge-payment-proofs run (daily 03:30).
select cron.schedule('account-deletions', '5 * * * *', 'select private.run_account_deletions()');

-- 9. Proof purge: screenshots of an anonymised order are due at once ---------------------------------
-- Same as 20261216100000_pay02_proof_purge.sql §4 plus the `o.user_id is null` branch.
create or replace function private.due_proof_objects(p_limit int)
returns setof text
language sql
stable
security definer
set search_path = ''
as $$
  select so.name
  from storage.objects so
  left join public.orders o
    on o.id = case when pg_catalog.split_part(so.name, '/', 2)
                        ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                   then pg_catalog.split_part(so.name, '/', 2)::uuid end
  where so.bucket_id = 'payment-proofs'
    and ((o.id is not null and o.user_id is null)
         or case
              when o.id is null then so.created_at
              when o.status in ('approved', 'refunded', 'expired')
                then coalesce(o.refunded_at, o.decided_at, o.expires_at, o.created_at)
            end + pg_catalog.make_interval(days => private.setting_int('proof_retention_days'))
            <= pg_catalog.now())
  order by so.created_at, so.name
  limit greatest(p_limit, 0);
$$;
revoke all on function private.due_proof_objects(int) from public, anon, authenticated, service_role;

-- 10. Sales list keeps anonymised orders (student fields null) ----------------------------------------
-- Same as 20261207100200_pay02_order_rpcs.sql with a left join on profiles.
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
    left join public.profiles p on p.id = o.user_id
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
