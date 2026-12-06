-- L-3 (P5 notes cache): from supabase/templates/test.sql. All fixtures roll back.
begin;
create extension if not exists pgtap with schema extensions;
select plan(2);

select is(
  (select value from public.settings where key = 'notes_cache_max_mb'),
  '50'::jsonb,
  'L-3: notes_cache_max_mb seeded as 50'
);

select tests.create_supabase_user('notes_cache_student');
select tests.authenticate_as('notes_cache_student');
select is(
  (select value from public.settings where key = 'notes_cache_max_mb'),
  '50'::jsonb,
  'L-3: authenticated can read notes_cache_max_mb'
);
select tests.clear_authentication();
reset role;

select * from finish();
rollback;
