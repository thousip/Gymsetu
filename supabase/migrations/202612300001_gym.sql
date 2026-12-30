-- Development-only owner workspace. No trainer or platform-admin access.
create table public.gyms (
 owner_id uuid primary key references auth.users(id) on delete cascade,
 version integer not null default 1,
 payload jsonb not null check(jsonb_typeof(payload)='object'),
 updated_at timestamptz not null default now()
);
alter table public.gyms enable row level security;
revoke all on public.gyms from anon, authenticated;
grant select on public.gyms to authenticated;
create policy own_workspace on public.gyms for select to authenticated using ((select auth.uid())=owner_id);

create function public.save_gym(expected integer,payload jsonb) returns integer
language plpgsql security definer set search_path='' as $$
declare next_version integer;
begin
 if auth.uid() is null then raise exception 'Sign in required'; end if;
 if expected=0 then
  insert into public.gyms(owner_id,payload) values(auth.uid(),$2)
  on conflict(owner_id) do nothing returning version into next_version;
 else
  update public.gyms g set payload=$2,version=g.version+1,updated_at=now()
  where g.owner_id=auth.uid() and g.version=expected returning g.version into next_version;
 end if;
 return coalesce(next_version,-1);
end;
$$;
revoke all on function public.save_gym(integer,jsonb) from public,anon;
grant execute on function public.save_gym(integer,jsonb) to authenticated;
