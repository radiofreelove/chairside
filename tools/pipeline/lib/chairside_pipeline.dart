/// Chairside's editorial pipeline: reads public sources, screens and checks
/// them, and prepares candidates for drafting. It never publishes.
///
/// See docs/editorial-pipeline.md.
library;

export 'src/adapters/adapter.dart';
export 'src/adapters/adapters.dart';
export 'src/adapters/clinical_trials_adapter.dart';
export 'src/adapters/europe_pmc_adapter.dart';
export 'src/adapters/fda_approvals_adapter.dart';
export 'src/adapters/feed_adapter.dart';
export 'src/adapters/govuk_search_adapter.dart';
export 'src/adapters/pubmed_adapter.dart';
export 'src/desk_enums.dart';
export 'src/fetched_item.dart';
export 'src/intake.dart';
export 'src/integrity/integrity.dart';
export 'src/net/address_policy.dart';
export 'src/net/io_transport.dart';
export 'src/net/safe_fetch.dart';
export 'src/registry/ct_study.dart';
export 'src/screen/oncology_terms.dart';
export 'src/screen/screener.dart';
export 'src/sources/source_config.dart';
export 'src/text/html_text.dart';
