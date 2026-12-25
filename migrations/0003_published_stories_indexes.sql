-- Secondary and partial indexes for published_stories so daily quote-scrub
-- purges, waiting-queue lookups, rehearsal listings, retraction sweeps, and
-- corrections queries avoid archive-wide scans and unnecessary temporary sorts.
CREATE INDEX IF NOT EXISTS idx_published_stories_unscrubbed_quotes
  ON published_stories(cluster_key)
  WHERE json_type(audit_json, '$.quotes') IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_published_stories_cluster_mode
  ON published_stories(
    cluster_key,
    retraction_status,
    json_extract(audit_json, '$.mode')
  );

CREATE INDEX IF NOT EXISTS idx_published_stories_mode_date_asc
  ON published_stories(
    json_extract(audit_json, '$.mode'),
    edition_date ASC,
    story_id ASC
  );

CREATE INDEX IF NOT EXISTS idx_published_stories_mode_date_desc
  ON published_stories(
    json_extract(audit_json, '$.mode'),
    edition_date DESC,
    story_id ASC
  );

CREATE INDEX IF NOT EXISTS idx_published_stories_corrections
  ON published_stories(json_extract(audit_json, '$.mode'), story_id ASC)
  WHERE correction_note IS NOT NULL;
