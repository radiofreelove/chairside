/// Chairside's editorial rules as code: the prefilter, freshness and
/// deduplication before drafting; field limits, language and grounding
/// checks on drafts; scoring, the gate, one shared assessment of a story,
/// and edition assembly.
///
/// See docs/editorial-rules.md. Every rule has passing and failing tests.
/// This package depends only on chairside_model.
library;

export 'src/assessment.dart';
export 'src/dedupe.dart';
export 'src/draft.dart';
export 'src/editions.dart';
export 'src/endpoints.dart';
export 'src/findings.dart';
export 'src/freshness.dart';
export 'src/grounding.dart';
export 'src/language.dart';
export 'src/limits.dart';
export 'src/numbers.dart';
export 'src/passage.dart';
export 'src/prefilter.dart';
export 'src/scoring.dart';
export 'src/sha256.dart';
export 'src/text.dart';
