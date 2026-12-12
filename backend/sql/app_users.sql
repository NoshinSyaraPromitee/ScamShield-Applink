-- Sign in with Google: app accounts. Run once in Supabase: SQL Editor -> New query -> Run.
-- Stored: a SHA-256 hash of the Google user ID and the date of birth, nothing else.
-- No email, no name, no Google token. Name and email come from Google at each sign-in.
create table if not exists app_users (
  user_hash  text        primary key,
  birth_date date        not null,
  created_at timestamptz not null default now(),
  last_seen  timestamptz not null default now()
);
-- The backend connects as the database owner; RLS on with no policies keeps
-- the public API keys from reading the table.
alter table app_users enable row level security;
