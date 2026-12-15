-- The editorial desk: triggers and functions.

-- updated_at on every change.
create function private.touch_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger touch_updated_at before update on public.sources
  for each row execute function private.touch_updated_at();
create trigger touch_updated_at before update on public.candidates
  for each row execute function private.touch_updated_at();
create trigger touch_updated_at before update on public.drafts
  for each row execute function private.touch_updated_at();
create trigger touch_updated_at before update on public.editions
  for each row execute function private.touch_updated_at();

-- The audit log: one row per insert, update and delete, in the same
-- transaction. Source text is left out, so purging it from candidates
-- leaves no copy behind.
create function private.write_audit()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  old_row jsonb := case when tg_op in ('UPDATE', 'DELETE') then to_jsonb(old) end;
  new_row jsonb := case when tg_op in ('INSERT', 'UPDATE') then to_jsonb(new) end;
  row_id text;
begin
  if tg_table_name = 'candidates' then
    old_row := old_row - 'public_text' - 'registry_metadata';
    new_row := new_row - 'public_text' - 'registry_metadata';
  end if;
  row_id := coalesce(new_row, old_row) ->> case tg_table_name
    when 'editions' then 'edition_date'
    when 'editors' then 'user_id'
    when 'draft_ratings' then 'draft_id'
    else 'id'
  end;
  insert into public.audit_log (actor, table_name, row_id, action, old_row, new_row)
  values (
    coalesce(auth.uid()::text, session_user::text),
    tg_table_name,
    row_id,
    lower(tg_op),
    old_row,
    new_row
  );
  return null;
end;
$$;

create trigger write_audit after insert or update or delete on public.sources
  for each row execute function private.write_audit();
create trigger write_audit after insert or update or delete on public.candidates
  for each row execute function private.write_audit();
create trigger write_audit after insert or update or delete on public.drafts
  for each row execute function private.write_audit();
create trigger write_audit after insert or update or delete on public.decisions
  for each row execute function private.write_audit();
create trigger write_audit after insert or update or delete on public.editions
  for each row execute function private.write_audit();
create trigger write_audit after insert or update or delete on public.draft_ratings
  for each row execute function private.write_audit();
create trigger write_audit after insert or update or delete on public.editors
  for each row execute function private.write_audit();

-- Records that are never changed once written.
create function private.refuse_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception '% is append-only', tg_table_name using errcode = 'CH403';
end;
$$;

create trigger append_only before update or delete on public.audit_log
  for each row execute function private.refuse_change();
create trigger append_only before update or delete on public.decisions
  for each row execute function private.refuse_change();
create trigger append_only before update or delete on public.ai_ledger
  for each row execute function private.refuse_change();

-- Moves a draft from one editorial status to another.
--
-- Only an editor with aal2 may call it. expected_updated_at must equal the
-- draft's updated_at, so two people (or two tabs) never overwrite each
-- other. Every call writes a decision row and the audit log in the same
-- transaction. Errors: CH401 not an editor, CH404 no such draft, CH409 the
-- draft changed since it was read, CH422 the move is not allowed.
create function public.transition_draft(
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
  if not public.is_editor() then
    raise exception 'Only an editor with a second factor can do this'
      using errcode = 'CH401';
  end if;

  select * into d from public.drafts where id = p_draft_id for update;
  if not found then
    raise exception 'No draft with id %', p_draft_id using errcode = 'CH404';
  end if;
  if d.updated_at is distinct from p_expected_updated_at then
    raise exception 'The draft changed since it was opened; reload it'
      using errcode = 'CH409';
  end if;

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
      allowed_from := array['published']::public.editorial_status[];
      to_status := 'published';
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
  if p_action in ('reject', 'retract') and coalesce(btrim(p_reason), '') = '' then
    raise exception 'A reason is required to %', p_action using errcode = 'CH422';
  end if;
  if p_action = 'retract' and d.retraction_status = 'retracted' then
    raise exception 'This story is already retracted' using errcode = 'CH422';
  end if;

  update public.drafts
  set
    status = to_status,
    approved_at = case
      when p_action = 'approve' then now()
      when to_status = 'needs_review' then null
      else approved_at
    end,
    retraction_status = case
      when p_action = 'retract' then 'retracted'::public.retraction_status
      else retraction_status
    end
  where id = p_draft_id
  returning * into d;

  -- Source text that is not public domain is kept 14 days after a decision.
  update public.candidates
  set text_purge_after = case
    when p_action in ('approve', 'reject') then now() + interval '14 days'
    when p_action = 'reopen' then null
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

-- The owner's rating of a draft during shadow mode.
create function public.rate_draft(p_draft_id uuid, p_rating integer, p_notes text default null)
returns public.draft_ratings
language plpgsql
security definer
set search_path = ''
as $$
declare
  r public.draft_ratings;
begin
  if not public.is_editor() then
    raise exception 'Only an editor with a second factor can do this'
      using errcode = 'CH401';
  end if;
  insert into public.draft_ratings (draft_id, rated_by, rating, notes)
  values (p_draft_id, auth.uid(), p_rating, nullif(btrim(p_notes), ''))
  on conflict (draft_id, rated_by) do update
    set rating = excluded.rating, notes = excluded.notes, rated_at = now()
  returning * into r;
  return r;
end;
$$;

-- Removes stored source text that is past its purge date, unless the source
-- is public domain. The nightly run calls it. Returns how many candidates
-- were purged.
create function public.purge_expired_source_text()
returns integer
language sql
security definer
set search_path = ''
as $$
  with purged as (
    update public.candidates
    set public_text = null, registry_metadata = null
    where text_purge_after <= now()
      and license_tier <> 'public_domain'
      and (public_text is not null or registry_metadata is not null)
    returning 1
  )
  select count(*)::integer from purged;
$$;

-- Gemini spend recorded so far in the calendar month (UTC) of p_at.
create function public.ai_spend_month_to_date_micros(p_at timestamptz default now())
returns bigint
language sql
stable
set search_path = ''
as $$
  select coalesce(sum(cost_micros), 0)::bigint
  from public.ai_ledger
  where created_at >= (date_trunc('month', p_at at time zone 'UTC') at time zone 'UTC')
    and created_at < (
      (date_trunc('month', p_at at time zone 'UTC') + interval '1 month') at time zone 'UTC'
    );
$$;

revoke all on function public.transition_draft(uuid, text, timestamptz, text) from public, anon;
revoke all on function public.rate_draft(uuid, integer, text) from public, anon;
revoke all on function public.purge_expired_source_text() from public, anon, authenticated;
revoke all on function public.ai_spend_month_to_date_micros(timestamptz) from public, anon;
revoke all on function private.touch_updated_at() from public;
revoke all on function private.write_audit() from public;
revoke all on function private.refuse_change() from public;

grant execute on function public.transition_draft(uuid, text, timestamptz, text) to authenticated;
grant execute on function public.rate_draft(uuid, integer, text) to authenticated;
grant execute on function public.purge_expired_source_text() to chairside_pipeline;
grant execute on function public.ai_spend_month_to_date_micros(timestamptz)
  to authenticated, chairside_pipeline;
