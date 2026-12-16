-- PAY-02 / story 5 PR (c): delete proof screenshots `proof_retention_days` after the decision
-- (spec D5, S5-4). Built from supabase/templates/rpc.sql + setting.sql.
--
-- Storage objects can't be deleted with SQL: storage.protect_delete() blocks it, and a SQL delete
-- would orphan the file in the bucket. So pg_cron finds due screenshots and asks the `api` Edge
-- Function (POST /api/cron/purge-proofs, shared secret) to remove them through the Storage API;
-- the function then marks the proof rows. The project URL and the secret live only in Vault:
-- `project_url` and `cron_secret` (docs/setup/prod.md §4). The function checks the secret it
-- receives against Vault through service_cron_secret_ok, so no copy exists outside the database.
-- Without the Vault secrets the job does nothing.
--
-- Sections: 1 pg_net | 2 proof column | 3 setting | 4 due helper | 5 service RPCs | 6 cron.

-- 1. pg_net (HTTP from Postgres; Supabase installs it into its own `net` schema) -----------------
create extension if not exists pg_net with schema extensions;

-- 2. Proof rows keep their path as history; screenshot_purged_at says the file is gone ---------------
alter table public.payment_proofs add column screenshot_purged_at timestamptz;

-- 3. Settings (templates/setting.sql). Batch per run; not teacher-editable. ---------------------------
insert into public.settings (key, value) values
  ('proof_purge_batch', '200'::jsonb)
on conflict (key) do nothing;

-- 4. Due screenshots --------------------------------------------------------------------------------
-- An object is due when its order (name {user_id}/{order_id}/{file}) reached a final state and the
-- decision is proof_retention_days old: approved (decided_at), refunded (refunded_at), expired (the
-- rejection, else the payment deadline). An object whose order is gone (account deleted) is due
-- proof_retention_days after its upload. Rejected and open orders keep their screenshots. Covers
-- the replaced screenshots of a resubmission, which no proof row points at any more.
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
    and case
          when o.id is null then so.created_at
          when o.status in ('approved', 'refunded', 'expired')
            then coalesce(o.refunded_at, o.decided_at, o.expires_at, o.created_at)
        end + pg_catalog.make_interval(days => private.setting_int('proof_retention_days'))
        <= pg_catalog.now()
  order by so.created_at, so.name
  limit greatest(p_limit, 0);
$$;
revoke all on function private.due_proof_objects(int) from public, anon, authenticated, service_role;

-- Mark proof rows whose screenshot is no longer in the bucket (deleted by the Storage API).
create or replace function private.mark_purged_proofs()
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_marked int;
begin
  update public.payment_proofs pf set screenshot_purged_at = pg_catalog.now()
  where pf.screenshot_purged_at is null
    and not exists (select 1 from storage.objects so
                    where so.bucket_id = 'payment-proofs' and so.name = pf.screenshot_path);
  get diagnostics v_marked = row_count;
  return v_marked;
end;
$$;
revoke all on function private.mark_purged_proofs() from public, anon, authenticated, service_role;

-- 5. Service RPCs (the `api` Edge Function with the service role; never users) ------------------------
create or replace function public.service_due_payment_proofs()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(pg_catalog.jsonb_agg(d.name), '[]'::jsonb)
  from private.due_proof_objects(private.setting_int('proof_purge_batch')) as d(name);
$$;
revoke execute on function public.service_due_payment_proofs() from public, anon, authenticated;
grant execute on function public.service_due_payment_proofs() to service_role;

create or replace function public.service_mark_purged_proofs()
returns jsonb
language sql
security definer
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object('ok', true, 'marked', private.mark_purged_proofs());
$$;
revoke execute on function public.service_mark_purged_proofs() from public, anon, authenticated;
grant execute on function public.service_mark_purged_proofs() to service_role;

-- The `api` function's check of the x-cron-secret header. Hashing first keeps the comparison from
-- depending on where the values differ. False when the secret is not set.
create or replace function public.service_cron_secret_ok(p_secret text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(p_secret, '') <> ''
     and exists (select 1 from vault.decrypted_secrets ds
                 where ds.name = 'cron_secret' and coalesce(ds.decrypted_secret, '') <> ''
                   and extensions.digest(ds.decrypted_secret, 'sha256') = extensions.digest(p_secret, 'sha256'));
$$;
revoke execute on function public.service_cron_secret_ok(text) from public, anon, authenticated;
grant execute on function public.service_cron_secret_ok(text) to service_role;

-- 6. Cron (pattern 20261207100200_pay02_order_rpcs.sql §4) -------------------------------------------
-- Marks rows a previous run deleted but could not mark, then asks the Edge Function to delete the
-- next batch when one is due. Returns the pg_net request id, or null when nothing was sent.
create or replace function private.request_proof_purge()
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_url    text;
  v_secret text;
begin
  perform private.mark_purged_proofs();
  if not exists (select 1 from private.due_proof_objects(1)) then
    return null;
  end if;
  select ds.decrypted_secret into v_url from vault.decrypted_secrets ds where ds.name = 'project_url';
  select ds.decrypted_secret into v_secret from vault.decrypted_secrets ds where ds.name = 'cron_secret';
  if coalesce(v_url, '') = '' or coalesce(v_secret, '') = '' then
    raise warning 'proof purge skipped: vault secrets project_url / cron_secret are not set';
    return null;
  end if;
  return net.http_post(
    url := pg_catalog.rtrim(v_url, '/') || '/functions/v1/api/cron/purge-proofs',
    body := '{}'::jsonb,
    headers := pg_catalog.jsonb_build_object('content-type', 'application/json', 'x-cron-secret', v_secret),
    timeout_milliseconds := 30000
  );
end;
$$;
revoke all on function private.request_proof_purge() from public, anon, authenticated, service_role;

select cron.schedule('purge-payment-proofs', '30 3 * * *', 'select private.request_proof_purge()');
