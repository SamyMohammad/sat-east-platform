-- AUTH-04 (docs/07 §8): device registration goes through the register-device Edge Function only.
-- The EF checks App Check, then calls service_register_device with the verified user id
-- (service_role). public.register_device was callable by any signed-in user, which let a client
-- skip the EF (and App Check); it is dropped. The logic is copied from
-- 20261009000000_auth04_device_limit.sql, with auth.uid() replaced by p_user_id and
-- public.is_teacher() by a role lookup on that user.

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
     or (p_platform is not null and p_platform not in ('web', 'android', 'ios'))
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

revoke execute on function private.register_device_for(uuid, text, text, text) from public, anon, authenticated;

-- Called only by the api Edge Function (service_role) with the user id from the verified JWT.
create or replace function public.service_register_device(
  p_user_id     uuid,
  p_fingerprint text,
  p_platform    text default null,
  p_label       text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_user_id is null then
    raise exception 'not_authenticated';
  end if;
  return private.register_device_for(p_user_id, p_fingerprint, p_platform, p_label);
end;
$$;

revoke execute on function public.service_register_device(uuid, text, text, text) from public, anon, authenticated;
grant execute on function public.service_register_device(uuid, text, text, text) to service_role;

drop function public.register_device(text, text, text);
