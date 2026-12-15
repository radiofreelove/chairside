-- The editorial desk: types and tables.
--
-- Enum values must match packages/chairside_model/lib/src/enums.dart
-- exactly; tools/pipeline/test/schema_parity_test.dart checks this.
-- Security (roles, grants, row-level security) is in the next migration.

create type public.cancer_tag as enum (
  'Breast',
  'Lung',
  'Colorectal & GI',
  'Blood & Marrow',
  'Prostate',
  'Gynecologic',
  'Melanoma',
  'Kidney & Bladder',
  'Brain & CNS',
  'Head & Neck',
  'Sarcoma',
  'Other & Multi-Cancer',
  'Supportive Care'
);

create type public.evidence_stage as enum (
  'regulatory_decision',
  'clinical_guideline',
  'phase3_trial',
  'phase2_trial',
  'systematic_review',
  'safety_notice'
);

create type public.jurisdiction as enum (
  'us',
  'eu',
  'uk',
  'canada',
  'international'
);

create type public.approval_pathway as enum ('regular', 'accelerated', 'none');

create type public.editorial_status as enum (
  'needs_review',
  'held',
  'approved',
  'published',
  'rejected',
  'archived'
);

create type public.retraction_status as enum (
  'clear',
  'flagged',
  'retracted',
  'withdrawn'
);

create type public.source_authority as enum (
  'us_fda',
  'peer_reviewed_journal',
  'nci_society',
  'secondary'
);

-- What text from a source may be sent to a model and kept.
create type public.license_tier as enum (
  'public_domain',
  'open_access',
  'abstract_only'
);

create type public.source_lane as enum (
  'regulators',
  'literature',
  'trial_registry',
  'institutes'
);

-- Where a candidate is in the nightly pipeline.
create type public.candidate_status as enum (
  'filtered_out',
  'quarantined',
  'awaiting_triage',
  'not_news',
  'awaiting_draft',
  'drafted',
  'failed'
);

-- Source definitions (from config/sources.json) and fetch health.
create table public.sources (
  id text primary key check (id ~ '^[a-z0-9]+(?:_[a-z0-9]+)*$'),
  name text not null check (btrim(name) <> ''),
  lane public.source_lane not null,
  authority public.source_authority not null,
  license_tier public.license_tier not null,
  url text not null check (url ~ '^https://[^\s/?#]+'),
  enabled boolean not null default true,
  last_attempt_at timestamptz,
  last_success_at timestamptz,
  last_error_at timestamptz,
  last_error text,
  last_item_count integer check (last_item_count >= 0),
  consecutive_failures integer not null default 0
    check (consecutive_failures >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Fetched items. A candidate the prefilter drops keeps only its URL key,
-- title and reason, so the same URL is never fetched into the desk twice.
create table public.candidates (
  id uuid primary key default gen_random_uuid(),
  source_id text not null references public.sources (id),
  url text not null check (url ~ '^https://[^\s/?#]+'),
  url_key text not null unique check (url_key ~ '^url:[0-9a-f]{64}$'),
  cluster_key text,
  title text not null check (btrim(title) <> ''),
  publisher text,
  published_on date,
  doi text check (doi ~ '^10\.\d{4,9}/\S+$'),
  nct text check (nct ~ '^NCT\d{8}$'),
  pmid text check (pmid ~ '^[1-9]\d{0,8}$'),
  publication_types text[] not null default '{}',
  license_tier public.license_tier not null,
  -- Public text the model may read. Purged after text_purge_after unless
  -- the source is public domain.
  public_text text,
  registry_metadata text,
  status public.candidate_status not null,
  status_reason text,
  integrity jsonb not null default '{}'::jsonb,
  triage jsonb,
  attempts integer not null default 0 check (attempts between 0 and 3),
  last_error text,
  text_purge_after timestamptz,
  fetched_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (status <> 'filtered_out' or public_text is null)
);

create index candidates_status_idx on public.candidates (status);
create index candidates_cluster_key_idx on public.candidates (cluster_key);
create index candidates_purge_idx on public.candidates (text_purge_after)
  where public_text is not null or registry_metadata is not null;

-- Model drafts with every rule result and score. A draft's id becomes the
-- story id when it is published, so it stays stable across corrections.
create table public.drafts (
  id uuid primary key default gen_random_uuid(),
  candidate_id uuid not null references public.candidates (id),
  version integer not null default 1 check (version >= 1),
  cancer_tag public.cancer_tag not null,
  evidence_stage public.evidence_stage not null,
  jurisdiction public.jurisdiction not null,
  approval_pathway public.approval_pathway not null,
  is_supportive_care boolean not null,
  badge text not null,
  headline text not null,
  why_it_matters text not null,
  layer_two_body text not null,
  study_context text not null,
  glossary jsonb not null default '[]'::jsonb
    check (jsonb_typeof(glossary) = 'array'),
  primary_source jsonb not null check (jsonb_typeof(primary_source) = 'object'),
  correction_note text,
  findings jsonb not null default '[]'::jsonb
    check (jsonb_typeof(findings) = 'array'),
  code_scores jsonb not null check (jsonb_typeof(code_scores) = 'object'),
  model_scores jsonb check (jsonb_typeof(model_scores) = 'object'),
  final_scores jsonb not null check (jsonb_typeof(final_scores) = 'object'),
  composite integer not null check (composite between 0 and 100),
  gate_passes boolean not null,
  gate_reasons text[] not null default '{}',
  fact_check jsonb check (jsonb_typeof(fact_check) = 'array'),
  fact_check_flags integer check (fact_check_flags >= 0),
  prompt_version text not null,
  model text not null,
  status public.editorial_status not null default 'needs_review',
  retraction_status public.retraction_status not null default 'clear',
  approved_at timestamptz,
  published_at timestamptz,
  edition_date date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (candidate_id, version),
  check (status <> 'approved' or approved_at is not null),
  check (status not in ('approved', 'published') or gate_passes)
);

create index drafts_status_idx on public.drafts (status);
create index drafts_edition_date_idx on public.drafts (edition_date);

-- Every editorial decision, with who and when. Written only by
-- public.transition_draft.
create table public.decisions (
  id bigint generated always as identity primary key,
  draft_id uuid not null references public.drafts (id),
  action text not null
    check (action in ('approve', 'hold', 'reject', 'reopen', 'retract', 'archive')),
  from_status public.editorial_status not null,
  to_status public.editorial_status not null,
  reason text,
  editor_id uuid not null,
  created_at timestamptz not null default now()
);

create index decisions_draft_idx on public.decisions (draft_id);

-- Assembled editions (Phase 4 fills these in).
create table public.editions (
  edition_date date primary key,
  story_ids uuid[] not null default '{}'
    check (cardinality(story_ids) <= 6),
  retracted_ids uuid[] not null default '{}',
  key_id text check (key_id ~ '^\d{4}-(0[1-9]|1[0-2])$'),
  payload_sha256 text check (payload_sha256 ~ '^[0-9a-f]{64}$'),
  status text not null default 'assembled'
    check (status in ('assembled', 'published', 'failed')),
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- One row per Gemini call. Insert only.
create table public.ai_ledger (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  run_id bigint,
  job text not null
    check (job in ('triage', 'draft', 'fact_check', 'smoke', 'editor_request')),
  model text not null,
  model_version text,
  prompt_tokens integer not null check (prompt_tokens >= 0),
  output_tokens integer not null check (output_tokens >= 0),
  thinking_tokens integer not null default 0 check (thinking_tokens >= 0),
  cost_micros bigint not null check (cost_micros >= 0),
  is_batch boolean not null,
  batch_name text,
  candidate_id uuid references public.candidates (id),
  ok boolean not null
);

create index ai_ledger_created_at_idx on public.ai_ledger (created_at);

-- One row per pipeline run, for the desk's Health screen.
create table public.pipeline_runs (
  id bigint generated always as identity primary key,
  job text not null check (job in ('nightly', 'sweep', 'publish')),
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  status text not null default 'running'
    check (status in ('running', 'succeeded', 'stopped', 'failed')),
  stop_reason text,
  counts jsonb not null default '{}'::jsonb
    check (jsonb_typeof(counts) = 'object'),
  spend_micros bigint not null default 0 check (spend_micros >= 0),
  github_run_id text
);

-- The owner's ratings of draft samples during shadow mode.
create table public.draft_ratings (
  draft_id uuid not null references public.drafts (id),
  rated_by uuid not null,
  rating integer not null check (rating between 1 and 5),
  notes text,
  rated_at timestamptz not null default now(),
  primary key (draft_id, rated_by)
);

-- Append-only record of every change. Written only by the audit trigger.
create table public.audit_log (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  actor text not null,
  table_name text not null,
  row_id text not null,
  action text not null check (action in ('insert', 'update', 'delete')),
  old_row jsonb,
  new_row jsonb
);

create index audit_log_row_idx on public.audit_log (table_name, row_id);

-- The editor allow list.
create table public.editors (
  user_id uuid primary key references auth.users (id) on delete cascade,
  email text not null check (position('@' in email) > 1),
  active boolean not null default true,
  added_at timestamptz not null default now()
);
