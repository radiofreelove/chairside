CREATE TABLE IF NOT EXISTS seen_urls (
  url_hash TEXT PRIMARY KEY,
  source_id TEXT NOT NULL,
  canonical_url TEXT NOT NULL,
  first_seen_at TEXT NOT NULL,
  status TEXT NOT NULL,           -- 'dropped_prefilter' | 'dropped_stale' | 'accepted' | 'duplicate_study'
  drop_reason TEXT
);
CREATE INDEX IF NOT EXISTS idx_seen_urls_first_seen ON seen_urls(first_seen_at);

CREATE TABLE IF NOT EXISTS studies (
  cluster_key TEXT PRIMARY KEY,   -- 'doi:...' | 'nct:...' | 'pmid:...' | 'url:...'
  primary_source_id TEXT NOT NULL,
  authority TEXT NOT NULL,
  license_tier TEXT NOT NULL,
  primary_url TEXT NOT NULL,
  title TEXT NOT NULL,
  published_on TEXT NOT NULL,
  doi TEXT,
  nct TEXT,
  pmid TEXT,
  source_text TEXT,               -- Cleared after 14 days when license_tier != 'public_domain'
  registry_metadata_json TEXT,
  source_fetched_at TEXT NOT NULL,
  integrity_status TEXT NOT NULL, -- 'clear' | 'retracted' | 'terminated' | 'quarantined' | 'unavailable'
  pipeline_status TEXT NOT NULL,  -- 'pending' | 'not_news' | 'rejected' | 'quarantined' | 'approved' | 'published'
  decision_at TEXT,
  source_text_purged_at TEXT
);
CREATE INDEX IF NOT EXISTS idx_studies_status ON studies(pipeline_status, authority);
CREATE INDEX IF NOT EXISTS idx_studies_purge ON studies(license_tier, decision_at, source_text_purged_at);

CREATE TABLE IF NOT EXISTS published_stories (
  story_id TEXT PRIMARY KEY,      -- Lowercase UUID
  cluster_key TEXT NOT NULL REFERENCES studies(cluster_key),
  edition_date TEXT NOT NULL,
  story_json TEXT NOT NULL,
  audit_json TEXT NOT NULL,       -- Auditor #1 quotes + Auditor #2 verdict + prompt SHA-256 stamps
  composite_score INTEGER NOT NULL,
  is_supportive_care INTEGER NOT NULL,
  retraction_status TEXT NOT NULL DEFAULT 'clear', -- 'clear' | 'flagged' | 'retracted' | 'withdrawn'
  retracted_at TEXT,
  correction_note TEXT,
  updated_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_published_date ON published_stories(edition_date);
CREATE INDEX IF NOT EXISTS idx_published_retract ON published_stories(retraction_status, retracted_at);

CREATE TABLE IF NOT EXISTS editions (
  edition_date TEXT PRIMARY KEY,
  published_at TEXT NOT NULL,
  key_id TEXT NOT NULL,
  story_count INTEGER NOT NULL,
  payload_sha256 TEXT NOT NULL,
  envelope_json TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS ai_spend_ledger (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  utc_month TEXT NOT NULL,        -- 'YYYY-MM'
  utc_day TEXT NOT NULL,          -- 'YYYY-MM-DD'
  run_id TEXT NOT NULL,
  provider TEXT NOT NULL,         -- 'google_gemini'
  stage TEXT NOT NULL,            -- 'triage' | 'draft' | 'repair' | 'smoke'
  model_id TEXT NOT NULL,         -- 'gemini-helium'
  thinking_level TEXT NOT NULL,   -- 'low' | 'medium'
  store_flag INTEGER NOT NULL CHECK (store_flag = 0),
  input_tokens INTEGER NOT NULL,
  output_tokens INTEGER NOT NULL,
  thought_tokens INTEGER NOT NULL,
  billable_output_tokens INTEGER NOT NULL,
  cost_micro_usd INTEGER NOT NULL,
  status TEXT NOT NULL,           -- 'completed' | 'incomplete' | 'api_error'
  created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_ai_spend_month ON ai_spend_ledger(utc_month);
CREATE INDEX IF NOT EXISTS idx_ai_spend_day ON ai_spend_ledger(utc_day);

CREATE TABLE IF NOT EXISTS neuron_ledger (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  utc_day TEXT NOT NULL,          -- 'YYYY-MM-DD'
  run_id TEXT NOT NULL,
  stage TEXT NOT NULL,            -- 'audit_quotes' | 'audit_editorial' | 'smoke'
  model_id TEXT NOT NULL,
  input_tokens INTEGER NOT NULL,
  output_tokens INTEGER NOT NULL,
  neurons_used INTEGER NOT NULL,
  created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_neuron_day ON neuron_ledger(utc_day);

CREATE TABLE IF NOT EXISTS source_health (
  source_id TEXT PRIMARY KEY,
  last_attempted_at TEXT NOT NULL,
  last_succeeded_at TEXT,
  consecutive_failures INTEGER NOT NULL DEFAULT 0,
  last_item_count INTEGER NOT NULL DEFAULT 0,
  last_error TEXT
);

CREATE TABLE IF NOT EXISTS pipeline_runs (
  run_id TEXT PRIMARY KEY,
  job_type TEXT NOT NULL,         -- 'daily' | 'sweep' | 'override' | 'watchdog'
  started_at TEXT NOT NULL,
  finished_at TEXT,
  status TEXT NOT NULL,           -- 'running' | 'succeeded' | 'stopped_budget' | 'failed'
  counts_json TEXT NOT NULL,
  gemini_micro_usd INTEGER NOT NULL DEFAULT 0,
  workers_ai_neurons INTEGER NOT NULL DEFAULT 0,
  error_summary TEXT
);
