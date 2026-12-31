-- Provision the single reservation separately from source control.
create table private.operator_reservation (
 singleton boolean primary key default true check(singleton),
 email text unique not null check(email=lower(trim(email)))
);
alter table private.operator_reservation enable row level security;
revoke all on private.operator_reservation from public, anon, authenticated;
create function private.sync_operator() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if new.email_confirmed_at is not null and exists (
 select 1 from private.operator_reservation r where r.email=lower(new.email)
 ) then
  insert into public.operators(id) values(new.id) on conflict do nothing;
 else
  delete from public.operators where id=new.id;
 end if;
 return new;
end $$;
revoke execute on function private.sync_operator() from public, anon, authenticated;
create trigger gymsetu_operator after insert or update of email,email_confirmed_at on auth.users
for each row execute function private.sync_operator();
