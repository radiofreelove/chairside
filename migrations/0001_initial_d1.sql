CREATE TABLE IF NOT EXISTS seen_urls (
  url_hash TEXT PRIMARY KEY,
  source_id TEXT NOT NULL,
  canonical_url TEXT NOT NULL,
  first_seen_at TEXT NOT NULL,
  status TEXT NOT NULL,
  drop_reason TEXT
);
CREATE INDEX IF NOT EXISTS idx_seen_urls_first_seen ON seen_urls(first_seen_at);

CREATE TABLE IF NOT EXISTS candidates (
  cluster_key TEXT PRIMARY KEY,
  stream TEXT NOT NULL,
  source_id TEXT NOT NULL,
  url TEXT NOT NULL,
  title TEXT NOT NULL,
  published_on TEXT NOT NULL,
  source_text TEXT,
  license_tier TEXT NOT NULL,
  retry_count INTEGER NOT NULL DEFAULT 0,
  pipeline_status TEXT NOT NULL,
  decision_at TEXT,
  source_text_purged_at TEXT
);
CREATE INDEX IF NOT EXISTS idx_candidates_status ON candidates(pipeline_status);

CREATE TABLE IF NOT EXISTS lifelines (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  category TEXT NOT NULL,
  kids_only INTEGER NOT NULL DEFAULT 0,
  tagline TEXT NOT NULL,
  what_it_actually_is TEXT NOT NULL,
  who_really_qualifies TEXT NOT NULL,
  the_catch TEXT NOT NULL,
  apply_minutes INTEGER NOT NULL,
  url TEXT NOT NULL,
  closed_regex_json TEXT,
  live_status TEXT NOT NULL DEFAULT 'verify_on_site',
  status_note TEXT NOT NULL,
  consecutive_fetch_failures INTEGER NOT NULL DEFAULT 0,
  last_checked_at TEXT NOT NULL,
  retired_at TEXT
);

CREATE TABLE IF NOT EXISTS published_items (
  item_id TEXT PRIMARY KEY,
  item_kind TEXT NOT NULL,
  edition_date TEXT NOT NULL,
  item_json TEXT NOT NULL,
  a2ui_surface_json TEXT NOT NULL,
  audit_json TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'active',
  updated_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_published_status_date ON published_items(status, edition_date);
CREATE INDEX IF NOT EXISTS idx_published_items_edition_date ON published_items(edition_date DESC);

CREATE TABLE IF NOT EXISTS audio_assets (
  clip_id TEXT PRIMARY KEY,
  reset_id TEXT NOT NULL,
  version INTEGER NOT NULL DEFAULT 1,
  sha256 TEXT NOT NULL,
  filename TEXT NOT NULL,
  bytes INTEGER NOT NULL,
  duration_seconds INTEGER NOT NULL,
  voice_id TEXT NOT NULL,
  transcript_sha256 TEXT NOT NULL,
  uploaded_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS audio_asset_hashes (
  filename TEXT PRIMARY KEY,
  blake3_hash TEXT NOT NULL,
  bytes INTEGER NOT NULL,
  sha256 TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS corrections_ledger (
  id TEXT PRIMARY KEY,
  target_id TEXT NOT NULL,
  target_title TEXT,
  action_kind TEXT NOT NULL,
  public_note TEXT NOT NULL,
  created_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS editions (
  edition_date TEXT PRIMARY KEY,
  published_at TEXT NOT NULL,
  key_id TEXT NOT NULL,
  payload_sha256 TEXT NOT NULL,
  envelope_json TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_editions_published_at ON editions(published_at DESC);

CREATE TABLE IF NOT EXISTS edition_asset_hashes (
  edition_date TEXT PRIMARY KEY,
  blake3_hash TEXT NOT NULL,
  bytes INTEGER NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS seed_meta (
  seed_key TEXT PRIMARY KEY,
  sha256 TEXT NOT NULL,
  row_count INTEGER NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS ai_spend_ledger (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  utc_month TEXT NOT NULL,
  utc_day TEXT NOT NULL,
  run_id TEXT NOT NULL,
  provider TEXT NOT NULL,
  stage TEXT NOT NULL,
  model_id TEXT NOT NULL,
  store_flag INTEGER NOT NULL CHECK (store_flag = 0),
  input_tokens INTEGER NOT NULL,
  output_tokens INTEGER NOT NULL,
  thought_tokens INTEGER NOT NULL,
  reserved_micro_usd INTEGER NOT NULL,
  cost_micro_usd INTEGER NOT NULL,
  status TEXT NOT NULL,
  created_at TEXT NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_spend_month ON ai_spend_ledger(utc_month);
CREATE INDEX IF NOT EXISTS idx_spend_day ON ai_spend_ledger(utc_day);

CREATE TABLE IF NOT EXISTS pipeline_runs (
  run_id TEXT PRIMARY KEY,
  job_type TEXT NOT NULL,
  started_at TEXT NOT NULL,
  finished_at TEXT,
  status TEXT NOT NULL,
  counts_json TEXT NOT NULL,
  gemini_micro_usd INTEGER NOT NULL DEFAULT 0,
  error_summary TEXT
);
