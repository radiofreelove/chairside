/// The shared brain of Chairside.
///
/// Wire models, signature checks, spend math, editorial rules, design tokens,
/// the reader state machine, and code generation all live here. Nothing in
/// this library touches the network.
library;

export 'src/crypto/ed25519.dart';
export 'src/crypto/edition_verifier.dart';
export 'src/crypto/encoding.dart';
export 'src/enums/evidence_labels.dart';
export 'src/enums/wire_enums.dart';
export 'src/model/calendar_date.dart';
export 'src/model/edition.dart';
export 'src/model/edition_format_exception.dart';
export 'src/model/json_object.dart';
export 'src/model/signed_edition_envelope.dart';
export 'src/model/story.dart';
export 'src/model/wire_patterns.dart';
export 'src/spend/gemini_cost.dart';
export 'src/spend/spend_caps.dart';
