-- Pulse: Supabase schema. Paste into the SQL editor and run once.
-- Safe to re-run: uses "if not exists" / "or replace" / drop-then-create for policies.

-- ───────────────────────── Tables ─────────────────────────

create table if not exists public.profiles (
  id           uuid primary key references auth.users (id) on delete cascade,
  display_name text not null,
  is_guest     boolean not null default false,
  created_at   timestamptz not null default now()
);

create table if not exists public.conversations (
  id              uuid primary key default gen_random_uuid(),
  created_at      timestamptz not null default now(),
  last_message_at timestamptz not null default now()
);

create table if not exists public.members (
  conversation_id uuid not null references public.conversations (id) on delete cascade,
  user_id         uuid not null references public.profiles (id) on delete cascade,
  last_read_at    timestamptz not null default now(),
  primary key (conversation_id, user_id)
);
create index if not exists members_user_idx on public.members (user_id);

-- Group chats: a conversation is either a 'direct' pair or a titled 'group'.
alter table public.conversations add column if not exists kind text not null default 'direct';
alter table public.conversations add column if not exists title text;
alter table public.conversations add column if not exists created_by uuid
  references public.profiles (id) on delete set null;
alter table public.conversations drop constraint if exists conversations_kind_check;
alter table public.conversations add constraint conversations_kind_check
  check (kind in ('direct', 'group'));
alter table public.conversations drop constraint if exists conversations_group_title;
alter table public.conversations add constraint conversations_group_title
  check (kind = 'direct' or (title is not null and char_length(title) between 1 and 60));

create table if not exists public.messages (
  id              uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations (id) on delete cascade,
  sender_id       uuid not null references public.profiles (id) on delete cascade,
  body            text not null check (char_length(body) between 1 and 4000),
  created_at      timestamptz not null default clock_timestamp()
);
-- clock_timestamp() (not now()) so messages inserted in one transaction still get
-- distinct, ordered timestamps. Also applied to databases created by an older version.
alter table public.messages alter column created_at set default clock_timestamp();

create index if not exists messages_conv_created_idx
  on public.messages (conversation_id, created_at desc);

create table if not exists public.receipts (
  message_id uuid not null references public.messages (id) on delete cascade,
  user_id    uuid not null references public.profiles (id) on delete cascade,
  status     text not null check (status in ('delivered', 'read')),
  updated_at timestamptz not null default now(),
  primary key (message_id, user_id)
);

-- ───────────────────── Helper (avoids RLS recursion) ─────────────────────

create or replace function public.is_member(conv uuid)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.members
    where conversation_id = conv and user_id = auth.uid()
  );
$$;

-- ───────────────────── Row level security ─────────────────────

alter table public.profiles      enable row level security;
alter table public.conversations enable row level security;
alter table public.members       enable row level security;
alter table public.messages      enable row level security;
alter table public.receipts      enable row level security;

-- profiles: any signed-in user can find others; you can only edit yourself.
drop policy if exists "profiles read"   on public.profiles;
drop policy if exists "profiles update" on public.profiles;
create policy "profiles read"   on public.profiles for select to authenticated using (true);
create policy "profiles update" on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());
-- Only display_name is user-editable (not id / is_guest).
revoke update on public.profiles from authenticated;
grant update (display_name) on public.profiles to authenticated;
alter table public.profiles drop constraint if exists profiles_name_len;
alter table public.profiles add constraint profiles_name_len
  check (char_length(display_name) between 1 and 40);

-- conversations: read-only for members; created only via start_chat().
drop policy if exists "conversations read" on public.conversations;
create policy "conversations read" on public.conversations for select to authenticated
  using (public.is_member(id));

-- members: see co-members. No client writes at all: rows are created by
-- start_chat() and last_read_at is bumped by mark_read(). (An update policy
-- would let a user rewrite conversation_id and join any chat.)
drop policy if exists "members read"   on public.members;
drop policy if exists "members update" on public.members;
create policy "members read" on public.members for select to authenticated
  using (public.is_member(conversation_id));

-- messages: members read; members insert as themselves. No edits/deletes.
drop policy if exists "messages read"   on public.messages;
drop policy if exists "messages insert" on public.messages;
create policy "messages read" on public.messages for select to authenticated
  using (public.is_member(conversation_id));
create policy "messages insert" on public.messages for insert to authenticated
  with check (sender_id = auth.uid() and public.is_member(conversation_id));

-- receipts: members read; written only through mark_delivered()/mark_read().
drop policy if exists "receipts read" on public.receipts;
create policy "receipts read" on public.receipts for select to authenticated
  using (exists (
    select 1 from public.messages m
    where m.id = receipts.message_id and public.is_member(m.conversation_id)
  ));

-- ───────────────────── Signup trigger (email + guest) ─────────────────────

create or replace function public.handle_new_user()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  name text;
begin
  name := left(coalesce(
    nullif(trim(new.raw_user_meta_data ->> 'display_name'), ''),
    nullif(split_part(coalesce(new.email, ''), '@', 1), ''),
    'Guest ' || substr(new.id::text, 1, 4)
  ), 40);
  insert into public.profiles (id, display_name, is_guest)
  values (new.id, name, coalesce(new.is_anonymous, false))
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Keep is_guest correct if a guest later upgrades to a real account.
create or replace function public.handle_user_upgrade()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  if coalesce(old.is_anonymous, false) and not coalesce(new.is_anonymous, false) then
    update public.profiles set is_guest = false where id = new.id;
  end if;
  return new;
end;
$$;

drop trigger if exists on_auth_user_upgraded on auth.users;
create trigger on_auth_user_upgraded
  after update of is_anonymous on auth.users
  for each row execute function public.handle_user_upgrade();

-- ───────────────────── Functions ─────────────────────

-- Find or create the 1:1 conversation with another user. Returns its id.
create or replace function public.start_chat(other uuid)
returns uuid
language plpgsql security definer set search_path = public
as $$
declare
  me   uuid := auth.uid();
  conv uuid;
begin
  if me is null then raise exception 'not signed in'; end if;
  if other is null or other = me then raise exception 'invalid chat partner'; end if;
  if not exists (select 1 from public.profiles where id = other) then
    raise exception 'user not found';
  end if;

  -- Serialize concurrent calls for the same pair so we never create duplicates.
  perform pg_advisory_xact_lock(hashtext(least(me::text, other::text) || greatest(me::text, other::text)));

  select m1.conversation_id into conv
  from public.members m1
  join public.members m2 on m2.conversation_id = m1.conversation_id
  join public.conversations c on c.id = m1.conversation_id and c.kind = 'direct'
  where m1.user_id = me and m2.user_id = other
  limit 1;

  if conv is null then
    insert into public.conversations default values returning id into conv;
    insert into public.members (conversation_id, user_id) values (conv, me), (conv, other);
  end if;
  return conv;
end;
$$;

-- Create a group chat. The caller is added automatically; needs 2+ other members.
create or replace function public.create_group(group_title text, member_ids uuid[])
returns uuid
language plpgsql security definer set search_path = public
as $$
declare
  me    uuid := auth.uid();
  conv  uuid;
  ids   uuid[];
  t     text := trim(coalesce(group_title, ''));
begin
  if me is null then raise exception 'not signed in'; end if;
  if char_length(t) not between 1 and 60 then raise exception 'invalid group title'; end if;

  select array_agg(distinct x) into ids
  from unnest(coalesce(member_ids, '{}'::uuid[])) x
  where x is not null and x <> me;

  if coalesce(array_length(ids, 1), 0) < 2 then
    raise exception 'a group needs at least 2 other members';
  end if;
  if array_length(ids, 1) > 49 then raise exception 'too many members'; end if;
  if (select count(*) from public.profiles where id = any (ids)) <> array_length(ids, 1) then
    raise exception 'user not found';
  end if;

  insert into public.conversations (kind, title, created_by)
  values ('group', t, me) returning id into conv;
  insert into public.members (conversation_id, user_id)
  select conv, u from unnest(ids || me) u;
  return conv;
end;
$$;

-- Chat list: one row per conversation. For direct chats "title" is the partner's
-- name; for groups it is the group title and other_id is null.
drop function if exists public.my_chats();
create function public.my_chats()
returns table (
  conversation_id uuid,
  kind            text,
  title           text,
  other_id        uuid,
  other_is_guest  boolean,
  member_count    integer,
  last_body       text,
  last_at         timestamptz,
  last_sender     uuid,
  last_sender_name text,
  unread          integer
)
language sql stable security definer set search_path = public
as $$
  select
    c.id,
    c.kind,
    case when c.kind = 'group' then c.title else peer.display_name end,
    peer.id,
    coalesce(peer.is_guest, false),
    (select count(*)::int from public.members x where x.conversation_id = c.id),
    lm.body,
    coalesce(lm.created_at, c.created_at),
    lm.sender_id,
    lp.display_name,
    (select count(*)::int from public.messages mm
      where mm.conversation_id = c.id
        and mm.sender_id <> auth.uid()
        and mm.created_at > me.last_read_at)
  from public.members me
  join public.conversations c on c.id = me.conversation_id
  left join lateral (
    select p.id, p.display_name, p.is_guest
    from public.members o join public.profiles p on p.id = o.user_id
    where o.conversation_id = c.id and o.user_id <> auth.uid()
    limit 1
  ) peer on c.kind = 'direct'
  left join lateral (
    select body, created_at, sender_id from public.messages
    where conversation_id = c.id order by created_at desc limit 1
  ) lm on true
  left join public.profiles lp on lp.id = lm.sender_id
  where me.user_id = auth.uid()
  order by coalesce(lm.created_at, c.created_at) desc;
$$;

-- Mark incoming messages as delivered (conv = null → all my conversations).
create or replace function public.mark_delivered(conv uuid default null)
returns void
language sql security definer set search_path = public
as $$
  insert into public.receipts (message_id, user_id, status)
  select m.id, auth.uid(), 'delivered'
  from public.messages m
  join public.members me on me.conversation_id = m.conversation_id and me.user_id = auth.uid()
  where m.sender_id <> auth.uid()
    and (conv is null or m.conversation_id = conv)
  on conflict (message_id, user_id) do nothing;
$$;

-- Mark everything in a conversation as read and reset its unread badge.
create or replace function public.mark_read(conv uuid)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if not public.is_member(conv) then raise exception 'not a member'; end if;

  insert into public.receipts (message_id, user_id, status)
  select m.id, auth.uid(), 'read'
  from public.messages m
  where m.conversation_id = conv and m.sender_id <> auth.uid()
  on conflict (message_id, user_id)
    do update set status = 'read', updated_at = now()
    where public.receipts.status <> 'read';

  update public.members set last_read_at = now()
  where conversation_id = conv and user_id = auth.uid();
end;
$$;

-- Keep conversations.last_message_at fresh.
create or replace function public.touch_conversation()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  update public.conversations set last_message_at = new.created_at
  where id = new.conversation_id;
  return new;
end;
$$;

drop trigger if exists on_message_created on public.messages;
create trigger on_message_created
  after insert on public.messages
  for each row execute function public.touch_conversation();

-- ───────────────────── Privileges ─────────────────────

-- Defense in depth on top of RLS: clients never write these tables directly.
revoke insert, update, delete on public.conversations, public.members, public.receipts
  from anon, authenticated;
revoke update, delete on public.messages from anon, authenticated;
revoke all on all tables in schema public from anon;

revoke all on function public.create_group(text, uuid[]) from public, anon;
revoke all on function public.start_chat(uuid)     from public, anon;
revoke all on function public.my_chats()           from public, anon;
revoke all on function public.mark_delivered(uuid) from public, anon;
revoke all on function public.mark_read(uuid)      from public, anon;
grant execute on function public.create_group(text, uuid[]) to authenticated;
grant execute on function public.start_chat(uuid)     to authenticated;
grant execute on function public.my_chats()           to authenticated;
grant execute on function public.mark_delivered(uuid) to authenticated;
grant execute on function public.mark_read(uuid)      to authenticated;

-- Health check for the optional keep-alive workflow (free projects pause after
-- a week without activity). Touches the database, reveals nothing.
create or replace function public.ping()
returns text
language sql stable set search_path = public
as $$ select 'ok'::text $$;
grant execute on function public.ping() to anon, authenticated;

-- ───────────────────── Realtime ─────────────────────
-- Typing indicators and online presence use Realtime broadcast/presence
-- channels, which need no tables.

do $$
declare t text;
begin
  foreach t in array array['messages', 'receipts', 'members'] loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;
