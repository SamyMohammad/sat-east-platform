-- SEC-06: capture-event log (screenshot / recording / printscreen). From templates/test.sql.
begin;
create extension if not exists pgtap with schema extensions;
select plan(14);

select tests.create_supabase_user('cap_student');
select tests.create_supabase_user('cap_teacher');
update public.profiles set role = 'teacher' where id = tests.get_supabase_uid('cap_teacher');

select ok((select c.relrowsecurity from pg_catalog.pg_class c
           join pg_catalog.pg_namespace n on n.oid = c.relnamespace
           where n.nspname = 'public' and c.relname = 'capture_events'),
          'SEC-06: capture_events has RLS enabled');
select is((select array_agg(cmd) from pg_catalog.pg_policies
           where schemaname = 'public' and tablename = 'capture_events'), array['SELECT'],
          'SEC-06: capture_events has only a select policy (teacher)');
select is(private.setting_int('capture_event_rate_limit'), 20, 'SEC-06: rate limit defaults to 20');
select is(private.setting_int('capture_event_rate_window_s'), 60, 'SEC-06: rate window defaults to 60 s');

-- Student
select tests.authenticate_as('cap_student');
select throws_ok($$ select 1 from public.capture_events $$, '42501', null,
                 'SEC-06: student cannot select capture_events directly');
select throws_ok($$ insert into public.capture_events (user_id, kind, platform)
                    values (auth.uid(), 'screenshot', 'ios') $$, '42501', null,
                 'SEC-06: student cannot insert capture_events directly');
select is((select public.log_capture_event('screenshot', 'ios', '/practice')), '{"ok":true,"logged":true}'::jsonb,
          'SEC-06: student logs a screenshot through the RPC');
select throws_ok($$ select public.log_capture_event('focus_lost', 'web', '/') $$, 'P0001', 'invalid_input',
                 'SEC-06: unknown kind is rejected');
select throws_ok($$ select public.log_capture_event('screenshot', 'desktop', '/') $$, 'P0001', 'invalid_input',
                 'SEC-06: unknown platform is rejected');
select throws_ok($$ select public.log_capture_event('screenshot', 'web', repeat('x', 201)) $$,
                 'P0001', 'invalid_input', 'SEC-06: over-long route is rejected');

-- Rate limit: the first call above used one slot of the window.
reset role;
update public.settings set value = '2' where key = 'capture_event_rate_limit';
select tests.authenticate_as('cap_student');
select lives_ok($$ select public.log_capture_event('recording', 'android', null) $$,
                'SEC-06: second call inside the window is allowed');
select throws_ok($$ select public.log_capture_event('printscreen', 'web', '/') $$, 'P0001', 'rate_limited',
                 'SEC-06: third call inside the window is rate limited');

-- Teacher: no-op, nothing written
select tests.authenticate_as('cap_teacher');
select is((select public.log_capture_event('screenshot', 'web', '/')), '{"ok":true,"logged":false}'::jsonb,
          'SEC-06: teacher call is a no-op');
reset role;
select is((select count(*)::int from public.capture_events), 2,
          'SEC-06: two student rows were written, none from the teacher call');

select * from finish();
rollback;
