-- Secondary and partial indexes for studies and pipeline_runs so every hot
-- lookup, pending queue sort, purge sweep, and run-log query avoids full table
-- scans and temporary B-tree sorts.
CREATE INDEX IF NOT EXISTS idx_studies_doi_lower
  ON studies(lower(doi))
  WHERE doi IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_studies_pmid
  ON studies(pmid)
  WHERE pmid IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_studies_nct_decision
  ON studies(nct, pipeline_status, decision_at)
  WHERE nct IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_studies_pending_order
  ON studies(pipeline_status, published_on DESC, cluster_key ASC)
  WHERE source_text IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_studies_unpurged_due
  ON studies(coalesce(decision_at, source_fetched_at))
  WHERE source_text IS NOT NULL AND license_tier != 'public_domain';

CREATE INDEX IF NOT EXISTS idx_pipeline_runs_job_started
  ON pipeline_runs(job_type, started_at DESC, run_id, status);

CREATE INDEX IF NOT EXISTS idx_pipeline_runs_job_status_finished
  ON pipeline_runs(job_type, status, finished_at);

CREATE INDEX IF NOT EXISTS idx_pipeline_runs_started_at
  ON pipeline_runs(started_at);
