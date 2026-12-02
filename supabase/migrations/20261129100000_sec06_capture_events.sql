-- SEC-06: capture-event log. Mobile (screenshot / screen recording) and web (PrintScreen) clients
-- report capture attempts by students; no penalty in beta, teacher view comes later.
-- From templates/table.sql + rpc.sql + setting.sql.

create table public.capture_events (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references public.profiles (id) on delete cascade,
  kind       text not null check (kind in ('screenshot', 'recording', 'printscreen')),
  platform   text not null check (platform in ('android', 'ios', 'web')),
  route      text check (char_length(route) <= 200),
  created_at timestamptz not null default now()
);

alter table public.capture_events enable row level security;

-- No grant to authenticated/anon: students write through log_capture_event only (CLAUDE.md rule 2) and
-- the teacher read is a later story (Supabase Studio meanwhile; that story adds `grant select`).
grant select, insert, update, delete on public.capture_events to service_role;

-- docs/16 Layer 4 requires a policy on every public table. Teacher-only; inert until the grant above exists.
create policy "capture_events: teacher selects all"
  on public.capture_events for select
  to authenticated
  using ((select public.is_teacher()));

create index capture_events_user_id_created_at_idx on public.capture_events (user_id, created_at desc);

-- Tunables (rule 5): per-user quota for log_capture_event.
insert into public.settings (key, value) values
  ('capture_event_rate_limit', '20'::jsonb),
  ('capture_event_rate_window_s', '60'::jsonb)
on conflict (key) do nothing;

create or replace function public.log_capture_event(p_kind text, p_platform text, p_route text)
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

  -- Only students are protected; teachers call this by mistake at worst, so it is a no-op.
  if public.is_teacher() then
    return jsonb_build_object('ok', true, 'logged', false);
  end if;

  if p_kind is null or p_kind not in ('screenshot', 'recording', 'printscreen')
     or p_platform is null or p_platform not in ('android', 'ios', 'web')
     or char_length(p_route) > 200 then
    raise exception 'invalid_input';
  end if;

  perform private.hit_rate_limit(
    'log_capture_event:' || v_uid,
    private.setting_int('capture_event_rate_limit'),
    private.setting_int('capture_event_rate_window_s'));

  insert into public.capture_events (user_id, kind, platform, route)
  values (v_uid, p_kind, p_platform, p_route);

  return jsonb_build_object('ok', true, 'logged', true);
end;
$$;

revoke execute on function public.log_capture_event(text, text, text) from public, anon;
grant execute on function public.log_capture_event(text, text, text) to authenticated;
