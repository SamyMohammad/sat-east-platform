-- SEC-12: students receive notes PDFs only through the `notes` Edge Function, stamped with their
-- name and short id (spec 2026-12-22-stamped-notes-design.md). This migration adds the two RPCs the
-- function and the app call and the per-minute limit. Built from supabase/templates/rpc.sql and
-- setting.sql. Nothing changes for students yet: the Storage policy "notes: read accessible object"
-- stays until the client switches (next PR).
--
-- Sections: 1 setting | 2 notes_file_grant | 3 notes_access.
--
-- Rollback, in a new migration:
--   drop function public.notes_file_grant(uuid);
--   drop function public.notes_access(uuid);
--   delete from public.settings where key = 'rate_notes_file_per_min';

-- 1. Setting (templates/setting.sql). Not teacher-editable (hidden, like the other rate_* keys). ---
insert into public.settings (key, value)
values ('rate_notes_file_per_min', '20'::jsonb)
on conflict (key) do nothing;

-- 2. notes_file_grant -----------------------------------------------------------------------------
-- Called by the Edge Function as the caller (auth.uid() and the x-device-id header apply).
-- Returns {ok:true, path, stamp, name, short_id}: stamp is true for students and false for teachers,
-- who get the original file (staff preview, like video). A limited call returns
-- {ok:false,error:'rate_limited'} instead of raising, because a raised error rolls back the
-- counter write too (the video_playback_grant / C-6 pattern).
-- Order for a student: asset exists and is notes, device, rate limit, then readable (forbidden).
-- An unready or locked asset is forbidden either way, so the answer says no more than for a
-- topic the student cannot open. As in video_playback_grant, the device and rate checks apply to
-- teachers too. private.notes_object_readable is itself security definer and reads auth.uid().
create function public.notes_file_grant(p_asset_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $fn$
declare
  v_uid     uuid := auth.uid();
  v_asset   public.topic_assets%rowtype;
  v_teacher boolean;
  v_limit   int;
  v_count   int;
  v_key     text;
  v_name    text;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if p_asset_id is null then
    raise exception 'invalid_input';
  end if;

  select a.* into v_asset
  from public.topic_assets a
  where a.id = p_asset_id and a.kind = 'notes';
  if not found or v_asset.storage_path is null then
    raise exception 'invalid_input';
  end if;

  if not private.device_allowed() then
    raise exception 'device_revoked';
  end if;

  -- Tunables come from settings (CLAUDE.md rule 5).
  v_limit := private.setting_int('rate_notes_file_per_min');
  if v_limit is null or v_limit < 0 then
    raise exception 'invalid_input';
  end if;
  v_key := 'notes_file_grant:' || v_uid;
  -- Count without raising so a denied call keeps its increment, then compare here.
  perform private.hit_rate_limit(v_key, null, 60);
  select r.count into v_count from private.rate_limits r
  where r.key = v_key
    and r.window_start = pg_catalog.to_timestamp(
      pg_catalog.floor(extract(epoch from pg_catalog.now()) / 60) * 60);
  if v_count > v_limit then
    return pg_catalog.jsonb_build_object('ok', false, 'error', 'rate_limited');
  end if;

  v_teacher := public.is_teacher();
  if not v_teacher and not private.notes_object_readable(v_asset.storage_path) then
    raise exception 'forbidden';
  end if;

  select p.full_name into v_name from public.profiles p where p.id = v_uid;
  return pg_catalog.jsonb_build_object(
    'ok', true,
    'path', v_asset.storage_path,
    'stamp', not v_teacher,
    'name', v_name,
    'short_id', pg_catalog.upper(pg_catalog.left(pg_catalog.replace(v_uid::text, '-', ''), 6)));
end;
$fn$;

revoke execute on function public.notes_file_grant(uuid) from public, anon;
grant execute on function public.notes_file_grant(uuid) to authenticated;

-- 3. notes_access ---------------------------------------------------------------------------------
-- True when notes_file_grant would pass the access rules for this asset right now; no rate limit,
-- no writes. The app calls it before opening a cached copy. Anything else is false (not an error):
-- no sign-in, null or unknown asset, not a notes asset, unready, locked, expired, or a device that
-- is not allowed. The device is checked explicitly because a free-preview topic skips has_access.
create function public.notes_access(p_asset_id uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $fn$
declare
  v_uid  uuid := auth.uid();
  v_path text;
begin
  if v_uid is null or p_asset_id is null then
    return false;
  end if;
  select a.storage_path into v_path
  from public.topic_assets a
  where a.id = p_asset_id and a.kind = 'notes';
  if v_path is null then
    return false;
  end if;
  if not private.device_allowed() then
    return false;
  end if;
  if public.is_teacher() then
    return true;
  end if;
  return private.notes_object_readable(v_path);
end;
$fn$;

revoke execute on function public.notes_access(uuid) from public, anon;
grant execute on function public.notes_access(uuid) to authenticated;
