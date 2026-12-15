/// The adapter for each kind of source.
library;

import '../sources/source_config.dart';
import 'adapter.dart';
import 'clinical_trials_adapter.dart';
import 'europe_pmc_adapter.dart';
import 'fda_approvals_adapter.dart';
import 'feed_adapter.dart';
import 'govuk_search_adapter.dart';
import 'pubmed_adapter.dart';

/// Returns the adapter that reads [kind].
SourceAdapter adapterFor(AdapterKind kind) => switch (kind) {
  AdapterKind.feed => const FeedAdapter(),
  AdapterKind.fdaApprovalsTable => const FdaApprovalsAdapter(),
  AdapterKind.pubmed => const PubmedAdapter(),
  AdapterKind.europePmc => const EuropePmcAdapter(),
  AdapterKind.clinicalTrials => const ClinicalTrialsAdapter(),
  AdapterKind.govukSearch => const GovukSearchAdapter(),
};
