-- MegaGramm V 0.3 migration
-- Applied to project pjfjpscpfukvyqayfpfb on 2026-12-13.
-- Owner/admin is the confirmed @MegaGramm account UUID below.

create schema if not exists private;
revoke all on schema private from public, anon;
grant usage on schema private to authenticated;

alter table public.profiles add column if not exists display_name text;
alter table public.profiles add column if not exists avatar_url text;
update public.profiles set display_name = username where display_name is null or btrim(display_name) = '';
alter table public.profiles alter column display_name set default 'Пользователь';
alter table public.profiles drop constraint if exists profiles_display_name_length;
alter table public.profiles add constraint profiles_display_name_length check (char_length(display_name) between 1 and 48);
alter table public.profiles drop constraint if exists profiles_avatar_url_length;
alter table public.profiles add constraint profiles_avatar_url_length check (avatar_url is null or char_length(avatar_url) <= 1000);
revoke select on public.profiles from authenticated;
grant select (id, username, display_name, avatar_url) on public.profiles to authenticated;
grant insert (id, phone, username, display_name) on public.profiles to authenticated;
grant update (username, display_name, avatar_url) on public.profiles to authenticated;

alter table public.conversations add column if not exists kind text not null default 'dm';
alter table public.conversations add column if not exists title text;
alter table public.conversations add column if not exists created_by uuid references auth.users(id) on delete set null;
alter table public.conversations drop constraint if exists conversations_kind_check;
alter table public.conversations add constraint conversations_kind_check check (kind in ('dm','group'));
alter table public.conversations drop constraint if exists conversations_title_length;
alter table public.conversations add constraint conversations_title_length check (title is null or char_length(title) between 1 and 64);

create table if not exists public.mg_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.mg_admins enable row level security;
revoke all on public.mg_admins from public, anon, authenticated;
insert into public.mg_admins(user_id)
values ('48c33311-ae25-4124-a1cc-29cd5a96a571')
on conflict (user_id) do nothing;

create or replace function private.is_mg_admin()
returns boolean language sql stable security definer set search_path = ''
as $$ select exists (select 1 from public.mg_admins a where a.user_id = (select auth.uid())); $$;
revoke all on function private.is_mg_admin() from public, anon;
grant execute on function private.is_mg_admin() to authenticated;

create or replace function public.mg_is_admin()
returns boolean language sql stable security definer set search_path = ''
as $$ select private.is_mg_admin(); $$;
revoke all on function public.mg_is_admin() from public, anon;
grant execute on function public.mg_is_admin() to authenticated;

create table if not exists public.mg_star_wallets (
  user_id uuid primary key references auth.users(id) on delete cascade,
  balance bigint not null default 0 check (balance >= 0),
  updated_at timestamptz not null default now()
);
alter table public.mg_star_wallets enable row level security;
drop policy if exists "Users read own star wallet" on public.mg_star_wallets;
create policy "Users read own star wallet" on public.mg_star_wallets for select to authenticated using (user_id = (select auth.uid()));
revoke all on public.mg_star_wallets from public, anon, authenticated;
grant select on public.mg_star_wallets to authenticated;

create table if not exists public.mg_star_ledger (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  actor_id uuid references auth.users(id) on delete set null,
  amount bigint not null check (amount <> 0),
  reason text not null check (char_length(reason) between 1 and 120),
  created_at timestamptz not null default now()
);
alter table public.mg_star_ledger enable row level security;
drop policy if exists "Users read own star ledger" on public.mg_star_ledger;
create policy "Users read own star ledger" on public.mg_star_ledger for select to authenticated using (user_id = (select auth.uid()));
revoke all on public.mg_star_ledger from public, anon, authenticated;
grant select on public.mg_star_ledger to authenticated;

create table if not exists public.mg_gift_catalog (
  id text primary key,
  title text not null,
  emoji text not null,
  price bigint not null check (price > 0),
  active boolean not null default true
);
alter table public.mg_gift_catalog enable row level security;
drop policy if exists "Everyone can read active gifts" on public.mg_gift_catalog;
create policy "Everyone can read active gifts" on public.mg_gift_catalog for select to authenticated using (active = true);
grant select on public.mg_gift_catalog to authenticated;
insert into public.mg_gift_catalog(id,title,emoji,price) values
 ('rose','Роза','🌹',10),('heart','Сердце','💖',25),('star','Звезда','🌟',50),('trophy','Кубок','🏆',100),('rocket','Ракета','🚀',250)
on conflict (id) do update set title=excluded.title,emoji=excluded.emoji,price=excluded.price,active=true;

create table if not exists public.mg_gift_transactions (
  id bigint generated always as identity primary key,
  sender_id uuid not null references auth.users(id) on delete cascade,
  recipient_id uuid not null references auth.users(id) on delete cascade,
  gift_id text not null references public.mg_gift_catalog(id),
  price bigint not null check (price > 0),
  created_at timestamptz not null default now(),
  constraint mg_gift_not_self check (sender_id <> recipient_id)
);
create index if not exists mg_gifts_recipient_idx on public.mg_gift_transactions(recipient_id,created_at desc);
alter table public.mg_gift_transactions enable row level security;
drop policy if exists "Gift participants can read transactions" on public.mg_gift_transactions;
create policy "Gift participants can read transactions" on public.mg_gift_transactions for select to authenticated using (sender_id = (select auth.uid()) or recipient_id = (select auth.uid()));
revoke all on public.mg_gift_transactions from public, anon, authenticated;
grant select on public.mg_gift_transactions to authenticated;

create or replace function public.mg_create_group(p_title text, p_members uuid[])
returns uuid language plpgsql security definer set search_path = ''
as $$
declare me uuid := auth.uid(); group_id uuid; member_count integer;
begin
  if me is null then raise exception 'Authentication required'; end if;
  if p_title is null or char_length(btrim(p_title)) not between 1 and 64 then raise exception 'Название группы должно быть от 1 до 64 символов'; end if;
  if p_members is null then raise exception 'Выберите участников'; end if;
  select count(distinct x) into member_count from unnest(p_members) x where x is not null and x <> me;
  if member_count < 1 or member_count > 199 then raise exception 'В группе должен быть хотя бы один другой участник (максимум 199)'; end if;
  if exists (select 1 from unnest(p_members) x where x is not null and not exists (select 1 from public.profiles p where p.id=x)) then raise exception 'Один из участников не найден'; end if;
  insert into public.conversations(kind,title,created_by) values ('group',btrim(p_title),me) returning id into group_id;
  insert into public.conversation_members(conversation_id,user_id) select group_id,me union select group_id,x from unnest(p_members) x where x is not null;
  return group_id;
end;
$$;
revoke all on function public.mg_create_group(text,uuid[]) from public, anon;
grant execute on function public.mg_create_group(text,uuid[]) to authenticated;

create or replace function public.mg_admin_grant_stars(p_user_id uuid, p_amount bigint, p_reason text default 'Начисление администратора')
returns bigint language plpgsql security definer set search_path = ''
as $$
declare new_balance bigint;
begin
  if auth.uid() is null or not private.is_mg_admin() then raise exception 'Только администратор MegaGramm может выдавать звёзды'; end if;
  if p_amount is null or p_amount < 1 or p_amount > 1000000 then raise exception 'Количество звёзд должно быть от 1 до 1 000 000'; end if;
  if not exists(select 1 from public.profiles where id=p_user_id) then raise exception 'Пользователь не найден'; end if;
  insert into public.mg_star_wallets(user_id,balance) values (p_user_id,0) on conflict(user_id) do nothing;
  update public.mg_star_wallets set balance=balance+p_amount,updated_at=now() where user_id=p_user_id returning balance into new_balance;
  insert into public.mg_star_ledger(user_id,actor_id,amount,reason) values(p_user_id,auth.uid(),p_amount,coalesce(nullif(btrim(p_reason),''),'Начисление администратора'));
  return new_balance;
end;
$$;
revoke all on function public.mg_admin_grant_stars(uuid,bigint,text) from public, anon;
grant execute on function public.mg_admin_grant_stars(uuid,bigint,text) to authenticated;

create or replace function public.mg_send_gift(p_recipient_id uuid, p_gift_id text)
returns table(transaction_id bigint, remaining_stars bigint)
language plpgsql security definer set search_path = ''
as $$
declare me uuid := auth.uid(); gift_price bigint; new_balance bigint; txid bigint;
begin
  if me is null then raise exception 'Authentication required'; end if;
  if p_recipient_id is null or p_recipient_id=me then raise exception 'Нельзя отправить подарок себе'; end if;
  if not exists(select 1 from public.profiles where id=p_recipient_id) then raise exception 'Получатель не найден'; end if;
  select price into gift_price from public.mg_gift_catalog where id=p_gift_id and active=true;
  if gift_price is null then raise exception 'Подарок недоступен'; end if;
  insert into public.mg_star_wallets(user_id,balance) values(me,0) on conflict(user_id) do nothing;
  update public.mg_star_wallets set balance=balance-gift_price,updated_at=now() where user_id=me and balance>=gift_price returning balance into new_balance;
  if new_balance is null then raise exception 'Недостаточно звёзд'; end if;
  insert into public.mg_gift_transactions(sender_id,recipient_id,gift_id,price) values(me,p_recipient_id,p_gift_id,gift_price) returning id into txid;
  insert into public.mg_star_ledger(user_id,actor_id,amount,reason) values(me,me,-gift_price,'Подарок пользователю');
  return query select txid,new_balance;
end;
$$;
revoke all on function public.mg_send_gift(uuid,text) from public, anon;
grant execute on function public.mg_send_gift(uuid,text) to authenticated;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('mg-avatars','mg-avatars',true,2097152,array['image/png','image/jpeg','image/webp'])
on conflict(id) do update set public=true,file_size_limit=2097152,allowed_mime_types=array['image/png','image/jpeg','image/webp'];
drop policy if exists "MegaGramm avatars are publicly readable" on storage.objects;
create policy "MegaGramm avatars are publicly readable" on storage.objects for select to public using(bucket_id='mg-avatars');
drop policy if exists "Users upload own MegaGramm avatar" on storage.objects;
create policy "Users upload own MegaGramm avatar" on storage.objects for insert to authenticated with check(bucket_id='mg-avatars' and (storage.foldername(name))[1]=(select auth.uid())::text);
drop policy if exists "Users update own MegaGramm avatar" on storage.objects;
create policy "Users update own MegaGramm avatar" on storage.objects for update to authenticated using(bucket_id='mg-avatars' and (storage.foldername(name))[1]=(select auth.uid())::text) with check(bucket_id='mg-avatars' and (storage.foldername(name))[1]=(select auth.uid())::text);
drop policy if exists "Users delete own MegaGramm avatar" on storage.objects;
create policy "Users delete own MegaGramm avatar" on storage.objects for delete to authenticated using(bucket_id='mg-avatars' and (storage.foldername(name))[1]=(select auth.uid())::text);

do $$ begin alter publication supabase_realtime add table public.mg_gift_transactions; exception when duplicate_object then null; end $$;
do $$ begin alter publication supabase_realtime add table public.conversation_members; exception when duplicate_object then null; end $$;


-- MegaGramm V 0.4: public gifts tab and owner-controlled profile prefixes
create table if not exists public.mg_profile_prefixes (
 user_id uuid primary key references auth.users(id) on delete cascade,
 prefix text not null check (prefix in ('Разработчик','Тестер','Младший разработчик','Старший разработчик','Тиктокер')),
 granted_by uuid not null references auth.users(id),
 created_at timestamptz not null default now()
);
alter table public.mg_profile_prefixes enable row level security;
drop policy if exists "Authenticated users can view profile prefixes" on public.mg_profile_prefixes;
create policy "Authenticated users can view profile prefixes" on public.mg_profile_prefixes for select to authenticated using (true);
revoke all on public.mg_profile_prefixes from public, anon, authenticated;
grant select on public.mg_profile_prefixes to authenticated;

create or replace function public.mg_admin_set_prefix(p_user_id uuid,p_prefix text)
returns text language plpgsql security definer set search_path=''
as $$
begin
 if auth.uid() is null or not private.is_mg_admin() then raise exception 'Только владелец MegaGramm может выдавать префиксы'; end if;
 if not exists(select 1 from public.profiles where id=p_user_id) then raise exception 'Пользователь не найден'; end if;
 if p_prefix is null or btrim(p_prefix)='' then delete from public.mg_profile_prefixes where user_id=p_user_id; return null; end if;
 if p_prefix not in ('Разработчик','Тестер','Младший разработчик','Старший разработчик','Тиктокер') then raise exception 'Недопустимый префикс'; end if;
 insert into public.mg_profile_prefixes(user_id,prefix,granted_by) values(p_user_id,p_prefix,auth.uid())
 on conflict(user_id) do update set prefix=excluded.prefix,granted_by=excluded.granted_by,created_at=now();
 return p_prefix;
end; $$;
revoke all on function public.mg_admin_set_prefix(uuid,text) from public,anon;
grant execute on function public.mg_admin_set_prefix(uuid,text) to authenticated;


-- V0.4.1: allow the TikToker profile prefix on existing installations
alter table public.mg_profile_prefixes drop constraint if exists mg_profile_prefixes_prefix_check;
alter table public.mg_profile_prefixes add constraint mg_profile_prefixes_prefix_check check (prefix in ('Разработчик','Тестер','Младший разработчик','Старший разработчик','Тиктокер'));
create or replace function public.mg_admin_set_prefix(p_user_id uuid,p_prefix text)
returns text language plpgsql security definer set search_path=''
as $$
begin
 if auth.uid() is null or not private.is_mg_admin() then raise exception 'Только владелец MegaGramm может выдавать префиксы'; end if;
 if not exists(select 1 from public.profiles where id=p_user_id) then raise exception 'Пользователь не найден'; end if;
 if p_prefix is null or btrim(p_prefix)='' then delete from public.mg_profile_prefixes where user_id=p_user_id; return null; end if;
 if p_prefix not in ('Разработчик','Тестер','Младший разработчик','Старший разработчик','Тиктокер') then raise exception 'Недопустимый префикс'; end if;
 insert into public.mg_profile_prefixes(user_id,prefix,granted_by) values(p_user_id,p_prefix,auth.uid()) on conflict(user_id) do update set prefix=excluded.prefix,granted_by=excluded.granted_by,created_at=now();
 return p_prefix;
end; $$;
revoke all on function public.mg_admin_set_prefix(uuid,text) from public,anon;
grant execute on function public.mg_admin_set_prefix(uuid,text) to authenticated;
