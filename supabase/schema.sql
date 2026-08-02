-- =========================================================
-- VOBE - Supabase Schema
-- Run this in the Supabase SQL editor (Project > SQL Editor)
-- =========================================================

-- Extensions
create extension if not exists "uuid-ossp";

-- =========================================================
-- PROFILES
-- =========================================================
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text unique not null,
  display_name text,
  nickname text,
  birthday date,
  bio text,
  avatar_url text,
  created_at timestamptz default now() not null
);

alter table public.profiles enable row level security;

drop policy if exists "Profiles are viewable by everyone" on public.profiles;
create policy "Profiles are viewable by everyone"
  on public.profiles for select using (true);

drop policy if exists "Users can insert their own profile" on public.profiles;
create policy "Users can insert their own profile"
  on public.profiles for insert with check (auth.uid() = id);

drop policy if exists "Users can update their own profile" on public.profiles;
create policy "Users can update their own profile"
  on public.profiles for update using (auth.uid() = id);

-- Auto-create a profile row when a new auth user signs up
create or replace function public.handle_new_user()
returns trigger as $$
begin
  insert into public.profiles (id, username, display_name, nickname, birthday, avatar_url)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'username', split_part(new.email, '@', 1)),
    coalesce(new.raw_user_meta_data->>'display_name', split_part(new.email, '@', 1)),
    new.raw_user_meta_data->>'nickname',
    nullif(new.raw_user_meta_data->>'birthday', '')::date,
    new.raw_user_meta_data->>'avatar_url'
  );
  return new;
end;
$$ language plpgsql security definer;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- =========================================================
-- FOLLOWS
-- =========================================================
create table if not exists public.follows (
  follower_id uuid references public.profiles(id) on delete cascade,
  following_id uuid references public.profiles(id) on delete cascade,
  created_at timestamptz default now() not null,
  primary key (follower_id, following_id),
  check (follower_id <> following_id)
);

alter table public.follows enable row level security;

drop policy if exists "Follows are viewable by everyone" on public.follows;
create policy "Follows are viewable by everyone"
  on public.follows for select using (true);

drop policy if exists "Users can follow" on public.follows;
create policy "Users can follow"
  on public.follows for insert with check (auth.uid() = follower_id);

drop policy if exists "Users can unfollow" on public.follows;
create policy "Users can unfollow"
  on public.follows for delete using (auth.uid() = follower_id);

-- =========================================================
-- POSTS (images / videos)
-- =========================================================
create table if not exists public.posts (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid references public.profiles(id) on delete cascade not null,
  caption text,
  media_url text not null,
  media_type text not null check (media_type in ('image', 'video')),
  thumbnail_url text,
  music_url text,
  music_title text,
  like_count int default 0 not null,
  comment_count int default 0 not null,
  share_count int default 0 not null,
  created_at timestamptz default now() not null
);

alter table public.posts enable row level security;

drop policy if exists "Posts are viewable by everyone" on public.posts;
create policy "Posts are viewable by everyone"
  on public.posts for select using (true);

drop policy if exists "Users can create their own posts" on public.posts;
create policy "Users can create their own posts"
  on public.posts for insert with check (auth.uid() = user_id);

drop policy if exists "Users can update their own posts" on public.posts;
create policy "Users can update their own posts"
  on public.posts for update using (auth.uid() = user_id);

drop policy if exists "Users can delete their own posts" on public.posts;
create policy "Users can delete their own posts"
  on public.posts for delete using (auth.uid() = user_id);

-- =========================================================
-- LIKES
-- =========================================================
create table if not exists public.likes (
  post_id uuid references public.posts(id) on delete cascade,
  user_id uuid references public.profiles(id) on delete cascade,
  reaction text default 'like' not null check (reaction in ('like', 'love', 'haha', 'wow', 'sad')),
  created_at timestamptz default now() not null,
  primary key (post_id, user_id)
);

alter table public.likes enable row level security;

drop policy if exists "Likes are viewable by everyone" on public.likes;
create policy "Likes are viewable by everyone"
  on public.likes for select using (true);

drop policy if exists "Users can like" on public.likes;
create policy "Users can like"
  on public.likes for insert with check (auth.uid() = user_id);

drop policy if exists "Users can unlike" on public.likes;
create policy "Users can unlike"
  on public.likes for delete using (auth.uid() = user_id);

drop policy if exists "Users can change their reaction" on public.likes;
create policy "Users can change their reaction"
  on public.likes for update using (auth.uid() = user_id);

create or replace function public.handle_like_insert()
returns trigger as $$
begin
  update public.posts set like_count = like_count + 1 where id = new.post_id;
  insert into public.notifications (recipient_id, actor_id, type, post_id)
  select p.user_id, new.user_id, 'like', new.post_id
  from public.posts p where p.id = new.post_id and p.user_id <> new.user_id;
  return new;
end;
$$ language plpgsql security definer;

create or replace function public.handle_like_delete()
returns trigger as $$
begin
  update public.posts set like_count = greatest(like_count - 1, 0) where id = old.post_id;
  return old;
end;
$$ language plpgsql security definer;

drop trigger if exists on_like_insert on public.likes;
create trigger on_like_insert after insert on public.likes
  for each row execute procedure public.handle_like_insert();

drop trigger if exists on_like_delete on public.likes;
create trigger on_like_delete after delete on public.likes
  for each row execute procedure public.handle_like_delete();

-- =========================================================
-- COMMENTS
-- =========================================================
create table if not exists public.comments (
  id uuid primary key default uuid_generate_v4(),
  post_id uuid references public.posts(id) on delete cascade not null,
  user_id uuid references public.profiles(id) on delete cascade not null,
  content text not null,
  created_at timestamptz default now() not null
);

alter table public.comments enable row level security;

drop policy if exists "Comments are viewable by everyone" on public.comments;
create policy "Comments are viewable by everyone"
  on public.comments for select using (true);

drop policy if exists "Users can comment" on public.comments;
create policy "Users can comment"
  on public.comments for insert with check (auth.uid() = user_id);

drop policy if exists "Users can delete their own comments" on public.comments;
create policy "Users can delete their own comments"
  on public.comments for delete using (auth.uid() = user_id);

drop policy if exists "Users can edit their own comments" on public.comments;
create policy "Users can edit their own comments"
  on public.comments for update using (auth.uid() = user_id) with check (auth.uid() = user_id);

create or replace function public.handle_comment_insert()
returns trigger as $$
begin
  update public.posts set comment_count = comment_count + 1 where id = new.post_id;
  insert into public.notifications (recipient_id, actor_id, type, post_id)
  select p.user_id, new.user_id, 'comment', new.post_id
  from public.posts p where p.id = new.post_id and p.user_id <> new.user_id;
  return new;
end;
$$ language plpgsql security definer;

create or replace function public.handle_comment_delete()
returns trigger as $$
begin
  update public.posts set comment_count = greatest(comment_count - 1, 0) where id = old.post_id;
  return old;
end;
$$ language plpgsql security definer;

drop trigger if exists on_comment_insert on public.comments;
create trigger on_comment_insert after insert on public.comments
  for each row execute procedure public.handle_comment_insert();

drop trigger if exists on_comment_delete on public.comments;
create trigger on_comment_delete after delete on public.comments
  for each row execute procedure public.handle_comment_delete();

-- =========================================================
-- SHARES
-- =========================================================
create table if not exists public.shares (
  id uuid primary key default uuid_generate_v4(),
  post_id uuid references public.posts(id) on delete cascade not null,
  user_id uuid references public.profiles(id) on delete cascade not null,
  created_at timestamptz default now() not null
);

alter table public.shares enable row level security;

drop policy if exists "Shares are viewable by everyone" on public.shares;
create policy "Shares are viewable by everyone"
  on public.shares for select using (true);

drop policy if exists "Users can share" on public.shares;
create policy "Users can share"
  on public.shares for insert with check (auth.uid() = user_id);

create or replace function public.handle_share_insert()
returns trigger as $$
begin
  update public.posts set share_count = share_count + 1 where id = new.post_id;
  return new;
end;
$$ language plpgsql security definer;

drop trigger if exists on_share_insert on public.shares;
create trigger on_share_insert after insert on public.shares
  for each row execute procedure public.handle_share_insert();

-- =========================================================
-- CONVERSATION CLEARS ("delete chat" — clears it from your view only,
-- since you can't delete messages the other person sent)
-- =========================================================
create table if not exists public.conversation_clears (
  user_id uuid references public.profiles(id) on delete cascade,
  partner_id uuid references public.profiles(id) on delete cascade,
  cleared_at timestamptz default now() not null,
  primary key (user_id, partner_id)
);

alter table public.conversation_clears enable row level security;

drop policy if exists "Users can view their own clears" on public.conversation_clears;
create policy "Users can view their own clears"
  on public.conversation_clears for select using (auth.uid() = user_id);

drop policy if exists "Users can clear their own conversations" on public.conversation_clears;
create policy "Users can clear their own conversations"
  on public.conversation_clears for insert with check (auth.uid() = user_id);

drop policy if exists "Users can update their own clears" on public.conversation_clears;
create policy "Users can update their own clears"
  on public.conversation_clears for update using (auth.uid() = user_id);

-- =========================================================
-- MESSAGES (1:1 chat)
-- =========================================================
create table if not exists public.messages (
  id uuid primary key default uuid_generate_v4(),
  sender_id uuid references public.profiles(id) on delete cascade not null,
  recipient_id uuid references public.profiles(id) on delete cascade not null,
  content text,
  media_url text,
  message_type text default 'text' not null check (message_type in ('text', 'voice', 'image', 'video', 'file', 'post')),
  duration_seconds int,
  shared_post_id uuid references public.posts(id) on delete set null,
  file_name text,
  file_size bigint,
  is_read boolean default false not null,
  created_at timestamptz default now() not null
);

-- Widen an existing table if this schema is being re-run on a project that
-- already had the old message_type/constraints from before file attachments.
alter table public.messages add column if not exists file_name text;
alter table public.messages add column if not exists file_size bigint;
alter table public.messages drop constraint if exists messages_message_type_check;
alter table public.messages add constraint messages_message_type_check
  check (message_type in ('text', 'voice', 'image', 'video', 'file', 'post'));

alter table public.messages enable row level security;

drop policy if exists "Users can view their own conversations" on public.messages;
create policy "Users can view their own conversations"
  on public.messages for select
  using (auth.uid() = sender_id or auth.uid() = recipient_id);

drop policy if exists "Users can send messages" on public.messages;
create policy "Users can send messages"
  on public.messages for insert with check (auth.uid() = sender_id);

drop policy if exists "Recipients can mark messages read" on public.messages;
create policy "Recipients can mark messages read"
  on public.messages for update using (auth.uid() = recipient_id);

drop policy if exists "Users can delete their own sent messages" on public.messages;
create policy "Users can delete their own sent messages"
  on public.messages for delete using (auth.uid() = sender_id);

-- =========================================================
-- NOTIFICATIONS
-- =========================================================
create table if not exists public.notifications (
  id uuid primary key default uuid_generate_v4(),
  recipient_id uuid references public.profiles(id) on delete cascade not null,
  actor_id uuid references public.profiles(id) on delete cascade not null,
  type text not null check (type in ('like', 'comment', 'follow', 'message')),
  post_id uuid references public.posts(id) on delete cascade,
  is_read boolean default false not null,
  created_at timestamptz default now() not null
);

alter table public.notifications enable row level security;

drop policy if exists "Users can view their own notifications" on public.notifications;
create policy "Users can view their own notifications"
  on public.notifications for select using (auth.uid() = recipient_id);

drop policy if exists "System can insert notifications" on public.notifications;
create policy "System can insert notifications"
  on public.notifications for insert with check (true);

drop policy if exists "Users can mark their notifications read" on public.notifications;
create policy "Users can mark their notifications read"
  on public.notifications for update using (auth.uid() = recipient_id);

create or replace function public.handle_follow_insert()
returns trigger as $$
begin
  insert into public.notifications (recipient_id, actor_id, type)
  values (new.following_id, new.follower_id, 'follow');
  return new;
end;
$$ language plpgsql security definer;

drop trigger if exists on_follow_insert on public.follows;
create trigger on_follow_insert after insert on public.follows
  for each row execute procedure public.handle_follow_insert();

-- =========================================================
-- STORIES (24h ephemeral photo/video, separate from Vibe Status)
-- =========================================================
create table if not exists public.stories (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid references public.profiles(id) on delete cascade not null,
  media_url text not null,
  media_type text not null check (media_type in ('image', 'video')),
  created_at timestamptz default now() not null,
  expires_at timestamptz not null
);

alter table public.stories enable row level security;

drop policy if exists "Stories are viewable by everyone" on public.stories;
create policy "Stories are viewable by everyone"
  on public.stories for select using (true);

drop policy if exists "Users can create their own stories" on public.stories;
create policy "Users can create their own stories"
  on public.stories for insert with check (auth.uid() = user_id);

drop policy if exists "Users can delete their own stories" on public.stories;
create policy "Users can delete their own stories"
  on public.stories for delete using (auth.uid() = user_id);

-- =========================================================
-- STORY LIKES, VIEWS, COMMENTS
-- =========================================================
alter table public.stories add column if not exists like_count int default 0 not null;
alter table public.stories add column if not exists view_count int default 0 not null;
alter table public.stories add column if not exists comment_count int default 0 not null;

create table if not exists public.story_likes (
  story_id uuid references public.stories(id) on delete cascade,
  user_id uuid references public.profiles(id) on delete cascade,
  created_at timestamptz default now() not null,
  primary key (story_id, user_id)
);

alter table public.story_likes enable row level security;

drop policy if exists "Story likes are viewable by everyone" on public.story_likes;
create policy "Story likes are viewable by everyone"
  on public.story_likes for select using (true);

drop policy if exists "Users can like stories" on public.story_likes;
create policy "Users can like stories"
  on public.story_likes for insert with check (auth.uid() = user_id);

drop policy if exists "Users can unlike stories" on public.story_likes;
create policy "Users can unlike stories"
  on public.story_likes for delete using (auth.uid() = user_id);

create table if not exists public.story_views (
  story_id uuid references public.stories(id) on delete cascade,
  user_id uuid references public.profiles(id) on delete cascade,
  created_at timestamptz default now() not null,
  primary key (story_id, user_id)
);

alter table public.story_views enable row level security;

drop policy if exists "Story author can see viewers" on public.story_views;
create policy "Story author can see viewers"
  on public.story_views for select
  using (auth.uid() = user_id or auth.uid() in (
    select s.user_id from public.stories s where s.id = story_id
  ));

drop policy if exists "Users can record a story view" on public.story_views;
create policy "Users can record a story view"
  on public.story_views for insert with check (auth.uid() = user_id);

create table if not exists public.story_comments (
  id uuid primary key default uuid_generate_v4(),
  story_id uuid references public.stories(id) on delete cascade not null,
  user_id uuid references public.profiles(id) on delete cascade not null,
  content text not null,
  created_at timestamptz default now() not null
);

alter table public.story_comments enable row level security;

drop policy if exists "Story comments viewable by everyone" on public.story_comments;
create policy "Story comments viewable by everyone"
  on public.story_comments for select using (true);

drop policy if exists "Users can comment on stories" on public.story_comments;
create policy "Users can comment on stories"
  on public.story_comments for insert with check (auth.uid() = user_id);

drop policy if exists "Users can delete their own story comments" on public.story_comments;
create policy "Users can delete their own story comments"
  on public.story_comments for delete using (auth.uid() = user_id);

create or replace function public.handle_story_like_insert()
returns trigger as $$
begin
  update public.stories set like_count = like_count + 1 where id = new.story_id;
  insert into public.notifications (recipient_id, actor_id, type)
  select s.user_id, new.user_id, 'like'
  from public.stories s where s.id = new.story_id and s.user_id <> new.user_id;
  return new;
end;
$$ language plpgsql security definer;

create or replace function public.handle_story_like_delete()
returns trigger as $$
begin
  update public.stories set like_count = greatest(like_count - 1, 0) where id = old.story_id;
  return old;
end;
$$ language plpgsql security definer;

drop trigger if exists on_story_like_insert on public.story_likes;
create trigger on_story_like_insert after insert on public.story_likes
  for each row execute procedure public.handle_story_like_insert();

drop trigger if exists on_story_like_delete on public.story_likes;
create trigger on_story_like_delete after delete on public.story_likes
  for each row execute procedure public.handle_story_like_delete();

create or replace function public.handle_story_view_insert()
returns trigger as $$
begin
  update public.stories set view_count = view_count + 1 where id = new.story_id;
  return new;
end;
$$ language plpgsql security definer;

drop trigger if exists on_story_view_insert on public.story_views;
create trigger on_story_view_insert after insert on public.story_views
  for each row execute procedure public.handle_story_view_insert();

create or replace function public.handle_story_comment_insert()
returns trigger as $$
begin
  update public.stories set comment_count = comment_count + 1 where id = new.story_id;
  insert into public.notifications (recipient_id, actor_id, type)
  select s.user_id, new.user_id, 'comment'
  from public.stories s where s.id = new.story_id and s.user_id <> new.user_id;
  return new;
end;
$$ language plpgsql security definer;

drop trigger if exists on_story_comment_insert on public.story_comments;
create trigger on_story_comment_insert after insert on public.story_comments
  for each row execute procedure public.handle_story_comment_insert();

-- =========================================================
-- GROUP CHATS
-- =========================================================
create table if not exists public.groups (
  id uuid primary key default uuid_generate_v4(),
  name text not null,
  avatar_url text,
  created_by uuid references public.profiles(id) on delete cascade not null,
  created_at timestamptz default now() not null
);

create table if not exists public.group_members (
  group_id uuid references public.groups(id) on delete cascade,
  user_id uuid references public.profiles(id) on delete cascade,
  joined_at timestamptz default now() not null,
  primary key (group_id, user_id)
);

-- SECURITY DEFINER helper: lets policies check membership without the
-- policy on group_members querying itself (which Postgres rejects as
-- infinite recursion).
create or replace function public.is_group_member(gid uuid)
returns boolean as $$
  select exists (
    select 1 from public.group_members
    where group_id = gid and user_id = auth.uid()
  );
$$ language sql security definer stable;

alter table public.groups enable row level security;

drop policy if exists "Members can view their groups" on public.groups;
create policy "Members can view their groups"
  on public.groups for select
  using (public.is_group_member(id));

drop policy if exists "Authenticated users can create groups" on public.groups;
create policy "Authenticated users can create groups"
  on public.groups for insert with check (auth.uid() = created_by);

alter table public.group_members enable row level security;

drop policy if exists "Members can view group membership" on public.group_members;
create policy "Members can view group membership"
  on public.group_members for select
  using (public.is_group_member(group_id));

drop policy if exists "Members can add other members" on public.group_members;
create policy "Members can add other members"
  on public.group_members for insert
  with check (auth.uid() = user_id or public.is_group_member(group_id));

drop policy if exists "Users can leave a group" on public.group_members;
create policy "Users can leave a group"
  on public.group_members for delete using (auth.uid() = user_id);

create table if not exists public.group_messages (
  id uuid primary key default uuid_generate_v4(),
  group_id uuid references public.groups(id) on delete cascade not null,
  sender_id uuid references public.profiles(id) on delete cascade not null,
  content text,
  media_url text,
  message_type text default 'text' not null check (message_type in ('text', 'voice', 'image', 'video', 'file', 'post')),
  duration_seconds int,
  shared_post_id uuid references public.posts(id) on delete set null,
  file_name text,
  file_size bigint,
  created_at timestamptz default now() not null
);

alter table public.group_messages add column if not exists file_name text;
alter table public.group_messages add column if not exists file_size bigint;
alter table public.group_messages drop constraint if exists group_messages_message_type_check;
alter table public.group_messages add constraint group_messages_message_type_check
  check (message_type in ('text', 'voice', 'image', 'video', 'file', 'post'));

alter table public.group_messages enable row level security;

drop policy if exists "Members can view group messages" on public.group_messages;
create policy "Members can view group messages"
  on public.group_messages for select
  using (public.is_group_member(group_id));

drop policy if exists "Members can send group messages" on public.group_messages;
create policy "Members can send group messages"
  on public.group_messages for insert
  with check (auth.uid() = sender_id and public.is_group_member(group_id));

-- =========================================================
-- COMMENT THREADING + LIKES
-- =========================================================
alter table public.comments add column if not exists parent_comment_id uuid references public.comments(id) on delete cascade;
alter table public.comments add column if not exists like_count int default 0 not null;
alter table public.comments add column if not exists edited_at timestamptz;

create table if not exists public.comment_likes (
  comment_id uuid references public.comments(id) on delete cascade,
  user_id uuid references public.profiles(id) on delete cascade,
  created_at timestamptz default now() not null,
  primary key (comment_id, user_id)
);

alter table public.comment_likes enable row level security;

drop policy if exists "Comment likes are viewable by everyone" on public.comment_likes;
create policy "Comment likes are viewable by everyone"
  on public.comment_likes for select using (true);

drop policy if exists "Users can like comments" on public.comment_likes;
create policy "Users can like comments"
  on public.comment_likes for insert with check (auth.uid() = user_id);

drop policy if exists "Users can unlike comments" on public.comment_likes;
create policy "Users can unlike comments"
  on public.comment_likes for delete using (auth.uid() = user_id);

create or replace function public.handle_comment_like_insert()
returns trigger as $$
begin
  update public.comments set like_count = like_count + 1 where id = new.comment_id;
  return new;
end;
$$ language plpgsql security definer;

create or replace function public.handle_comment_like_delete()
returns trigger as $$
begin
  update public.comments set like_count = greatest(like_count - 1, 0) where id = old.comment_id;
  return old;
end;
$$ language plpgsql security definer;

drop trigger if exists on_comment_like_insert on public.comment_likes;
create trigger on_comment_like_insert after insert on public.comment_likes
  for each row execute procedure public.handle_comment_like_insert();

drop trigger if exists on_comment_like_delete on public.comment_likes;
create trigger on_comment_like_delete after delete on public.comment_likes
  for each row execute procedure public.handle_comment_like_delete();

-- =========================================================
-- VIBE STATUS (24h ephemeral mood ring around the avatar)
-- Differentiator: a lightweight, always-on "how are you feeling"
-- signal that doesn't require posting a photo/video like Stories do.
-- =========================================================
create table if not exists public.statuses (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  emoji text not null,
  text text,
  expires_at timestamptz not null,
  updated_at timestamptz default now() not null
);

alter table public.statuses enable row level security;

drop policy if exists "Statuses are viewable by everyone" on public.statuses;
create policy "Statuses are viewable by everyone"
  on public.statuses for select using (true);

drop policy if exists "Users can set their own status" on public.statuses;
create policy "Users can set their own status"
  on public.statuses for insert with check (auth.uid() = user_id);

drop policy if exists "Users can update their own status" on public.statuses;
create policy "Users can update their own status"
  on public.statuses for update using (auth.uid() = user_id);

drop policy if exists "Users can clear their own status" on public.statuses;
create policy "Users can clear their own status"
  on public.statuses for delete using (auth.uid() = user_id);

-- =========================================================
-- FRIEND STREAKS (daily-conversation streak, Snapchat-style,
-- but built on real messages rather than "keep the fire alive" pressure)
-- =========================================================
create table if not exists public.streaks (
  user_a uuid references public.profiles(id) on delete cascade,
  user_b uuid references public.profiles(id) on delete cascade,
  current_streak int default 0 not null,
  last_interaction_date date not null,
  primary key (user_a, user_b),
  check (user_a < user_b)
);

alter table public.streaks enable row level security;

drop policy if exists "Users can view their own streaks" on public.streaks;
create policy "Users can view their own streaks"
  on public.streaks for select using (auth.uid() = user_a or auth.uid() = user_b);

create or replace function public.handle_message_streak()
returns trigger as $$
declare
  a uuid;
  b uuid;
  today date := (new.created_at at time zone 'utc')::date;
  last_date date;
begin
  if new.sender_id < new.recipient_id then
    a := new.sender_id; b := new.recipient_id;
  else
    a := new.recipient_id; b := new.sender_id;
  end if;

  select last_interaction_date into last_date
  from public.streaks where user_a = a and user_b = b;

  if last_date is null then
    insert into public.streaks (user_a, user_b, current_streak, last_interaction_date)
    values (a, b, 1, today);
  elsif last_date = today then
    null; -- already counted today
  elsif last_date = today - 1 then
    update public.streaks set current_streak = current_streak + 1, last_interaction_date = today
    where user_a = a and user_b = b;
  else
    update public.streaks set current_streak = 1, last_interaction_date = today
    where user_a = a and user_b = b;
  end if;
  return new;
end;
$$ language plpgsql security definer;

drop trigger if exists on_message_streak on public.messages;
create trigger on_message_streak after insert on public.messages
  for each row execute procedure public.handle_message_streak();

-- =========================================================
-- REALTIME
-- =========================================================
do $$
begin
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'messages') then
    alter publication supabase_realtime add table public.messages;
  end if;
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'notifications') then
    alter publication supabase_realtime add table public.notifications;
  end if;
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'likes') then
    alter publication supabase_realtime add table public.likes;
  end if;
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'comments') then
    alter publication supabase_realtime add table public.comments;
  end if;
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'group_messages') then
    alter publication supabase_realtime add table public.group_messages;
  end if;
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'story_likes') then
    alter publication supabase_realtime add table public.story_likes;
  end if;
  if not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'story_comments') then
    alter publication supabase_realtime add table public.story_comments;
  end if;
end $$;

-- =========================================================
-- MIGRATION SAFETY NET
-- If you already ran an earlier version of this schema, these
-- ensure the new columns exist without erroring on re-run.
-- =========================================================
alter table public.profiles add column if not exists nickname text;
alter table public.profiles add column if not exists birthday date;
alter table public.posts add column if not exists music_url text;
alter table public.posts add column if not exists music_title text;
alter table public.messages add column if not exists message_type text default 'text';
alter table public.messages add column if not exists duration_seconds int;
alter table public.messages add column if not exists shared_post_id uuid references public.posts(id) on delete set null;
alter table public.group_messages add column if not exists shared_post_id uuid references public.posts(id) on delete set null;
alter table public.messages drop constraint if exists messages_message_type_check;
alter table public.messages add constraint messages_message_type_check check (message_type in ('text', 'voice', 'image', 'post'));
alter table public.group_messages drop constraint if exists group_messages_message_type_check;
alter table public.group_messages add constraint group_messages_message_type_check check (message_type in ('text', 'voice', 'image', 'post'));
alter table public.likes add column if not exists reaction text default 'like';
alter table public.comments add column if not exists parent_comment_id uuid references public.comments(id) on delete cascade;
alter table public.comments add column if not exists like_count int default 0 not null;

-- =========================================================
-- STORAGE BUCKETS
-- Run separately or via Supabase Dashboard > Storage
-- =========================================================
insert into storage.buckets (id, name, public)
values ('posts', 'posts', true)
on conflict (id) do nothing;

insert into storage.buckets (id, name, public)
values ('avatars', 'avatars', true)
on conflict (id) do nothing;

insert into storage.buckets (id, name, public)
values ('music', 'music', true)
on conflict (id) do nothing;

insert into storage.buckets (id, name, public)
values ('voice-notes', 'voice-notes', true)
on conflict (id) do nothing;

insert into storage.buckets (id, name, public)
values ('stories', 'stories', true)
on conflict (id) do nothing;

insert into storage.buckets (id, name, public)
values ('chat-media', 'chat-media', true)
on conflict (id) do nothing;

drop policy if exists "Public read access for posts bucket" on storage.objects;
create policy "Public read access for posts bucket"
  on storage.objects for select using (bucket_id = 'posts');

drop policy if exists "Authenticated users can upload posts" on storage.objects;
create policy "Authenticated users can upload posts"
  on storage.objects for insert
  with check (bucket_id = 'posts' and auth.role() = 'authenticated');

drop policy if exists "Public read access for avatars bucket" on storage.objects;
create policy "Public read access for avatars bucket"
  on storage.objects for select using (bucket_id = 'avatars');

drop policy if exists "Authenticated users can upload avatars" on storage.objects;
create policy "Authenticated users can upload avatars"
  on storage.objects for insert
  with check (bucket_id = 'avatars' and auth.role() = 'authenticated');

drop policy if exists "Public read access for music bucket" on storage.objects;
create policy "Public read access for music bucket"
  on storage.objects for select using (bucket_id = 'music');

drop policy if exists "Authenticated users can upload music" on storage.objects;
create policy "Authenticated users can upload music"
  on storage.objects for insert
  with check (bucket_id = 'music' and auth.role() = 'authenticated');

drop policy if exists "Public read access for voice notes bucket" on storage.objects;
create policy "Public read access for voice notes bucket"
  on storage.objects for select using (bucket_id = 'voice-notes');

drop policy if exists "Authenticated users can upload voice notes" on storage.objects;
create policy "Authenticated users can upload voice notes"
  on storage.objects for insert
  with check (bucket_id = 'voice-notes' and auth.role() = 'authenticated');

drop policy if exists "Public read access for stories bucket" on storage.objects;
create policy "Public read access for stories bucket"
  on storage.objects for select using (bucket_id = 'stories');

drop policy if exists "Authenticated users can upload stories" on storage.objects;
create policy "Authenticated users can upload stories"
  on storage.objects for insert
  with check (bucket_id = 'stories' and auth.role() = 'authenticated');

-- Photos, videos, and files attached to 1:1/group chat messages. Public-read
-- like the other buckets so the resulting URL can be used directly in
-- Image/VideoPlayer widgets and opened/downloaded from a file bubble.
drop policy if exists "Public read access for chat-media bucket" on storage.objects;
create policy "Public read access for chat-media bucket"
  on storage.objects for select using (bucket_id = 'chat-media');

drop policy if exists "Authenticated users can upload chat media" on storage.objects;
create policy "Authenticated users can upload chat media"
  on storage.objects for insert
  with check (bucket_id = 'chat-media' and auth.role() = 'authenticated');

-- =========================================================
-- AI ASSISTANT CHAT
-- =========================================================
create table if not exists public.ai_chat_messages (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid references public.profiles(id) on delete cascade not null,
  role text not null check (role in ('user', 'assistant')),
  content text not null,
  created_at timestamptz default now() not null
);

alter table public.ai_chat_messages enable row level security;

drop policy if exists "Users can view their own AI chat" on public.ai_chat_messages;
create policy "Users can view their own AI chat"
  on public.ai_chat_messages for select
  using (auth.uid() = user_id);

drop policy if exists "Users can insert their own AI chat messages" on public.ai_chat_messages;
create policy "Users can insert their own AI chat messages"
  on public.ai_chat_messages for insert with check (auth.uid() = user_id);

drop policy if exists "Users can clear their own AI chat" on public.ai_chat_messages;
create policy "Users can clear their own AI chat"
  on public.ai_chat_messages for delete using (auth.uid() = user_id);

create index if not exists ai_chat_messages_user_id_created_at_idx
  on public.ai_chat_messages (user_id, created_at);

-- =========================================================
-- USER REPORTS
-- Lets a user flag another user (optionally tied to a specific post)
-- for breaking the Community Rules. Reports are write-only from the
-- client — review them in the Supabase Table Editor (or build an admin
-- view later with the service-role key).
-- =========================================================
create table if not exists public.user_reports (
  id uuid primary key default uuid_generate_v4(),
  reporter_id uuid references public.profiles(id) on delete cascade not null,
  reported_user_id uuid references public.profiles(id) on delete cascade not null,
  post_id uuid references public.posts(id) on delete set null,
  reason text not null,
  details text,
  status text default 'pending' not null check (status in ('pending', 'reviewed', 'dismissed')),
  created_at timestamptz default now() not null,
  check (reporter_id <> reported_user_id)
);

alter table public.user_reports enable row level security;

drop policy if exists "Users can file their own reports" on public.user_reports;
create policy "Users can file their own reports"
  on public.user_reports for insert with check (auth.uid() = reporter_id);

drop policy if exists "Users can view reports they filed" on public.user_reports;
create policy "Users can view reports they filed"
  on public.user_reports for select using (auth.uid() = reporter_id);

create index if not exists user_reports_reported_user_id_idx
  on public.user_reports (reported_user_id, created_at);

-- =========================================================
-- APP FEEDBACK
-- Free-form "tell us what's not working" messages from users, separate
-- from reports about other people. Also write-only from the client —
-- read/triage from the Supabase Table Editor.
-- =========================================================
create table if not exists public.app_feedback (
  id uuid primary key default uuid_generate_v4(),
  user_id uuid references public.profiles(id) on delete cascade not null,
  message text not null,
  status text default 'new' not null check (status in ('new', 'read', 'resolved')),
  created_at timestamptz default now() not null
);

alter table public.app_feedback enable row level security;

drop policy if exists "Users can submit their own feedback" on public.app_feedback;
create policy "Users can submit their own feedback"
  on public.app_feedback for insert with check (auth.uid() = user_id);

drop policy if exists "Users can view their own feedback" on public.app_feedback;
create policy "Users can view their own feedback"
  on public.app_feedback for select using (auth.uid() = user_id);
