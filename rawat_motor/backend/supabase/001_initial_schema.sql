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
