-- PAY-06 / ADM-05: activation code batches for the Sales area (teacher only). From templates/rpc.sql.
-- Spec: docs/superpowers/specs/2026-12-07-pay-manual-transfer-design.md (Story 4, S4-6 .. S4-9).
-- Sections: 1 setting | 2 batch_id column | 3 private generator | 4 teacher_generate_activation_codes
--           5 teacher_list_code_batches | 6 teacher_get_code_batch.
-- Activation codes never go into audit_log: audit rows hold the batch id, count and course id only (S4-9).

-- 1. Setting (templates/setting.sql) ---------------------------------------------------------------
insert into public.settings (key, value) values ('code_batch_max', '100'::jsonb)
on conflict (key) do nothing;

-- 2. batch_id ----------------------------------------------------------------------------------------
alter table public.activation_codes add column batch_id uuid not null default gen_random_uuid();
-- Codes made by one generator call share course, note and created_at (the transaction time).
-- Materialized: the uuid must be computed once per group, whatever the join plan.
with g as materialized (
  select k.course_id, k.note, k.created_at, gen_random_uuid() as batch_id
  from (select distinct course_id, note, created_at from public.activation_codes) k
)
update public.activation_codes a set batch_id = g.batch_id
from g
where a.course_id = g.course_id and a.created_at = g.created_at and a.note is not distinct from g.note;
create index activation_codes_batch_id_idx on public.activation_codes (batch_id);

-- 3. Generator ---------------------------------------------------------------------------------------
-- Same signature and body as 20261018400000_lane1b_activation.sql; the only changes are v_batch and
-- the batch_id column in the insert. created_by stays null for SQL-editor calls.
-- SQL-editor administration only; no teacher or service-role API endpoint.
create or replace function private.generate_activation_codes(
  p_course_id uuid,
  p_count int,
  p_note text
)
returns setof text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  v_code text;
  v_byte int;
  v_created int := 0;
  v_inserted int;
  v_batch uuid := gen_random_uuid();  -- one id per call: the codes of a batch (S4-6)
begin
  -- This helper has no caller identity: only the migration owner can execute it.
  if p_course_id is null or p_count is null or p_count < 1
     or not exists (select 1 from public.courses c where c.id = p_course_id) then
    raise exception 'invalid_input';
  end if;

  while v_created < p_count loop
    v_code := '';
    while length(v_code) < 12 loop
      -- UUID v4's first byte is cryptographically random (no version/variant bits).
      -- Rejection sampling avoids modulo bias without another extension dependency.
      v_byte := get_byte(decode(replace(gen_random_uuid()::text, '-', ''), 'hex'), 0);
      if v_byte < (256 / length(v_alphabet)) * length(v_alphabet) then
        v_code := v_code || substr(v_alphabet, (v_byte % length(v_alphabet)) + 1, 1);
      end if;
    end loop;
    insert into public.activation_codes (code, course_id, created_by, note, batch_id)
    values (v_code, p_course_id, null, p_note, v_batch)
    on conflict (code) do nothing;
    get diagnostics v_inserted = row_count;
    if v_inserted = 1 then
      v_created := v_created + 1;
      return next v_code;
    end if;
  end loop;
  return;
end;
$$;
revoke execute on function private.generate_activation_codes(uuid, int, text)
  from public, anon, authenticated, service_role;

-- 4. Generate ----------------------------------------------------------------------------------------
create or replace function public.teacher_generate_activation_codes(
  p_course_id uuid,
  p_count int,
  p_note text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid   uuid := auth.uid();
  v_note  text := btrim(coalesce(p_note, ''));
  v_max   int;
  v_codes text[];
  v_batch uuid;
begin
  if v_uid is null then
    raise exception 'not_authenticated';
  end if;
  if not public.is_teacher() then
    raise exception 'forbidden';
  end if;
  v_max := private.setting_int('code_batch_max');
  if v_max is null then
    raise exception 'internal';  -- a missing setting must not remove the limit
  end if;

  if p_course_id is null or p_count is null or p_count < 1 or p_count > v_max
     or char_length(v_note) not between 1 and 120 then
    raise exception 'invalid_input';
  end if;

  -- An unknown course raises invalid_input inside the generator.
  v_codes := array(select g from private.generate_activation_codes(p_course_id, p_count, v_note) g);
  update public.activation_codes set created_by = v_uid where code = any(v_codes);
  select a.batch_id into v_batch from public.activation_codes a where a.code = v_codes[1];

  insert into public.audit_log (actor, action, entity, entity_id, diff)
  values (v_uid, 'codes.generate', 'activation_codes', v_batch,
    jsonb_build_object('count', p_count, 'course_id', p_course_id));

  return jsonb_build_object('ok', true, 'batch_id', v_batch, 'count', p_count);
end;
$$;
revoke execute on function public.teacher_generate_activation_codes(uuid, int, text) from public, anon;
grant execute on function public.teacher_generate_activation_codes(uuid, int, text) to authenticated;

-- 5. List batches ---------------------------------------------------------------------------------------
create or replace function public.teacher_list_code_batches(p_page int default 1)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_page_size int;
  v_max       int;
  v_total     bigint;
  v_rows      jsonb;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  if not public.is_teacher() then
    raise exception 'forbidden';
  end if;
  if p_page is null or p_page < 1 then
    raise exception 'invalid_input';
  end if;
  v_page_size := private.setting_int('payment_page_size');
  v_max := private.setting_int('code_batch_max');
  if v_page_size is null or v_max is null then
    raise exception 'internal';
  end if;

  select count(distinct a.batch_id) into v_total from public.activation_codes a;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'batch_id', b.batch_id, 'course_id', b.course_id, 'course_title', c.title, 'note', b.note,
      'created_at', b.created_at, 'code_count', b.code_count, 'redeemed_count', b.redeemed_count)
    order by b.created_at desc, b.batch_id), '[]'::jsonb) into v_rows
  from (
    select a.batch_id, (array_agg(a.course_id))[1] as course_id, (array_agg(a.note))[1] as note,
           min(a.created_at) as created_at, count(*) as code_count,
           count(*) filter (where a.redeemed_at is not null) as redeemed_count
    from public.activation_codes a
    group by a.batch_id
    order by min(a.created_at) desc, a.batch_id
    limit v_page_size offset ((p_page::bigint - 1) * v_page_size)
  ) b
  left join public.courses c on c.id = b.course_id;

  return jsonb_build_object('total', v_total, 'page', p_page, 'page_size', v_page_size,
    'max_count', v_max, 'rows', v_rows);
end;
$$;
revoke execute on function public.teacher_list_code_batches(int) from public, anon;
grant execute on function public.teacher_list_code_batches(int) to authenticated;

-- 6. One batch with its codes ---------------------------------------------------------------------------
create or replace function public.teacher_get_code_batch(p_batch_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_batch jsonb;
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  if not public.is_teacher() then
    raise exception 'forbidden';
  end if;
  if p_batch_id is null then
    raise exception 'invalid_input';
  end if;

  select jsonb_build_object(
    'batch_id', b.batch_id, 'course_id', b.course_id, 'course_title', c.title, 'note', b.note,
    'created_at', b.created_at, 'code_count', b.code_count, 'redeemed_count', b.redeemed_count)
  into v_batch
  from (
    select a.batch_id, (array_agg(a.course_id))[1] as course_id, (array_agg(a.note))[1] as note,
           min(a.created_at) as created_at, count(*) as code_count,
           count(*) filter (where a.redeemed_at is not null) as redeemed_count
    from public.activation_codes a
    where a.batch_id = p_batch_id
    group by a.batch_id
  ) b
  left join public.courses c on c.id = b.course_id;
  if v_batch is null then
    raise exception 'invalid_input';
  end if;

  return jsonb_build_object('batch', v_batch, 'codes', coalesce((
    select jsonb_agg(
      jsonb_build_object(
        'id', a.id, 'code', a.code, 'redeemed_at', a.redeemed_at,
        'student_name', p.full_name, 'student_email', u.email)
      order by (a.redeemed_at is null), a.redeemed_at desc, a.code)
    from public.activation_codes a
    left join public.profiles p on p.id = a.redeemed_by
    left join auth.users u on u.id = a.redeemed_by
    where a.batch_id = p_batch_id
  ), '[]'::jsonb));
end;
$$;
revoke execute on function public.teacher_get_code_batch(uuid) from public, anon;
grant execute on function public.teacher_get_code_batch(uuid) to authenticated;
