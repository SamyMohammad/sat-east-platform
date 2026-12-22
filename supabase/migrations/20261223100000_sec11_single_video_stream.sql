-- SEC-11: one video at a time per account (spec 2026-12-22-single-video-stream-design.md).
-- Built from supabase/templates/table.sql, rpc.sql and setting.sql. Behaviour: the newest grant
-- takes the stream ("last device wins"); the older player is refused at its next heartbeat or key
-- request with playback_superseded. Teachers (staff preview) are exempt.
--
-- Bodies below are copies of their latest versions with the stream logic added:
--   public.video_playback_grant  <- 20261218110000_crs_staff_preview.sql
--   public.save_video_progress   <- 20261218110000_crs_staff_preview.sql
-- Changing a signature leaves the old function behind, so both old signatures are dropped first and
-- PostgREST never sees two overloads. Grants are restored exactly as before.
--
-- Sections: 1 setting | 2 tables | 3 video_playback_grant | 4 save_video_progress | 5 service check.

-- 1. Setting (templates/setting.sql). Not teacher-editable. ---------------------------------------
-- A stream counts as "recently active" for the switch log when it was seen within this many seconds.
insert into public.settings (key, value)
values ('video_stream_active_s', '45'::jsonb)
on conflict (key) do nothing;

-- 2. Tables (private: only the functions below read or write them) ------------------------------
-- One row per student: the newest grant replaces the old one atomically (upsert on the primary key).
create table private.video_streams (
  user_id      uuid primary key references public.profiles (id) on delete cascade,
  session_id   uuid not null,
  asset_id     uuid not null references public.topic_assets (id) on delete cascade,
  device_id    uuid references public.devices (id) on delete set null,
  started_at   timestamptz not null default now(),
  last_seen_at timestamptz not null default now()
);
create index video_streams_asset_id_idx on private.video_streams (asset_id);
create index video_streams_device_id_idx on private.video_streams (device_id);
alter table private.video_streams enable row level security;
revoke all on private.video_streams from public, anon, authenticated, service_role;
create policy "video_streams: no direct access"
  on private.video_streams as restrictive for all
  to public using (false) with check (false);

-- Switch log: a different registered device took a stream that was still live. The teacher view
-- belongs to SEC-09 (H4).
create table private.video_stream_switches (
  id             bigint generated always as identity primary key,
  user_id        uuid not null references public.profiles (id) on delete cascade,
  from_device_id uuid references public.devices (id) on delete set null,
  to_device_id   uuid references public.devices (id) on delete set null,
  created_at     timestamptz not null default now()
);
create index video_stream_switches_user_id_idx on private.video_stream_switches (user_id);
create index video_stream_switches_from_device_id_idx on private.video_stream_switches (from_device_id);
create index video_stream_switches_to_device_id_idx on private.video_stream_switches (to_device_id);
alter table private.video_stream_switches enable row level security;
revoke all on private.video_stream_switches from public, anon, authenticated, service_role;
create policy "video_stream_switches: no direct access"
  on private.video_stream_switches as restrictive for all
  to public using (false) with check (false);

-- 3. video_playback_grant -------------------------------------------------------------------------
-- p_session_id null: take the stream over (new random session). A value: renew, allowed only while
-- it is still the current session for this user and asset, else {ok:false,error:'playback_superseded'}
-- (returned, not raised, like rate_limited; a failed renew changes nothing).
drop function public.video_playback_grant(uuid);

create function public.video_playback_grant(p_asset_id uuid, p_session_id uuid default null)
returns jsonb language plpgsql security definer set search_path='' as $fn$
declare
 v_uid uuid := auth.uid();
 v_asset public.topic_assets%rowtype;
 v_limit int;
 v_count int;
 v_active int;
 v_resume int;
 v_name text;
 v_key text;
 v_header text;
 v_device uuid;
 v_old private.video_streams%rowtype;
 v_session uuid;
begin
 if v_uid is null then raise exception 'not_authenticated'; end if;
 select a.* into v_asset from public.topic_assets a where a.id=p_asset_id and a.kind='video' and a.ready;
 if not found then raise exception 'forbidden'; end if;
 -- Staff preview: teachers may play any ready video (the rate limit and watermark still apply).
 if not public.is_teacher() then
  if not public.has_access_topic(v_asset.topic_id) then raise exception 'forbidden'; end if;
  perform private.practice_access(v_uid,v_asset.topic_id);
 end if;
 if not private.device_allowed() then raise exception 'device_revoked'; end if;
 if v_asset.provider is distinct from 'r2_hls' then raise exception 'forbidden'; end if;
 v_limit := private.setting_int('rate_video_otp_per_min');
 if v_limit is null or v_limit<0 then raise exception 'invalid_input'; end if;
 v_active := private.setting_int('video_stream_active_s');
 if v_active is null or v_active<=0 then raise exception 'invalid_input'; end if;
 v_key := 'video_playback_grant:'||v_uid;
 -- Count without raising so denied calls retain the increment (C-6 pattern). The rate limit runs
 -- before any stream write, so a limited grant never takes or renews the stream.
 perform private.hit_rate_limit(v_key,null,60);
 select r.count into v_count from private.rate_limits r where r.key=v_key
  and r.window_start=pg_catalog.to_timestamp(pg_catalog.floor(extract(epoch from pg_catalog.now())/60)*60);
 if v_count>v_limit then return pg_catalog.jsonb_build_object('ok',false,'error','rate_limited'); end if;

 -- Teachers are exempt: no stream row, session_id null.
 if not public.is_teacher() then
  if p_session_id is not null then
   -- Renew: lock the row; valid only for the current session of this user and asset.
   select s.* into v_old from private.video_streams s where s.user_id=v_uid for update;
   if not found or v_old.session_id<>p_session_id or v_old.asset_id<>p_asset_id then
    return pg_catalog.jsonb_build_object('ok',false,'error','playback_superseded');
   end if;
   update private.video_streams set last_seen_at=pg_catalog.now() where user_id=v_uid;
   v_session := p_session_id;
  else
   -- Takeover. The device is the caller's own active device named by x-device-id, else null.
   v_header := nullif(pg_catalog.current_setting('request.headers',true),'')::json->>'x-device-id';
   if v_header is not null then
    select d.id into v_device from public.devices d
    where d.user_id=v_uid and d.device_fingerprint=v_header and d.revoked_at is null;
   end if;
   select s.* into v_old from private.video_streams s where s.user_id=v_uid for update;
   v_session := pg_catalog.gen_random_uuid();
   -- Upsert on the primary key keeps concurrent takeovers safe: the last commit wins.
   insert into private.video_streams as s(user_id,session_id,asset_id,device_id,started_at,last_seen_at)
   values(v_uid,v_session,p_asset_id,v_device,pg_catalog.now(),pg_catalog.now())
   on conflict(user_id) do update set session_id=excluded.session_id,asset_id=excluded.asset_id,
    device_id=excluded.device_id,started_at=excluded.started_at,last_seen_at=excluded.last_seen_at;
   -- Logged only when a different registered device took a stream that was seen recently.
   if v_old.user_id is not null and v_old.device_id is not null and v_device is not null
    and v_old.device_id<>v_device
    and v_old.last_seen_at>=pg_catalog.now()-pg_catalog.make_interval(secs=>v_active) then
    insert into private.video_stream_switches(user_id,from_device_id,to_device_id)
    values(v_uid,v_old.device_id,v_device);
   end if;
  end if;
 end if;

 select p.last_position_s into v_resume from public.video_progress p where p.user_id=v_uid and p.asset_id=p_asset_id;
 select p.full_name into v_name from public.profiles p where p.id=v_uid;
 return pg_catalog.jsonb_build_object('ok',true,'provider','r2_hls','asset_id',p_asset_id,'user_id',v_uid,
  'session_id',v_session,
  'watermark',pg_catalog.jsonb_build_object('name',v_name,
   'short_id',pg_catalog.upper(pg_catalog.left(pg_catalog.replace(v_uid::text,'-',''),6))),
  'key_ttl_s',private.setting_int('video_key_ttl_s'),
  'playlist_ttl_s',private.setting_int('video_playlist_ttl_s'),'resume_s',coalesce(v_resume,0));
end;
$fn$;
revoke execute on function public.video_playback_grant(uuid,uuid) from public,anon;
grant execute on function public.video_playback_grant(uuid,uuid) to authenticated;

-- 4. save_video_progress --------------------------------------------------------------------------
-- p_session_id null stays allowed (old builds). A value must be the current session for this user
-- and asset, checked and locked before any progress is written; otherwise playback_superseded.
drop function public.save_video_progress(uuid,int,int,int);

create function public.save_video_progress(p_asset_id uuid,p_from_s int,p_to_s int,p_position_s int,
 p_session_id uuid default null)
returns jsonb language plpgsql security definer set search_path='' as $fn$
declare
 v_uid uuid := auth.uid();
 v_asset public.topic_assets%rowtype;
 v_stream private.video_streams%rowtype;
 v_from int;
 v_to int;
 v_ranges int4range[];
 v_merged int4range[];
 v_covered bigint;
 v_pct int;
 v_interval int;
begin
 if v_uid is null then raise exception 'not_authenticated'; end if;
 -- Staff preview records no progress.
 if public.is_teacher() then return pg_catalog.jsonb_build_object('pct',0,'done',false); end if;
 select a.* into v_asset from public.topic_assets a where a.id=p_asset_id and a.kind='video' and a.ready for share;
 if not found then raise exception 'forbidden'; end if;
 if not public.has_access_topic(v_asset.topic_id) then raise exception 'forbidden'; end if;
 perform private.practice_access(v_uid,v_asset.topic_id);
 if not private.device_allowed() then raise exception 'device_revoked'; end if;
 if p_session_id is not null then
  select s.* into v_stream from private.video_streams s where s.user_id=v_uid for update;
  if not found or v_stream.session_id<>p_session_id or v_stream.asset_id<>p_asset_id then
   raise exception 'playback_superseded';
  end if;
  update private.video_streams set last_seen_at=pg_catalog.now() where user_id=v_uid;
 end if;
 v_interval := private.setting_int('video_progress_interval_s');
 if p_from_s is null or p_to_s is null or p_position_s is null or v_asset.duration_s is null
  or v_asset.duration_s<=0 or v_interval is null or v_interval<=0
  or p_to_s<p_from_s or p_to_s::bigint-p_from_s::bigint>2::bigint*v_interval+5 then
  raise exception 'invalid_input';
 end if;
 v_from := greatest(0,least(p_from_s,v_asset.duration_s));
 v_to := greatest(0,least(p_to_s,v_asset.duration_s));
 -- The unique row plus row lock prevents concurrent heartbeats losing coverage.
 insert into public.video_progress(user_id,asset_id) values(v_uid,p_asset_id) on conflict(user_id,asset_id) do nothing;
 select p.watched_ranges into v_ranges from public.video_progress p
 where p.user_id=v_uid and p.asset_id=p_asset_id for update;
 select coalesce(pg_catalog.array_agg(r order by pg_catalog.lower(r)),'{}'::int4range[]),
  coalesce(sum(pg_catalog.upper(r)::bigint-pg_catalog.lower(r)),0)
 into v_merged,v_covered
 from pg_catalog.unnest((select pg_catalog.range_agg(x.r)
  from pg_catalog.unnest(v_ranges||array[pg_catalog.int4range(v_from,v_to,'[)')]) x(r))) r;
 v_pct := least(100,(v_covered*100/v_asset.duration_s)::int);
 update public.video_progress set watched_ranges=v_merged,pct=v_pct,
  last_position_s=greatest(0,least(p_position_s,v_asset.duration_s)),updated_at=pg_catalog.now()
 where user_id=v_uid and asset_id=p_asset_id;
 return pg_catalog.jsonb_build_object('pct',v_pct,'done',v_pct>=private.setting_int('video_done_pct'));
end;
$fn$;
revoke execute on function public.save_video_progress(uuid,int,int,int,uuid) from public,anon;
grant execute on function public.save_video_progress(uuid,int,int,int,uuid) to authenticated;

-- 5. Service check ---------------------------------------------------------------------------------
-- The api Edge Function calls this with the service role on every key and playlist request.
-- service_video_key stays unchanged. exists() never returns null, so a missing row is false.
create function public.service_video_stream_current(p_user_id uuid, p_asset_id uuid, p_session_id uuid)
returns boolean
language sql stable security definer set search_path='' as $fn$
 select exists (
  select 1 from private.video_streams s
  where s.user_id=p_user_id and s.session_id=p_session_id and s.asset_id=p_asset_id);
$fn$;
revoke all on function public.service_video_stream_current(uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.service_video_stream_current(uuid,uuid,uuid) to service_role;
