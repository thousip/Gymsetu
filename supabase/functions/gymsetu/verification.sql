-- Run as project administrator against a test database. Inserts are rolled back.
begin;
do $$ declare uid uuid:=gen_random_uuid(); j jsonb; begin
insert into auth.users(id) values(uid);
insert into public.gyms(owner_id,payload) values(uid,'{"gym":"QA","branches":["A"],"members":[{"id":"M","branch":"A","until":"2020-01-01"}],"payments":[],"trainers":[{"email":"test@example.invalid","branch":"A","rights":["Check in"]}]}'::jsonb);
if not exists(select 1 from public.coaches where owner_id=uid) then raise exception 'No trainer';end if;
insert into public.checkout(link_id,owner_id,member,amount,days) values('qa',uid,'M',150000,30);
if not public.record_checkout('qa','qa-1',150000) or public.record_checkout('qa','qa-1',150000) then raise exception 'Duplicate';end if;
select payload into j from public.gyms where owner_id=uid;
if jsonb_array_length(j->'payments')<>1 or j#>>'{payments,0,pending}'<>'true' or j#>>'{members,0,until}'<>'2020-01-01' then raise exception 'Approval failed';end if;
end $$;
select 'OK' result;
rollback;
