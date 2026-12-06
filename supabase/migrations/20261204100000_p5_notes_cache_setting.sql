-- P5: from supabase/templates/setting.sql; new tunable (CLAUDE.md rule 5).
-- Cap in MB for the notes PDF device cache (least recently used dropped first).
-- Preserve any value already configured by the teacher.
insert into public.settings (key, value)
values ('notes_cache_max_mb', '50'::jsonb)
on conflict (key) do nothing;
