-- Rawatin cloud data schema (Supabase / PostgreSQL)
-- Run this in the Supabase SQL Editor after creating a project.

create table if not exists public.vehicles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  local_id text not null,
  profile jsonb not null,
  maintenance jsonb,
  pitmate_memory jsonb not null default '{"notes": []}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint vehicles_user_local_id_unique unique (user_id, local_id),
  constraint vehicles_local_id_not_empty check (length(trim(local_id)) > 0),
  constraint vehicles_profile_is_object check (jsonb_typeof(profile) = 'object'),
  constraint vehicles_maintenance_is_object check (
    maintenance is null or jsonb_typeof(maintenance) = 'object'
  ),
  constraint vehicles_memory_is_object check (jsonb_typeof(pitmate_memory) = 'object')
);

create index if not exists vehicles_user_updated_at_idx
  on public.vehicles (user_id, updated_at desc);

alter table public.vehicles enable row level security;

-- Table privileges and RLS are separate: authenticated users may read and
-- insert, while the policies below restrict rows to the signed-in owner.
grant select, insert on table public.vehicles to authenticated;

drop policy if exists "Users can read their own vehicles" on public.vehicles;
create policy "Users can read their own vehicles"
  on public.vehicles for select
  using ((select auth.uid()) = user_id);

drop policy if exists "Users can add their own vehicles" on public.vehicles;
create policy "Users can add their own vehicles"
  on public.vehicles for insert
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can update their own vehicles" on public.vehicles;
create policy "Users can update their own vehicles"
  on public.vehicles for update
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can delete their own vehicles" on public.vehicles;
create policy "Users can delete their own vehicles"
  on public.vehicles for delete
  using ((select auth.uid()) = user_id);

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

drop trigger if exists vehicles_set_updated_at on public.vehicles;
create trigger vehicles_set_updated_at
  before update on public.vehicles
  for each row execute function public.set_updated_at();

-- Private user files (vehicle photos and service receipts).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'rawatin-private',
  'rawatin-private',
  false,
  10485760,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update set
  public = false,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

create table if not exists public.vehicle_attachments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  local_id text not null,
  attachment_type text not null check (attachment_type in ('vehicle_photo', 'service_receipt')),
  attachment_key text not null,
  object_path text not null unique,
  content_type text not null check (content_type in ('image/jpeg', 'image/png', 'image/webp')),
  created_at timestamptz not null default now(),
  constraint vehicle_attachments_identity_unique
    unique (user_id, local_id, attachment_type, attachment_key),
  constraint vehicle_attachments_local_id_not_empty
    check (length(trim(local_id)) > 0),
  constraint vehicle_attachments_path_owned check (
    split_part(object_path, '/', 1) = user_id::text
    and split_part(object_path, '/', 2) = local_id
  )
);

alter table public.vehicle_attachments enable row level security;
grant select, insert, delete on table public.vehicle_attachments to authenticated;

drop policy if exists "Users can read their own attachments" on public.vehicle_attachments;
create policy "Users can read their own attachments"
  on public.vehicle_attachments for select
  using ((select auth.uid()) = user_id);

drop policy if exists "Users can add their own attachments" on public.vehicle_attachments;
create policy "Users can add their own attachments"
  on public.vehicle_attachments for insert
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can delete their own attachments" on public.vehicle_attachments;
create policy "Users can delete their own attachments"
  on public.vehicle_attachments for delete
  using ((select auth.uid()) = user_id);

drop policy if exists "Users can read their own private files" on storage.objects;
create policy "Users can read their own private files"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'rawatin-private'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "Users can upload their own private files" on storage.objects;
create policy "Users can upload their own private files"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'rawatin-private'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );

drop policy if exists "Users can delete their own private files" on storage.objects;
create policy "Users can delete their own private files"
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'rawatin-private'
    and (storage.foldername(name))[1] = (select auth.uid())::text
  );
