-- Account-scoped PitMate personalization; chat history is not stored here.
create table if not exists public.account_ai_preferences (
  user_id uuid primary key references auth.users (id) on delete cascade,
  assistant_name text not null default 'PitMate'
    check (char_length(trim(assistant_name)) between 1 and 24),
  style text not null default 'casual'
    check (style in ('casual', 'formal')),
  response_length text not null default 'concise'
    check (response_length in ('concise', 'detailed')),
  updated_at timestamptz not null default now()
);

alter table public.account_ai_preferences enable row level security;
grant select, insert, update, delete on table public.account_ai_preferences to authenticated;

drop policy if exists "Users manage their own AI preferences" on public.account_ai_preferences;
create policy "Users manage their own AI preferences"
  on public.account_ai_preferences for all
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop trigger if exists account_ai_preferences_set_updated_at on public.account_ai_preferences;
create trigger account_ai_preferences_set_updated_at
  before update on public.account_ai_preferences
  for each row execute function public.set_updated_at();
