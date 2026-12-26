-- Fit One cloud backup schema for Supabase.
-- Run once in the Supabase dashboard: SQL Editor > New query > paste > Run.
-- Safe to run again (everything is "if not exists" or replaced).
--
-- Data model
--   profiles      one row per user: profile, synced settings, cycle settings
--   user_records  every other record (food logs, water, weights, workouts,
--                 cycle periods and daily logs ...), one row per record
--   progress-photos  private storage bucket, files at <user_id>/<photo_id>.jpg
-- Row Level Security: a signed-in user can only see and change their own rows.

-- ---------------------------------------------------------------- tables

create table if not exists public.profiles (
  user_id        uuid primary key references auth.users (id) on delete cascade,
  profile        jsonb not null default '{}'::jsonb,
  settings       jsonb not null default '{}'::jsonb,
  cycle_settings jsonb,
  updated_at     timestamptz not null default now()
);

create table if not exists public.user_records (
  user_id     uuid not null references auth.users (id) on delete cascade,
  collection  text not null,
  id          text not null,
  record_date text,
  payload     jsonb,
  updated_at  timestamptz not null default now(),
  deleted     boolean not null default false,
  primary key (user_id, collection, id)
);

create index if not exists user_records_user_updated
  on public.user_records (user_id, updated_at);

-- ------------------------------------------------- last write wins (server)
-- An upload older than what the server already has is ignored, so a phone
-- that was offline for a week can't overwrite newer changes.

create or replace function public.fitone_keep_newest()
returns trigger
language plpgsql
as $$
begin
  if new.updated_at < old.updated_at then
    return old;
  end if;
  return new;
end;
$$;

drop trigger if exists profiles_keep_newest on public.profiles;
create trigger profiles_keep_newest
  before update on public.profiles
  for each row execute function public.fitone_keep_newest();

drop trigger if exists user_records_keep_newest on public.user_records;
create trigger user_records_keep_newest
  before update on public.user_records
  for each row execute function public.fitone_keep_newest();

-- ------------------------------------------------------------ table access
-- Newer Supabase projects don't expose new tables to the API roles by
-- default. Signed-in users get access (Row Level Security below still limits
-- them to their own rows); signed-out visitors get none.

grant usage on schema public to authenticated;
grant select, insert, update, delete
  on public.profiles, public.user_records to authenticated;
revoke all on public.profiles, public.user_records from anon;

-- ------------------------------------------------------ row level security

alter table public.profiles enable row level security;
alter table public.user_records enable row level security;

drop policy if exists "profiles: read own" on public.profiles;
drop policy if exists "profiles: insert own" on public.profiles;
drop policy if exists "profiles: update own" on public.profiles;
drop policy if exists "profiles: delete own" on public.profiles;
create policy "profiles: read own" on public.profiles
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "profiles: insert own" on public.profiles
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "profiles: update own" on public.profiles
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy "profiles: delete own" on public.profiles
  for delete to authenticated using ((select auth.uid()) = user_id);

drop policy if exists "records: read own" on public.user_records;
drop policy if exists "records: insert own" on public.user_records;
drop policy if exists "records: update own" on public.user_records;
drop policy if exists "records: delete own" on public.user_records;
create policy "records: read own" on public.user_records
  for select to authenticated using ((select auth.uid()) = user_id);
create policy "records: insert own" on public.user_records
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "records: update own" on public.user_records
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy "records: delete own" on public.user_records
  for delete to authenticated using ((select auth.uid()) = user_id);

-- ------------------------------------------------- progress photo storage

insert into storage.buckets (id, name, public)
values ('progress-photos', 'progress-photos', false)
on conflict (id) do update set public = false;

drop policy if exists "photos: read own" on storage.objects;
drop policy if exists "photos: upload own" on storage.objects;
drop policy if exists "photos: update own" on storage.objects;
drop policy if exists "photos: delete own" on storage.objects;
create policy "photos: read own" on storage.objects
  for select to authenticated
  using (bucket_id = 'progress-photos'
         and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "photos: upload own" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'progress-photos'
              and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "photos: update own" on storage.objects
  for update to authenticated
  using (bucket_id = 'progress-photos'
         and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "photos: delete own" on storage.objects
  for delete to authenticated
  using (bucket_id = 'progress-photos'
         and (storage.foldername(name))[1] = (select auth.uid())::text);

-- --------------------------------------------------------- delete account
-- Google Play requires in-app account deletion. Deleting the auth user
-- cascades to profiles and user_records. The app removes the user's photos
-- through the Storage API first (Supabase blocks deleting storage objects
-- from SQL).

create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then
    raise exception 'not signed in';
  end if;
  delete from auth.users where id = uid;
end;
$$;

revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
