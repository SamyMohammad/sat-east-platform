-- AUTH-04: a request with no x-device-id header is now refused (docs/07 §8). Flips
-- settings.device_header_required to true; private.device_allowed() reads it.
--
-- Not the supabase/templates/setting.sql "on conflict do nothing": 20261009000000_auth04_device_limit.sql
-- already inserted this row as false, so "do nothing" would leave it off. And a plain UPDATE is unsafe:
-- if the row were missing it would change nothing, and device_allowed() treats a missing row as
-- "not required", so enforcement would fail open. The upsert sets the value either way.
-- settings.updated_at is maintained by its trigger.
--
-- Rollback, in a new migration (the key is hidden from the teacher settings screen):
--   update public.settings set value = 'false'::jsonb where key = 'device_header_required';
insert into public.settings (key, value)
values ('device_header_required', 'true'::jsonb)
on conflict (key) do update set value = excluded.value;
