-- Runs last (file name sorts after every other test) and is NOT rolled back, like
-- 000_setup_test_helpers.test.sql, which commits device_header_required = false so the other test
-- files keep their no-header premise. This puts the migrated value back, so a second local
-- db-test run (000 asserts the migrated value) and any later CI step see the real setting.
create extension if not exists pgtap with schema extensions;
select plan(1);
update public.settings set value = 'true'::jsonb where key = 'device_header_required';
select is((select value from public.settings where key = 'device_header_required'), 'true'::jsonb,
          'AUTH-04: device_header_required is back to true after the suite');
select * from finish();
