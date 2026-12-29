-- AntiBlocker user directory and admin-only read access.
-- Run this once in Supabase Dashboard > SQL Editor.
-- Admin access is restricted to the exact authenticated email and user ID below.
-- Keep this identity check in sync with admin-web/src/main.tsx.
create table if not exists public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text,
  full_name text,
  avatar_url text,
  provider text,
  created_at timestamptz not null default now(),
  last_sign_in_at timestamptz,
  trial_seconds_used bigint not null default 0 check (trial_seconds_used >= 0),
  plan_id text not null default 'free' check (plan_id in ('free','basic','pro')),
  subscription_expires_at timestamptz
);

alter table public.profiles enable row level security;

drop policy if exists "Users can read own profile" on public.profiles;
create policy "Users can read own profile" on public.profiles
  for select to authenticated
  using (auth.uid() = user_id);

drop policy if exists "Only the designated admin can read all profiles" on public.profiles;
create policy "Only the designated admin can read all profiles" on public.profiles
  for select to authenticated
  using (
    auth.uid() = '93181137-0311-4c76-a425-b6bed43cc2e3'::uuid
    and lower(coalesce(auth.jwt() ->> 'email','')) = 'chandanweb13@gmail.com'
  );

revoke insert, update, delete on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;

create or replace function public.sync_auth_user_to_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (user_id, email, full_name, avatar_url, provider, created_at, last_sign_in_at)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name'),
    new.raw_user_meta_data ->> 'avatar_url',
    coalesce(new.raw_app_meta_data ->> 'provider', 'email'),
    coalesce(new.created_at, now()),
    new.last_sign_in_at
  )
  on conflict (user_id) do update set
    email = excluded.email,
    full_name = coalesce(excluded.full_name, public.profiles.full_name),
    avatar_url = coalesce(excluded.avatar_url, public.profiles.avatar_url),
    provider = excluded.provider,
    last_sign_in_at = excluded.last_sign_in_at;
  return new;
end;
$$;

drop trigger if exists on_auth_user_profile_sync on auth.users;
create trigger on_auth_user_profile_sync
  after insert or update of email, raw_user_meta_data, raw_app_meta_data, last_sign_in_at
  on auth.users
  for each row execute procedure public.sync_auth_user_to_profile();

-- Backfill accounts that already exist before this trigger was installed.
insert into public.profiles (user_id, email, full_name, avatar_url, provider, created_at, last_sign_in_at)
select
  id,
  email,
  coalesce(raw_user_meta_data ->> 'full_name', raw_user_meta_data ->> 'name'),
  raw_user_meta_data ->> 'avatar_url',
  coalesce(raw_app_meta_data ->> 'provider', 'email'),
  created_at,
  last_sign_in_at
from auth.users
on conflict (user_id) do update set
  email = excluded.email,
  full_name = coalesce(excluded.full_name, public.profiles.full_name),
  avatar_url = coalesce(excluded.avatar_url, public.profiles.avatar_url),
  provider = excluded.provider,
  last_sign_in_at = excluded.last_sign_in_at;

-- Trial and plan fields are placeholders for the upcoming server-validated
-- trial/billing milestone. Do not let clients update entitlement fields.
