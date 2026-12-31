create table public.accounts (
 owner_id uuid primary key references public.gyms(owner_id) on delete cascade,
 title text not null, branches integer not null check(branches>0),
 suspended boolean not null default false, setup boolean not null default false,
 plan text not null default 'Pilot', valid_until date,
 revenue bigint not null default 0, created_at timestamptz default now()
);
create table public.operators (id uuid primary key references auth.users(id) on delete cascade);
create table public.coaches (
 email text primary key, owner_id uuid not null references public.gyms(owner_id) on delete cascade,
 branch text not null, rights jsonb not null);
create table public.checkout (
 link_id text primary key, owner_id uuid not null references public.gyms(owner_id) on delete cascade,
 member text, plan text, amount bigint not null check(amount>0), days integer, credit integer,
 paid text unique,created_at timestamptz default now());
create table public.deliveries (
 key text primary key,owner_id uuid not null references public.gyms(owner_id) on delete cascade,
 kind text not null,status text not null default 'queued',provider_id text unique,created_at timestamptz default now());
alter table public.accounts enable row level security;
alter table public.operators enable row level security;
alter table public.coaches enable row level security;
alter table public.checkout enable row level security;
alter table public.deliveries enable row level security;
revoke all on public.accounts,public.operators,public.checkout,public.coaches,public.deliveries from public,anon,authenticated;
grant select,insert,update,delete on public.gyms,public.accounts,public.checkout,public.coaches,public.deliveries,public.operators to service_role;
revoke select on public.gyms from authenticated;
revoke execute on function public.save_gym(integer,jsonb) from authenticated;
create schema if not exists private;
revoke all on schema private from public;
create function private.update_directory() returns trigger language plpgsql security definer set search_path='' as $$
declare trainer jsonb;
begin
 if jsonb_array_length(new.payload->'branches')<1 or length(new.payload->>'gym')>100 then raise exception 'Invalid profile';end if;
 insert into public.accounts(owner_id,title,branches) values(new.owner_id,new.payload->>'gym',jsonb_array_length(new.payload->'branches'))
 on conflict(owner_id) do update set title=excluded.title,branches=excluded.branches;
 if tg_op='INSERT' or old.payload->'trainers' is distinct from new.payload->'trainers' then
 delete from public.coaches where owner_id=new.owner_id;
 for trainer in select value from jsonb_array_elements(new.payload->'trainers') loop
 if not ((new.payload->'branches') ? (trainer->>'branch')) then raise exception 'Unknown branch';end if;
 insert into public.coaches values(lower(trim(trainer->>'email')),new.owner_id,trainer->>'branch',trainer->'rights');
 end loop;
 end if;
 return new;
end $$;
create trigger directory after insert or update on public.gyms for each row execute function private.update_directory();
create function public.record_checkout(reference text, payment text, total bigint) returns boolean
language plpgsql security invoker set search_path='' as $$
declare l public.checkout; m jsonb; v jsonb; today date:=(now() at time zone 'Asia/Kolkata')::date;
begin
 select * into l from public.checkout where link_id=reference for update;
 if not found or total<>l.amount or payment is null then raise exception 'Unmatched payment'; end if;
 if l.paid is not null then return false;end if;
 if l.member is not null then
 select payload into v from public.gyms where owner_id=l.owner_id for update;
 select value into m from jsonb_array_elements(v->'members') where value->>'id'=l.member;
 if m is null then raise exception 'Unknown member';end if;
 update public.gyms set payload=jsonb_set(v,'{payments}',jsonb_build_array(jsonb_build_object('id',l.member,'date',today,'branch',m->>'branch','pending',true,'days',l.days,'source','Razorpay','amount',total/100,'credit',l.credit,'paymentId',payment))||(v->'payments')),version=version+1,updated_at=now() where owner_id=l.owner_id;
 else
 update public.accounts set setup=true,plan=case when l.plan='Setup' then 'Trial' else l.plan end,
 valid_until=greatest(today,valid_until)+l.days,revenue=revenue+total/100 where owner_id=l.owner_id;
 end if;
 update public.checkout set paid=payment where link_id=reference;
 return true;
end $$;
revoke all on function public.record_checkout(text,text,bigint) from public,anon,authenticated;
grant execute on function public.record_checkout(text,text,bigint) to service_role;
