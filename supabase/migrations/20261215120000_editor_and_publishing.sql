-- The Editor and publishing (Phase 4).
--
-- Adds what the Editor, the publish job and the weekly retraction sweep
-- need, without loosening anything earlier migrations lock down:
-- - Editors edit drafts, correct published stories, ask for a redraft and
--   queue editions, all through functions that check aal2 and the allow
--   list, use optimistic concurrency and write the decisions and audit log.
-- - The publish job signs in as its own role, chairside_publisher. It reads
--   the desk and can only mark a queued edition published or failed.
-- - The weekly sweep, as chairside_pipeline, can only raise a retraction
--   flag on a published story. Only an editor retracts or clears it.
-- See docs/editor-desk.md and docs/operations.md.

-- New columns.
alter table public.candidates
  add column editor_note text
    check (editor_note is null or btrim(editor_note) <> '');

alter table public.drafts
  add column retraction_note text,
  add column flagged_at timestamptz;

alter table public.editions
  add column requested_story_ids uuid[]
    check (
      requested_story_ids is null
      or cardinality(requested_story_ids) between 1 and 6
    ),
  add column requested_at timestamptz,
  add column requested_by uuid,
  add column publish_started_at timestamptz,
  add column last_error text;

-- An edition is queued by an editor. The publish job claims it
-- (publishing), then marks it published or failed. The editor can cancel
-- it before the job claims it. While the job holds it, the editor cannot
-- change it, so what is signed is what was queued.
alter table public.editions drop constraint editions_status_check;
alter table public.editions alter column status set default 'queued';
alter table public.editions add constraint editions_status_check
  check (status in ('queued', 'publishing', 'published', 'failed', 'cancelled'));
alter table public.editions add constraint editions_queued_has_stories_check
  check (status not in ('queued', 'publishing') or requested_story_ids is not null);
alter table public.editions add constraint editions_publishing_started_check
  check (status <> 'publishing' or publish_started_at is not null);
alter table public.editions add constraint editions_published_check
  check (status <> 'published' or published_at is not null);

alter table public.decisions drop constraint decisions_action_check;
alter table public.decisions add constraint decisions_action_check
  check (action in (
    'approve', 'hold', 'reject', 'reopen', 'retract', 'archive',
    'edit', 'correct', 'redraft', 'clear_flag', 'publish'
  ));

-- The text and classification fields an editor may change, read from JSON.
-- Raises CH422 naming the first field that is missing or of the wrong type.
create function private.draft_text_from_json(p_text jsonb)
returns table (
  cancer_tag public.cancer_tag,
  evidence_stage public.evidence_stage,
  jurisdiction public.jurisdiction,
  approval_pathway public.approval_pathway,
  is_supportive_care boolean,
  badge text,
  headline text,
  why_it_matters text,
  layer_two_body text,
  study_context text,
  glossary jsonb
)
language plpgsql
immutable
set search_path = ''
as $$
declare
  key text;
begin
  if jsonb_typeof(p_text) is distinct from 'object' then
    raise exception 'The draft text must be a JSON object' using errcode = 'CH422';
  end if;
  foreach key in array array['cancer_tag', 'evidence_stage', 'jurisdiction',
    'approval_pathway', 'badge', 'headline', 'why_it_matters', 'layer_two_body',
    'study_context']
  loop
    if jsonb_typeof(p_text -> key) is distinct from 'string'
      or btrim(p_text ->> key) = '' then
      raise exception 'The draft field % must be text', key using errcode = 'CH422';
    end if;
  end loop;
  if jsonb_typeof(p_text -> 'is_supportive_care') is distinct from 'boolean' then
    raise exception 'The draft field is_supportive_care must be true or false'
      using errcode = 'CH422';
  end if;
  if jsonb_typeof(p_text -> 'glossary') is distinct from 'array' then
    raise exception 'The draft field glossary must be a list' using errcode = 'CH422';
  end if;
  begin
    return query select
      (p_text ->> 'cancer_tag')::public.cancer_tag,
      (p_text ->> 'evidence_stage')::public.evidence_stage,
      (p_text ->> 'jurisdiction')::public.jurisdiction,
      (p_text ->> 'approval_pathway')::public.approval_pathway,
      (p_text -> 'is_supportive_care')::boolean,
      p_text ->> 'badge',
      p_text ->> 'headline',
      p_text ->> 'why_it_matters',
      p_text ->> 'layer_two_body',
      p_text ->> 'study_context',
      p_text -> 'glossary';
  exception when invalid_text_representation then
    raise exception 'A draft field holds a value outside its fixed list'
      using errcode = 'CH422';
  end;
end;
$$;

-- The rule results the Editor computed for edited text, read from JSON.
create function private.draft_check_from_json(p_check jsonb)
returns table (
  findings jsonb,
  code_scores jsonb,
  final_scores jsonb,
  composite integer,
  gate_passes boolean,
  gate_reasons text[]
)
language plpgsql
immutable
set search_path = ''
as $$
begin
  if jsonb_typeof(p_check) is distinct from 'object'
    or jsonb_typeof(p_check -> 'findings') is distinct from 'array'
    or jsonb_typeof(p_check -> 'code_scores') is distinct from 'object'
    or jsonb_typeof(p_check -> 'final_scores') is distinct from 'object'
    or jsonb_typeof(p_check -> 'composite') is distinct from 'number'
    or jsonb_typeof(p_check -> 'gate_passes') is distinct from 'boolean'
    or jsonb_typeof(p_check -> 'gate_reasons') is distinct from 'array' then
    raise exception 'The check results are incomplete' using errcode = 'CH422';
  end if;
  return query select
    p_check -> 'findings',
    p_check -> 'code_scores',
    p_check -> 'final_scores',
    (p_check ->> 'composite')::integer,
    (p_check -> 'gate_passes')::boolean,
    array(select jsonb_array_elements_text(p_check -> 'gate_reasons'));
end;
$$;

-- Raises CH401 unless the caller is an active editor with aal2.
create function private.require_editor()
returns void
language plpgsql
stable
set search_path = ''
as $$
begin
  if not public.is_editor() then
    raise exception 'Only an editor with a second factor can do this'
      using errcode = 'CH401';
  end if;
end;
$$;

-- Locks a draft for change and checks it has not changed since it was read.
create function private.lock_draft(p_draft_id uuid, p_expected_updated_at timestamptz)
returns public.drafts
language plpgsql
set search_path = ''
as $$
declare
  d public.drafts;
begin
  select * into d from public.drafts where id = p_draft_id for update;
  if not found then
    raise exception 'No draft with id %', p_draft_id using errcode = 'CH404';
  end if;
  if d.updated_at is distinct from p_expected_updated_at then
    raise exception 'The draft changed since it was opened; reload it'
      using errcode = 'CH409';
  end if;
  return d;
end;
$$;

-- Editorial status moves, as before, plus two for the retraction sweep:
-- retract now also accepts a story the sweep flagged and records the reason,
-- and clear_flag returns a flagged story to clear with a reason.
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
      when to_status = 'needs_review' then null
      else approved_at
    end,
    retraction_status = case
      when p_action = 'retract' then 'retracted'::public.retraction_status
      when p_action = 'clear_flag' then 'clear'::public.retraction_status
      else retraction_status
    end,
    retraction_note = case
      when p_action in ('retract', 'clear_flag') then btrim(p_reason)
      else retraction_note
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

-- Saves an editor's changes to a draft waiting for review or held, with the
-- rule results the Editor computed for the new text. The publish job runs
-- every rule again before anything is signed, so a wrong result here can
-- delay a story but never publish a failing one.
create function public.edit_draft(
  p_draft_id uuid,
  p_expected_updated_at timestamptz,
  p_text jsonb,
  p_check jsonb
)
returns public.drafts
language plpgsql
security definer
set search_path = ''
as $$
declare
  d public.drafts;
  t record;
  c record;
begin
  perform private.require_editor();
  d := private.lock_draft(p_draft_id, p_expected_updated_at);
  if d.status not in ('needs_review', 'held') then
    raise exception 'Only a draft waiting for review or held can be edited; this one is %',
      d.status using errcode = 'CH422';
  end if;
  select * into t from private.draft_text_from_json(p_text);
  select * into c from private.draft_check_from_json(p_check);

  update public.drafts
  set
    cancer_tag = t.cancer_tag,
    evidence_stage = t.evidence_stage,
    jurisdiction = t.jurisdiction,
    approval_pathway = t.approval_pathway,
    is_supportive_care = t.is_supportive_care,
    badge = t.badge,
    headline = t.headline,
    why_it_matters = t.why_it_matters,
    layer_two_body = t.layer_two_body,
    study_context = t.study_context,
    glossary = t.glossary,
    findings = c.findings,
    code_scores = c.code_scores,
    final_scores = c.final_scores,
    composite = c.composite,
    gate_passes = c.gate_passes,
    gate_reasons = c.gate_reasons
  where id = p_draft_id
  returning * into d;

  insert into public.decisions (draft_id, action, from_status, to_status, editor_id)
  values (p_draft_id, 'edit', d.status, d.status, auth.uid());
  return d;
end;
$$;

-- Adds or changes the correction note on a published story, and optionally
-- its text. Readers see it when the edition holding the story is published
-- again (queue_edition with the same date).
create function public.correct_story(
  p_draft_id uuid,
  p_expected_updated_at timestamptz,
  p_correction_note text,
  p_text jsonb default null,
  p_check jsonb default null
)
returns public.drafts
language plpgsql
security definer
set search_path = ''
as $$
declare
  d public.drafts;
  t record;
  c record;
begin
  perform private.require_editor();
  d := private.lock_draft(p_draft_id, p_expected_updated_at);
  if d.status <> 'published' or d.retraction_status = 'retracted' then
    raise exception 'Only a published story that is not retracted can be corrected'
      using errcode = 'CH422';
  end if;
  if coalesce(btrim(p_correction_note), '') = '' then
    raise exception 'A correction needs a note for readers' using errcode = 'CH422';
  end if;
  if (p_text is null) <> (p_check is null) then
    raise exception 'Changed text needs its check results' using errcode = 'CH422';
  end if;

  if p_text is not null then
    select * into t from private.draft_text_from_json(p_text);
    select * into c from private.draft_check_from_json(p_check);
    if not c.gate_passes then
      raise exception 'The corrected text does not pass the gate' using errcode = 'CH422';
    end if;
    update public.drafts
    set
      cancer_tag = t.cancer_tag,
      evidence_stage = t.evidence_stage,
      jurisdiction = t.jurisdiction,
      approval_pathway = t.approval_pathway,
      is_supportive_care = t.is_supportive_care,
      badge = t.badge,
      headline = t.headline,
      why_it_matters = t.why_it_matters,
      layer_two_body = t.layer_two_body,
      study_context = t.study_context,
      glossary = t.glossary,
      findings = c.findings,
      code_scores = c.code_scores,
      final_scores = c.final_scores,
      composite = c.composite,
      gate_passes = c.gate_passes,
      gate_reasons = c.gate_reasons
    where id = p_draft_id;
  end if;

  update public.drafts
  set correction_note = btrim(p_correction_note)
  where id = p_draft_id
  returning * into d;

  insert into public.decisions (draft_id, action, from_status, to_status, reason, editor_id)
  values (p_draft_id, 'correct', d.status, d.status, btrim(p_correction_note), auth.uid());
  return d;
end;
$$;

-- Sends a draft back to be written again. The draft is rejected with the
-- editor's note as the reason, and its candidate waits for the next nightly
-- run, which drafts a new version with the note in the prompt, under the
-- same daily limits and spend guard as every other draft.
create function public.request_redraft(
  p_draft_id uuid,
  p_expected_updated_at timestamptz,
  p_note text
)
returns public.drafts
language plpgsql
security definer
set search_path = ''
as $$
declare
  d public.drafts;
  from_status public.editorial_status;
  cand public.candidates;
begin
  perform private.require_editor();
  d := private.lock_draft(p_draft_id, p_expected_updated_at);
  from_status := d.status;
  if from_status not in ('needs_review', 'held') then
    raise exception 'Only a draft waiting for review or held can be redrafted; this one is %',
      d.status using errcode = 'CH422';
  end if;
  if coalesce(btrim(p_note), '') = '' then
    raise exception 'Say what the new draft should change' using errcode = 'CH422';
  end if;
  select * into cand from public.candidates where id = d.candidate_id for update;
  if cand.public_text is null and cand.registry_metadata is null then
    raise exception 'The source text has been purged, so it cannot be drafted again'
      using errcode = 'CH422';
  end if;
  if exists (
    select 1 from public.drafts
    where candidate_id = d.candidate_id and version > d.version
  ) then
    raise exception 'A newer draft of this study already exists' using errcode = 'CH422';
  end if;

  update public.drafts set status = 'rejected' where id = p_draft_id
  returning * into d;
  update public.candidates
  set
    status = 'awaiting_draft',
    editor_note = btrim(p_note),
    attempts = 0,
    last_error = null,
    text_purge_after = null
  where id = d.candidate_id;

  insert into public.decisions (draft_id, action, from_status, to_status, reason, editor_id)
  values (p_draft_id, 'redraft', from_status, 'rejected', btrim(p_note), auth.uid());
  return d;
end;
$$;

-- Whether a story may go into the edition for p_edition_date.
create function private.story_can_publish(d public.drafts, p_edition_date date)
returns boolean
language sql
immutable
set search_path = ''
as $$
  select d.gate_passes
    and d.retraction_status = 'clear'
    and (
      d.status = 'approved'
      or (d.status = 'published' and d.edition_date = p_edition_date)
    );
$$;

-- Whether a publish job is working on the edition now. A claim older than
-- 30 minutes is from a job that stopped (the job's time limit is 20), and
-- no longer holds the edition.
create function private.publish_in_progress(e public.editions)
returns boolean
language sql
stable
set search_path = ''
as $$
  select e.status = 'publishing' and e.publish_started_at > now() - interval '30 minutes';
$$;

-- Asks the publish job to publish an edition: the stories, in reading
-- order. Queuing a date that is already published publishes it again, for a
-- correction or an added story; it must then keep every story already
-- published that day that is not retracted. The publish job re-runs every
-- rule, including the six-story cap and the supportive-care reservation.
create function public.queue_edition(p_edition_date date, p_story_ids uuid[])
returns public.editions
language plpgsql
security definer
set search_path = ''
as $$
declare
  today date := (now() at time zone 'UTC')::date;
  latest date;
  story_id uuid;
  d public.drafts;
  e public.editions;
begin
  perform private.require_editor();
  if coalesce(cardinality(p_story_ids), 0) not between 1 and 6 then
    raise exception 'An edition holds 1 to 6 stories' using errcode = 'CH422';
  end if;
  if (select count(distinct x) from unnest(p_story_ids) x) <> cardinality(p_story_ids) then
    raise exception 'A story is listed twice' using errcode = 'CH422';
  end if;
  if p_edition_date is null or p_edition_date not between today - 1 and today + 1 then
    raise exception 'The edition date must be yesterday, today or tomorrow (UTC)'
      using errcode = 'CH422';
  end if;
  select max(edition_date) into latest from public.editions where published_at is not null;
  if latest is not null and p_edition_date < latest then
    raise exception 'An edition dated % is already published; readers would ignore an older one',
      latest using errcode = 'CH422';
  end if;

  select * into e from public.editions where edition_date = p_edition_date for update;
  if found and private.publish_in_progress(e) then
    raise exception 'The publish job is publishing this edition now; try again when it finishes'
      using errcode = 'CH409';
  end if;
  foreach story_id in array p_story_ids loop
    select * into d from public.drafts where id = story_id;
    if not found then
      raise exception 'No draft with id %', story_id using errcode = 'CH404';
    end if;
    if not private.story_can_publish(d, p_edition_date) then
      raise exception 'Story % cannot go into this edition (it is %, retraction %, gate %)',
        story_id, d.status, d.retraction_status,
        case when d.gate_passes then 'passed' else 'failed' end
        using errcode = 'CH422';
    end if;
    if exists (
      select 1 from public.editions
      where status in ('queued', 'publishing') and edition_date <> p_edition_date
        and story_id = any (requested_story_ids)
    ) then
      raise exception 'Story % is already queued for another edition', story_id
        using errcode = 'CH422';
    end if;
  end loop;
  if exists (
    select 1 from public.drafts
    where edition_date = p_edition_date and status = 'published'
      and retraction_status <> 'retracted' and not (id = any (p_story_ids))
  ) then
    raise exception 'Publishing this date again must keep every story already published in it'
      using errcode = 'CH422';
  end if;

  insert into public.editions (edition_date, status, requested_story_ids, requested_at, requested_by)
  values (p_edition_date, 'queued', p_story_ids, now(), auth.uid())
  on conflict (edition_date) do update
    set status = 'queued',
      requested_story_ids = excluded.requested_story_ids,
      requested_at = excluded.requested_at,
      requested_by = excluded.requested_by,
      publish_started_at = null,
      last_error = null
  returning * into e;
  return e;
end;
$$;

-- Withdraws a queued edition before the publish job runs.
create function public.cancel_queued_edition(p_edition_date date)
returns public.editions
language plpgsql
security definer
set search_path = ''
as $$
declare
  e public.editions;
begin
  perform private.require_editor();
  select * into e from public.editions where edition_date = p_edition_date for update;
  if found and private.publish_in_progress(e) then
    raise exception 'The publish job is publishing this edition now' using errcode = 'CH409';
  end if;
  if not found or e.status not in ('queued', 'publishing', 'failed') then
    raise exception 'No queued edition for %', p_edition_date using errcode = 'CH422';
  end if;
  update public.editions
  set
    status = case when published_at is null then 'cancelled' else 'published' end,
    requested_story_ids = null,
    requested_at = null,
    requested_by = null,
    publish_started_at = null,
    last_error = null
  where edition_date = p_edition_date
  returning * into e;
  return e;
end;
$$;

-- The publish job's role. Migrations create it without a password; the
-- owner turns on login (docs/setup/accounts.md).
do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'chairside_publisher') then
    create role chairside_publisher nologin noinherit;
  end if;
end
$$;

grant usage on schema public to chairside_publisher;
grant select on public.sources, public.candidates, public.drafts, public.decisions,
  public.editions to chairside_publisher;
grant select, insert, update on public.pipeline_runs to chairside_publisher;

create policy publisher_read on public.sources
  for select to chairside_publisher using (true);
create policy publisher_read on public.candidates
  for select to chairside_publisher using (true);
create policy publisher_read on public.drafts
  for select to chairside_publisher using (true);
create policy publisher_read on public.decisions
  for select to chairside_publisher using (true);
create policy publisher_read on public.editions
  for select to chairside_publisher using (true);
create policy publisher_runs on public.pipeline_runs
  for all to chairside_publisher
  using (job = 'publish') with check (job = 'publish');

-- The publish job claims a queued edition before it checks and signs it.
-- From then until it marks the edition published or failed, the editor
-- cannot change or cancel it. An edition older than the one readers have
-- is refused: the app keeps the newest edition it has seen.
create function public.start_publishing(p_edition_date date)
returns public.editions
language plpgsql
security definer
set search_path = ''
as $$
declare
  e public.editions;
  latest date;
begin
  select * into e from public.editions where edition_date = p_edition_date for update;
  if not found or e.status <> 'queued' then
    raise exception 'The edition for % is not queued', p_edition_date using errcode = 'CH422';
  end if;
  select max(edition_date) into latest from public.editions
  where published_at is not null and edition_date <> p_edition_date;
  if latest is not null and p_edition_date < latest then
    raise exception 'An edition dated % is already published; readers would ignore an older one',
      latest using errcode = 'CH422';
  end if;
  update public.editions
  set status = 'publishing', publish_started_at = now(), last_error = null
  where edition_date = p_edition_date
  returning * into e;
  return e;
end;
$$;

-- Records that the edition for p_edition_date is live and verified. Called
-- by the publish job only after it has re-run every rule, signed, deployed,
-- read the file back from the public address and verified it. p_story_ids
-- must be exactly the queued stories in the queued order.
create function public.mark_edition_published(
  p_edition_date date,
  p_story_ids uuid[],
  p_retracted_ids uuid[],
  p_key_id text,
  p_payload_sha256 text,
  p_published_at timestamptz
)
returns public.editions
language plpgsql
security definer
set search_path = ''
as $$
declare
  e public.editions;
  d public.drafts;
  story_id uuid;
begin
  select * into e from public.editions where edition_date = p_edition_date for update;
  if not found or e.status <> 'publishing' then
    raise exception 'The edition for % is not being published', p_edition_date
      using errcode = 'CH422';
  end if;
  if e.requested_story_ids is distinct from p_story_ids then
    raise exception 'The stories differ from the ones queued' using errcode = 'CH409';
  end if;
  foreach story_id in array p_story_ids loop
    select * into d from public.drafts where id = story_id for update;
    if not found or not private.story_can_publish(d, p_edition_date) then
      raise exception 'Story % can no longer be published', story_id using errcode = 'CH409';
    end if;
    if d.status = 'approved' then
      insert into public.decisions (draft_id, action, from_status, to_status, editor_id)
      values (story_id, 'publish', 'approved', 'published', e.requested_by);
    end if;
  end loop;

  update public.drafts
  set
    status = 'published',
    published_at = coalesce(published_at, p_published_at),
    edition_date = p_edition_date
  where id = any (p_story_ids);
  update public.candidates
  set text_purge_after = now() + interval '14 days'
  where id in (select candidate_id from public.drafts where id = any (p_story_ids));

  update public.editions
  set
    status = 'published',
    story_ids = p_story_ids,
    retracted_ids = coalesce(p_retracted_ids, '{}'),
    key_id = p_key_id,
    payload_sha256 = p_payload_sha256,
    published_at = p_published_at,
    requested_story_ids = null,
    requested_at = null,
    requested_by = null,
    publish_started_at = null,
    last_error = null
  where edition_date = p_edition_date
  returning * into e;
  return e;
end;
$$;

-- Records that publishing the edition failed, with the reason the Editor
-- shows. The edition stays as requested so the editor can fix and queue it
-- again; whatever was live before stays live. Also used for an older queued
-- edition that a newer one replaced, and for a claim left by a job that
-- stopped.
create function public.mark_edition_failed(p_edition_date date, p_error text)
returns public.editions
language plpgsql
security definer
set search_path = ''
as $$
declare
  e public.editions;
begin
  update public.editions
  set status = 'failed', publish_started_at = null,
    last_error = left(coalesce(nullif(btrim(p_error), ''), 'Unknown error'), 2000)
  where edition_date = p_edition_date and status in ('queued', 'publishing')
  returning * into e;
  if not found then
    raise exception 'The edition for % is not queued', p_edition_date using errcode = 'CH422';
  end if;
  return e;
end;
$$;

-- The weekly sweep's one write: flags a published story whose source shows
-- a retraction, withdrawal or stopped trial, for the editor to confirm.
-- Returns true when it raised a new flag, false when the story was already
-- flagged or retracted.
create function public.flag_story(p_draft_id uuid, p_reason text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  d public.drafts;
begin
  if coalesce(btrim(p_reason), '') = '' then
    raise exception 'A flag needs a reason' using errcode = 'CH422';
  end if;
  select * into d from public.drafts where id = p_draft_id for update;
  if not found then
    raise exception 'No draft with id %', p_draft_id using errcode = 'CH404';
  end if;
  if d.status not in ('published', 'archived') then
    raise exception 'Only published stories are flagged' using errcode = 'CH422';
  end if;
  if d.retraction_status <> 'clear' then
    return false;
  end if;
  update public.drafts
  set retraction_status = 'flagged', retraction_note = left(btrim(p_reason), 1000),
    flagged_at = now()
  where id = p_draft_id;
  return true;
end;
$$;

revoke all on function private.draft_text_from_json(jsonb) from public;
revoke all on function private.draft_check_from_json(jsonb) from public;
revoke all on function private.require_editor() from public;
revoke all on function private.lock_draft(uuid, timestamptz) from public;
revoke all on function private.story_can_publish(public.drafts, date) from public;
revoke all on function private.publish_in_progress(public.editions) from public;

revoke all on function public.edit_draft(uuid, timestamptz, jsonb, jsonb) from public, anon;
revoke all on function public.correct_story(uuid, timestamptz, text, jsonb, jsonb) from public, anon;
revoke all on function public.request_redraft(uuid, timestamptz, text) from public, anon;
revoke all on function public.queue_edition(date, uuid[]) from public, anon;
revoke all on function public.cancel_queued_edition(date) from public, anon;
revoke all on function public.start_publishing(date) from public, anon, authenticated;
revoke all on function public.mark_edition_published(date, uuid[], uuid[], text, text, timestamptz)
  from public, anon, authenticated;
revoke all on function public.mark_edition_failed(date, text) from public, anon, authenticated;
revoke all on function public.flag_story(uuid, text) from public, anon, authenticated;

grant execute on function public.edit_draft(uuid, timestamptz, jsonb, jsonb) to authenticated;
grant execute on function public.correct_story(uuid, timestamptz, text, jsonb, jsonb) to authenticated;
grant execute on function public.request_redraft(uuid, timestamptz, text) to authenticated;
grant execute on function public.queue_edition(date, uuid[]) to authenticated;
grant execute on function public.cancel_queued_edition(date) to authenticated;
grant execute on function public.start_publishing(date) to chairside_publisher;
grant execute on function public.mark_edition_published(date, uuid[], uuid[], text, text, timestamptz)
  to chairside_publisher;
grant execute on function public.mark_edition_failed(date, text) to chairside_publisher;
grant execute on function public.flag_story(uuid, text) to chairside_pipeline;
