-- WITHID database setup for Supabase
-- Supabase Dashboard > SQL Editor에서 전체 실행하세요.
create extension if not exists pgcrypto;

create table if not exists public.withid_queue (
  user_id uuid primary key references auth.users(id) on delete cascade,
  profile jsonb not null,
  chat_id uuid,
  created_at timestamptz not null default now()
);
create table if not exists public.withid_chats (
  id uuid primary key default gen_random_uuid(),
  user_a uuid not null references auth.users(id) on delete cascade,
  user_b uuid not null references auth.users(id) on delete cascade,
  profile_a jsonb not null,
  profile_b jsonb not null,
  status text not null default 'active' check(status in ('active','ended')),
  created_at timestamptz not null default now(),
  ended_at timestamptz
);
create table if not exists public.withid_messages (
  id uuid primary key default gen_random_uuid(),
  chat_id uuid not null references public.withid_chats(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  body text not null check(char_length(body) between 1 and 500),
  created_at timestamptz not null default now()
);
create table if not exists public.withid_blocks (
  blocker_id uuid not null references auth.users(id) on delete cascade,
  blocked_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key(blocker_id,blocked_id)
);
create table if not exists public.withid_reports (
  id uuid primary key default gen_random_uuid(),
  chat_id uuid references public.withid_chats(id) on delete set null,
  reporter_id uuid not null references auth.users(id) on delete cascade,
  reason text not null check(char_length(reason) between 1 and 300),
  created_at timestamptz not null default now()
);

alter table public.withid_queue enable row level security;
alter table public.withid_chats enable row level security;
alter table public.withid_messages enable row level security;
alter table public.withid_blocks enable row level security;
alter table public.withid_reports enable row level security;

create policy "participants read own chats" on public.withid_chats for select to authenticated
using(auth.uid() in (user_a,user_b));
create policy "participants read chat messages" on public.withid_messages for select to authenticated
using(exists(select 1 from public.withid_chats c where c.id=chat_id and auth.uid() in(c.user_a,c.user_b)));
create policy "participants send chat messages" on public.withid_messages for insert to authenticated
with check(sender_id=auth.uid() and exists(select 1 from public.withid_chats c where c.id=chat_id and c.status='active' and auth.uid() in(c.user_a,c.user_b)));
create policy "users create own blocks" on public.withid_blocks for insert to authenticated with check(blocker_id=auth.uid());
create policy "users read own blocks" on public.withid_blocks for select to authenticated using(blocker_id=auth.uid());
create policy "users create own reports" on public.withid_reports for insert to authenticated with check(reporter_id=auth.uid());

-- Queue and chat changes are only performed through these server-side functions.
create or replace function public.withid_find_match(p_profile jsonb)
returns jsonb language plpgsql security definer set search_path=public as $$
declare me uuid:=auth.uid(); other_row public.withid_queue%rowtype; new_chat uuid;
begin
 if me is null then raise exception 'not authenticated'; end if;
 if coalesce(length(p_profile->>'nickname'),0) not between 1 and 16 then raise exception 'invalid nickname'; end if;
 if coalesce(length(p_profile->>'bias'),0) not between 1 and 30 then raise exception 'invalid bias'; end if;
 perform pg_advisory_xact_lock(hashtext('withid-match'));
 delete from withid_queue where created_at < now()-interval '10 minutes';
 delete from withid_queue where user_id=me;
 select q.* into other_row from withid_queue q
 where q.user_id<>me and q.chat_id is null
 and not exists(select 1 from withid_blocks b where (b.blocker_id=me and b.blocked_id=q.user_id) or (b.blocker_id=q.user_id and b.blocked_id=me))
 order by q.created_at for update skip locked limit 1;
 if found then
   insert into withid_chats(user_a,user_b,profile_a,profile_b)
   values(me,other_row.user_id,p_profile,other_row.profile) returning id into new_chat;
   update withid_queue set chat_id=new_chat where user_id=other_row.user_id;
   return jsonb_build_object('matched',true,'chat_id',new_chat,'partner_id',other_row.user_id,'partner_profile',other_row.profile);
 else
   insert into withid_queue(user_id,profile) values(me,p_profile);
   return jsonb_build_object('matched',false);
 end if;
end $$;

create or replace function public.withid_check_match()
returns jsonb language plpgsql security definer set search_path=public as $$
declare me uuid:=auth.uid(); q public.withid_queue%rowtype; c public.withid_chats%rowtype;
begin
 select * into q from withid_queue where user_id=me;
 if not found then return jsonb_build_object('matched',false); end if;
 if q.chat_id is null then return jsonb_build_object('matched',false); end if;
 select * into c from withid_chats where id=q.chat_id and status='active';
 if not found then delete from withid_queue where user_id=me; return jsonb_build_object('matched',false); end if;
 delete from withid_queue where user_id=me;
 if c.user_a=me then return jsonb_build_object('matched',true,'chat_id',c.id,'partner_id',c.user_b,'partner_profile',c.profile_b); end if;
 return jsonb_build_object('matched',true,'chat_id',c.id,'partner_id',c.user_a,'partner_profile',c.profile_a);
end $$;

create or replace function public.withid_cancel_match()
returns void language plpgsql security definer set search_path=public as $$
begin delete from withid_queue where user_id=auth.uid(); end $$;

create or replace function public.withid_end_chat(p_chat_id uuid)
returns void language plpgsql security definer set search_path=public as $$
begin
 if not exists(select 1 from withid_chats where id=p_chat_id and auth.uid() in(user_a,user_b)) then raise exception 'not a participant'; end if;
 delete from withid_messages where chat_id=p_chat_id;
 update withid_chats set status='ended',ended_at=now() where id=p_chat_id;
 delete from withid_queue where user_id in(select user_a from withid_chats where id=p_chat_id union select user_b from withid_chats where id=p_chat_id);
end $$;

revoke all on function public.withid_find_match(jsonb) from public;
revoke all on function public.withid_check_match() from public;
revoke all on function public.withid_cancel_match() from public;
revoke all on function public.withid_end_chat(uuid) from public;
grant execute on function public.withid_find_match(jsonb) to authenticated;
grant execute on function public.withid_check_match() to authenticated;
grant execute on function public.withid_cancel_match() to authenticated;
grant execute on function public.withid_end_chat(uuid) to authenticated;

grant select on public.withid_chats, public.withid_messages to authenticated;
grant insert on public.withid_messages, public.withid_reports, public.withid_blocks to authenticated;
grant select on public.withid_blocks to authenticated;

-- Realtime: Supabase Dashboard > Database > Replication에서 withid_messages 테이블 활성화.
