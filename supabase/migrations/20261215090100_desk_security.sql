-- The editorial desk: roles, grants and row-level security.
--
-- Rules (docs/editor-desk.md, docs/privacy-and-security.md):
-- - No anonymous access to anything.
-- - An editor is a signed-in user on the allow list whose session has the
--   second factor (aal2). Editors read the desk directly and change it only
--   through the functions in the next migration.
-- - The pipeline signs in as its own role, chairside_pipeline, and can only
--   read and write sources, candidates, its own draft rows while they wait
--   for review, the cost ledger and its run records.

-- Internal helpers live outside the API-exposed public schema.
create schema if not exists private;
revoke all on schema private from public;

-- The pipeline's role. Migrations create it without a password; the owner
-- turns on login with a password in the SQL editor (docs/setup/accounts.md).
do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'chairside_pipeline') then
    create role chairside_pipeline nologin noinherit;
  end if;
end
$$;

grant usage on schema public to chairside_pipeline;

-- Whether the current request comes from an active editor with aal2.
create function public.is_editor()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((auth.jwt() ->> 'aal') = 'aal2', false)
    and exists (
      select 1
      from public.editors e
      where e.user_id = auth.uid() and e.active
    );
$$;

-- Start from nothing: Supabase grants every new table to anon and
-- authenticated by default, and Postgres lets anyone run a new function.
revoke all on
  public.sources,
  public.candidates,
  public.drafts,
  public.decisions,
  public.editions,
  public.ai_ledger,
  public.pipeline_runs,
  public.draft_ratings,
  public.audit_log,
  public.editors
from public, anon, authenticated;

revoke all on function public.is_editor() from public, anon;
grant execute on function public.is_editor() to authenticated;

alter table public.sources enable row level security;
alter table public.candidates enable row level security;
alter table public.drafts enable row level security;
alter table public.decisions enable row level security;
alter table public.editions enable row level security;
alter table public.ai_ledger enable row level security;
alter table public.pipeline_runs enable row level security;
alter table public.draft_ratings enable row level security;
alter table public.audit_log enable row level security;
alter table public.editors enable row level security;

-- Editors read everything in the desk.
grant select on
  public.sources,
  public.candidates,
  public.drafts,
  public.decisions,
  public.editions,
  public.ai_ledger,
  public.pipeline_runs,
  public.draft_ratings,
  public.audit_log,
  public.editors
to authenticated;

create policy editors_read on public.sources
  for select to authenticated using (public.is_editor());
create policy editors_read on public.candidates
  for select to authenticated using (public.is_editor());
create policy editors_read on public.drafts
  for select to authenticated using (public.is_editor());
create policy editors_read on public.decisions
  for select to authenticated using (public.is_editor());
create policy editors_read on public.editions
  for select to authenticated using (public.is_editor());
create policy editors_read on public.ai_ledger
  for select to authenticated using (public.is_editor());
create policy editors_read on public.pipeline_runs
  for select to authenticated using (public.is_editor());
create policy editors_read on public.draft_ratings
  for select to authenticated using (public.is_editor());
create policy editors_read on public.audit_log
  for select to authenticated using (public.is_editor());
create policy editors_read on public.editors
  for select to authenticated using (public.is_editor());

-- The pipeline.
grant select, insert, update on public.sources to chairside_pipeline;
grant select, insert, update on public.candidates to chairside_pipeline;
grant select, insert, update on public.drafts to chairside_pipeline;
grant select, insert on public.ai_ledger to chairside_pipeline;
grant select, insert, update on public.pipeline_runs to chairside_pipeline;

create policy pipeline_all on public.sources
  for all to chairside_pipeline using (true) with check (true);
create policy pipeline_all on public.candidates
  for all to chairside_pipeline using (true) with check (true);
create policy pipeline_all on public.pipeline_runs
  for all to chairside_pipeline using (true) with check (true);

create policy pipeline_read on public.ai_ledger
  for select to chairside_pipeline using (true);
create policy pipeline_insert on public.ai_ledger
  for insert to chairside_pipeline with check (true);

-- The pipeline sees every draft (to avoid drafting a study twice) but can
-- only add drafts that wait for review and change them while they wait.
create policy pipeline_read on public.drafts
  for select to chairside_pipeline using (true);
create policy pipeline_insert on public.drafts
  for insert to chairside_pipeline
  with check (
    status = 'needs_review'
    and retraction_status = 'clear'
    and approved_at is null
    and published_at is null
    and edition_date is null
  );
create policy pipeline_update on public.drafts
  for update to chairside_pipeline
  using (status = 'needs_review')
  with check (
    status = 'needs_review'
    and retraction_status = 'clear'
    and approved_at is null
    and published_at is null
    and edition_date is null
  );
