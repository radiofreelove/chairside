import 'dart:convert';
import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:crypto/crypto.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

/// The words that instruct a model, and the shape of the answer it must give.
@immutable
final class PromptContract {
  /// Creates a contract.
  const PromptContract({
    required this.name,
    required this.text,
    required this.schema,
  });

  /// The name and version, such as `draft.v1`.
  final String name;

  /// The instructions.
  final String text;

  /// The JSON schema of the answer.
  final Map<String, Object?> schema;

  /// The name with a fingerprint of the words and the schema.
  ///
  /// It is stored with every story, so a change to a prompt can be traced.
  String get stamp {
    final hash = sha256.convert(utf8.encode('$text\n${jsonEncode(schema)}'));
    return '$name+${'$hash'.substring(0, 12)}';
  }
}

/// The four contracts that the pipeline works with.
@immutable
final class PromptContracts {
  /// Creates a set of contracts.
  const PromptContracts({
    required this.triage,
    required this.draft,
    required this.quoteAudit,
    required this.editorialAudit,
  });

  /// Reads the prompts in [folder].
  factory PromptContracts.load(String folder) {
    PromptContract read(String name, Map<String, Object?> schema) =>
        PromptContract(
          name: name,
          text: File(p.join(folder, '$name.md')).readAsStringSync(),
          schema: schema,
        );
    return PromptContracts(
      triage: read('triage.v1', _triage),
      draft: read('draft.v1', _draft),
      quoteAudit: read('audit_quotes.v1', _quoteAudit),
      editorialAudit: read('audit_editorial.v1', _editorialAudit),
    );
  }

  /// Sorts candidates.
  final PromptContract triage;

  /// Writes a story card.
  final PromptContract draft;

  /// Checks each claim against the source.
  final PromptContract quoteAudit;

  /// Looks for spin.
  final PromptContract editorialAudit;
}

const _text = <String, Object?>{'type': 'string'};
const _yesOrNo = <String, Object?>{'type': 'boolean'};
const _score = <String, Object?>{
  'type': 'integer',
  'minimum': 0,
  'maximum': maxAxisScore,
};

Map<String, Object?> _object(Map<String, Object?> fields) => {
  'type': 'object',
  'properties': fields,
  'required': [...fields.keys],
  'additionalProperties': false,
};

Map<String, Object?> _list(Object items, {int? min, int? max}) => {
  'type': 'array',
  'items': items,
  'minItems': ?min,
  'maxItems': ?max,
};

Map<String, Object?> _oneOf(Iterable<String> choices) => {
  'type': 'string',
  'enum': [...choices],
};

final _scores = _object(const {
  'evidence_stage': _score,
  'patient_relevance': _score,
  'clarity': _score,
  'constructive_hope': _score,
});

final _triage = _object({
  'is_patient_news': _yesOrNo,
  'evidence_stage': _oneOf(EvidenceStage.values.map((stage) => stage.wire)),
  'approval_pathway': _oneOf(
    ApprovalPathway.values.map((pathway) => pathway.wire),
  ),
  'jurisdiction': _oneOf(Jurisdiction.values.map((place) => place.wire)),
  'cancer_tag': _oneOf(CancerTag.values.map((tag) => tag.wire)),
  'is_supportive_care': _yesOrNo,
  'reason': _text,
});

final _draft = _object({
  'badge_topic': _text,
  'headline': _text,
  'why_it_matters': _text,
  'key_takeaways': _list(
    _object(const {'label': _text, 'text': _text}),
    min: 2,
    max: 3,
  ),
  'how_it_works': _text,
  'whats_missing': _text,
  'glossary': _list(
    _object(const {'term': _text, 'definition': _text}),
    max: 4,
  ),
  'self_scores': _scores,
});

/// The story fields that the quote auditor goes through.
const auditedFields = {
  'headline',
  'why_it_matters',
  'key_takeaways',
  'how_it_works',
  'whats_missing',
};

final _quoteAudit = _object({
  'claims': _list(
    _object({
      'field': _oneOf(auditedFields),
      'category': _oneOf(ClaimCategory.values.map((kind) => kind.wire)),
      'claim': _text,
      'source_quote': _text,
      'supported': _yesOrNo,
    }),
    min: 1,
  ),
});

final _editorialAudit = _object({
  'pass': _yesOrNo,
  'no_spin_or_overstatement': _yesOrNo,
  'primary_vs_secondary_honest': _yesOrNo,
  'harms_and_limits_disclosed': _yesOrNo,
  'no_medical_advice': _yesOrNo,
  'axios_vox_plain_clarity': _yesOrNo,
  'scores': _scores,
  'blocking_issues': _list(_text),
});
