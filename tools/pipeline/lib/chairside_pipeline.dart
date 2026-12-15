/// Chairside's editorial pipeline: reads public sources, screens and checks
/// them, and drafts stories with Gemini for the editor. The nightly run
/// never publishes; the separate publish job (bin/publish.dart, its own
/// database role) publishes only what the editor queued.
///
/// See docs/editorial-pipeline.md and docs/editor-desk.md.
library;

export 'src/adapters/adapter.dart';
export 'src/adapters/adapters.dart';
export 'src/adapters/clinical_trials_adapter.dart';
export 'src/adapters/europe_pmc_adapter.dart';
export 'src/adapters/fda_approvals_adapter.dart';
export 'src/adapters/feed_adapter.dart';
export 'src/adapters/govuk_search_adapter.dart';
export 'src/adapters/pubmed_adapter.dart';
export 'src/ai/batch_runner.dart';
export 'src/ai/candidate_record.dart';
export 'src/ai/drafting.dart';
export 'src/ai/envelope.dart';
export 'src/ai/fact_check.dart';
export 'src/ai/json_reading.dart';
export 'src/ai/ledger.dart';
export 'src/ai/prompts.dart';
export 'src/ai/steps.dart';
export 'src/ai/triage.dart';
export 'src/desk/desk.dart';
export 'src/desk/memory_desk.dart';
export 'src/desk/postgres_desk.dart';
export 'src/desk_enums.dart';
export 'src/fetched_item.dart';
export 'src/intake.dart';
export 'src/integrity/integrity.dart';
export 'src/integrity/recheck.dart';
export 'src/net/address_policy.dart';
export 'src/net/io_transport.dart';
export 'src/net/safe_fetch.dart';
export 'src/nightly.dart';
export 'src/publish/credits.dart';
export 'src/publish/edition_build.dart';
export 'src/publish/publish_desk.dart';
export 'src/publish/publish_job.dart';
export 'src/publish/signing.dart';
export 'src/registry/ct_study.dart';
export 'src/screen/oncology_terms.dart';
export 'src/screen/screener.dart';
export 'src/sources/source_config.dart';
export 'src/sweep.dart';
export 'src/text/html_text.dart';
