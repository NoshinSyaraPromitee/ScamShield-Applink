-- Scam-number reports. Run once in Supabase: SQL Editor -> New query -> Run.
-- Only salted hashes are stored: no phone numbers, no masked IDs, no text.
create table if not exists number_reports (
  number_hash   text        not null,
  reporter_hash text        not null,
  created_at    timestamptz not null default now(),
  primary key (number_hash, reporter_hash)
);
create index if not exists number_reports_created_at on number_reports (created_at);
-- The backend connects as the database owner; RLS on with no policies keeps
-- the public API keys from reading the table.
alter table number_reports enable row level security;