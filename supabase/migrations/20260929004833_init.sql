-- Server clock, used by clients to estimate their offset (ClockSync) and as a
-- lightweight connectivity check (also before login, so anon can call it).
create or replace function public.server_now()
returns timestamptz
language sql
stable
as $$
  select now();
$$;

revoke execute on function public.server_now() from public;
grant execute on function public.server_now() to anon, authenticated;
