-- PAY-03 / ADM-05 / ADM-08: teacher-only reads for the Sales area (prices + assistants).
-- From templates/rpc.sql. Read-only; writes stay in teacher_set_price / teacher_set_assistant.

-- Every course (drafts included) with its current EGP full price, the row teacher_set_price writes.
create or replace function public.teacher_list_prices()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  if not public.is_teacher() then
    raise exception 'forbidden';
  end if;

  return coalesce((
    select pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'course_id', c.id,
        'code', c.code,
        'title', c.title,
        'is_published', c.is_published,
        'amount_minor', p.amount_minor,
        'currency', p.currency)
      order by c.sort, c.id)
    from public.courses c
    left join lateral (
      select pr.amount_minor, pr.currency
      from public.prices pr
      where pr.course_id = c.id and pr.currency = 'EGP' and pr.kind = 'full' and pr.active
      order by pr.created_at desc, pr.id
      limit 1
    ) p on true
  ), '[]'::jsonb);
end;
$$;
revoke execute on function public.teacher_list_prices() from public, anon;
grant execute on function public.teacher_list_prices() to authenticated;

-- Accounts holding the assistant role; `since` is the latest role.assistant_set audit entry,
-- falling back to the profile creation time.
create or replace function public.teacher_list_assistants()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'not_authenticated';
  end if;
  if not public.is_teacher() then
    raise exception 'forbidden';
  end if;

  return coalesce((
    select pg_catalog.jsonb_agg(
      pg_catalog.jsonb_build_object(
        'user_id', p.id,
        'name', p.full_name,
        'email', u.email,
        'since', coalesce(
          (select pg_catalog.max(a.created_at) from public.audit_log a
           where a.action = 'role.assistant_set' and a.entity = 'profiles' and a.entity_id = p.id),
          p.created_at))
      order by p.full_name, p.id)
    from public.profiles p
    join auth.users u on u.id = p.id
    where p.role = 'assistant'
  ), '[]'::jsonb);
end;
$$;
revoke execute on function public.teacher_list_assistants() from public, anon;
grant execute on function public.teacher_list_assistants() to authenticated;
