-- SEC-13 / AUTH-04: the Windows app registers its device as platform 'windows'.
-- Only the platform check in private.register_device_for changes; everything else is copied from
-- its latest definition, 20261219110000_auth04_register_device_gate.sql (no later migration
-- redefines it). public.service_register_device only passes the value on, so it stays as it is.
-- The device limit is unchanged: the Windows app takes one of the student's places.
--
-- log_capture_event / capture_events keep web, android and ios: the Windows app reports no
-- capture attempts, so nothing sends 'windows' there.
--
-- Order: this migration must be on the server before an app that sends 'windows' is released,
-- or that app's registration fails with invalid_input.

create or replace function private.register_device_for(
  p_user_id     uuid,
  p_fingerprint text,
  p_platform    text,
  p_label       text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_device  public.devices%rowtype;
  v_known   boolean;
  v_teacher boolean;
  v_limit   int;
  v_active  int;
  v_changes int;
begin
  if p_fingerprint is null or p_fingerprint !~ '^[A-Za-z0-9_-]{16,128}$'
     or (p_platform is not null and p_platform not in ('web', 'android', 'ios', 'windows'))
     or length(p_label) > 80 then
    raise exception 'invalid_input';
  end if;

  -- One registration at a time per user, so parallel calls cannot overshoot the limit.
  select p.role = 'teacher' into v_teacher from public.profiles p where p.id = p_user_id for update;
  if not found then
    raise exception 'not_authenticated';
  end if;

  select * into v_device from public.devices d
  where d.user_id = p_user_id and d.device_fingerprint = p_fingerprint;
  -- Keep the result: later queries overwrite FOUND.
  v_known := found;

  if v_known and v_device.revoked_at is null then
    update public.devices
    set last_seen_at = now(),
        platform = coalesce(p_platform, platform),
        label = coalesce(p_label, label)
    where id = v_device.id;
    return jsonb_build_object('status', 'ok', 'device_id', v_device.id);
  end if;

  -- New, or revoked and coming back: needs a free slot (teachers are never limited).
  v_limit := private.setting_int('device_limit');
  select count(*)::int into v_active from public.devices d
  where d.user_id = p_user_id and d.revoked_at is null;

  if not v_teacher and v_active >= v_limit then
    v_changes := private.setting_int('device_changes_30d');
    return jsonb_build_object(
      'status', 'limit_reached',
      'devices', private.active_devices_json(p_user_id),
      'changes_left', greatest(v_changes - private.device_changes_used(p_user_id), 0)
    );
  end if;

  if v_known then
    update public.devices
    set revoked_at = null, last_seen_at = now(),
        platform = coalesce(p_platform, platform), label = coalesce(p_label, label)
    where id = v_device.id;
    return jsonb_build_object('status', 'ok', 'device_id', v_device.id);
  end if;

  insert into public.devices (user_id, device_fingerprint, platform, label, last_seen_at)
  values (p_user_id, p_fingerprint, p_platform, p_label, now())
  returning * into v_device;
  return jsonb_build_object('status', 'ok', 'device_id', v_device.id);
end;
$$;

-- Same as before (create or replace keeps grants; stated again so the file stands alone).
revoke execute on function private.register_device_for(uuid, text, text, text) from public, anon, authenticated;
