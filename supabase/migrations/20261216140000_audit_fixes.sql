-- Pre-Phase-5 desk hardening and bug fixes:
-- - Clears approved_at and text_purge_after when an approved draft is held
--   or reopened, and clears approved_at when an approved draft is rejected.
-- - Stops clear_flag from leaving a red retraction_note on cleared stories
--   and remembers cleared_flag_reason so the weekly sweep does not re-flag
--   the exact same notice every week.
-- - Adds missing query/foreign-key indexes, scopes chairside_pipeline on
--   pipeline_runs to nightly and sweep, and revokes default sequence grants.

alter table public.drafts
  add column cleared_flag_reason text;

update public.drafts
set approved_at = null
where status not in ('approved', 'published', 'archived')
  and approved_at is not null;

alter table public.drafts
  add constraint drafts_approved_at_status_check
  check (status in ('approved', 'published', 'archived') or approved_at is null);

create or replace function public.transition_draft(
  p_draft_id uuid,
  p_action text,
  p_expected_updated_at timestamptz,
  p_reason text default null
)
returns public.drafts
language plpgsql
security definer
set search_path = ''
as $$
declare
  d public.drafts;
  from_status public.editorial_status;
  to_status public.editorial_status;
  allowed_from public.editorial_status[];
begin
  perform private.require_editor();
  d := private.lock_draft(p_draft_id, p_expected_updated_at);

  case p_action
    when 'approve' then
      allowed_from := array['needs_review', 'held']::public.editorial_status[];
      to_status := 'approved';
    when 'hold' then
      allowed_from := array['needs_review', 'approved']::public.editorial_status[];
      to_status := 'held';
    when 'reject' then
      allowed_from := array['needs_review', 'held', 'approved']::public.editorial_status[];
      to_status := 'rejected';
    when 'reopen' then
      allowed_from := array['held', 'approved', 'rejected']::public.editorial_status[];
      to_status := 'needs_review';
    when 'retract' then
      allowed_from := array['published', 'archived']::public.editorial_status[];
      to_status := d.status;
    when 'clear_flag' then
      allowed_from := array['published', 'archived']::public.editorial_status[];
      to_status := d.status;
    when 'archive' then
      allowed_from := array['published']::public.editorial_status[];
      to_status := 'archived';
    else
      raise exception 'Unknown action %', p_action using errcode = 'CH422';
  end case;

  from_status := d.status;
  if not from_status = any (allowed_from) then
    raise exception 'Cannot % a draft that is %', p_action, d.status
      using errcode = 'CH422';
  end if;
  if p_action = 'approve' and not d.gate_passes then
    raise exception 'This draft has not passed the gate' using errcode = 'CH422';
  end if;
  if p_action in ('reject', 'retract', 'clear_flag')
    and coalesce(btrim(p_reason), '') = '' then
    raise exception 'A reason is required to %', p_action using errcode = 'CH422';
  end if;
  if p_action = 'retract' and d.retraction_status = 'retracted' then
    raise exception 'This story is already retracted' using errcode = 'CH422';
  end if;
  if p_action = 'clear_flag' and d.retraction_status <> 'flagged' then
    raise exception 'This story is not flagged' using errcode = 'CH422';
  end if;

  update public.drafts
  set
    status = to_status,
    approved_at = case
      when p_action = 'approve' then now()
      when p_action in ('hold', 'reject', 'reopen') then null
      else approved_at
    end,
    retraction_status = case
      when p_action = 'retract' then 'retracted'::public.retraction_status
      when p_action = 'clear_flag' then 'clear'::public.retraction_status
      else retraction_status
    end,
    retraction_note = case
      when p_action = 'retract' then btrim(p_reason)
      when p_action = 'clear_flag' then null
      else retraction_note
    end,
    flagged_at = case
      when p_action = 'clear_flag' then null
      else flagged_at
    end,
    cleared_flag_reason = case
      when p_action = 'retract' then null
      when p_action = 'clear_flag' then d.retraction_note
      else cleared_flag_reason
    end
  where id = p_draft_id
  returning * into d;

  -- Source text that is not public domain is kept 14 days after approve or
  -- reject. Holding or reopening a draft cancels any pending purge countdown.
  update public.candidates
  set text_purge_after = case
    when p_action in ('approve', 'reject') then now() + interval '14 days'
    when p_action in ('reopen', 'hold') then null
    else text_purge_after
  end
  where id = d.candidate_id;

  insert into public.decisions (draft_id, action, from_status, to_status, reason, editor_id)
  values (
    p_draft_id,
    p_action,
    from_status,
    to_status,
    nullif(btrim(p_reason), ''),
    auth.uid()
  );

  return d;
end;
$$;

create or replace function public.flag_story(p_draft_id uuid, p_reason text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  d public.drafts;
  v_reason text := left(btrim(coalesce(p_reason, '')), 1000);
begin
  if v_reason = '' then
    raise exception 'A flag needs a reason' using errcode = 'CH422';
  end if;
  select * into d from public.drafts where id = p_draft_id for update;
  if not found then
    raise exception 'No draft with id %', p_draft_id using errcode = 'CH404';
  end if;
  if d.status not in ('published', 'archived') then
    raise exception 'Only published stories are flagged' using errcode = 'CH422';
  end if;
  if d.retraction_status <> 'clear'
    or d.cleared_flag_reason is not distinct from v_reason then
    return false;
  end if;
  update public.drafts
  set retraction_status = 'flagged',
    retraction_note = v_reason,
    flagged_at = now()
  where id = p_draft_id;
  return true;
end;
$$;

create index if not exists candidates_source_id_idx
  on public.candidates (source_id);
create index if not exists candidates_fetched_at_idx
  on public.candidates (fetched_at);
create index if not exists ai_ledger_candidate_id_idx
  on public.ai_ledger (candidate_id);
create index if not exists ai_ledger_run_id_idx
  on public.ai_ledger (run_id);
create index if not exists drafts_flagged_idx
  on public.drafts (flagged_at desc)
  where retraction_status = 'flagged';

alter policy pipeline_all on public.pipeline_runs
  using (job in ('nightly', 'sweep'))
  with check (job in ('nightly', 'sweep'));

revoke all on all sequences in schema public from public, anon, authenticated;
grant usage, select on sequence public.pipeline_runs_id_seq
  to chairside_pipeline, chairside_publisher;
grant usage, select on sequence public.ai_ledger_id_seq
  to chairside_pipeline;
