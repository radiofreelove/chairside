import 'dart:io';

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_pipeline/chairside_pipeline.dart';
import 'package:test/test.dart';

/// Reads every `create type public.<name> as enum (...)` in the desk
/// migrations.
Map<String, List<String>> _sqlEnums() {
  final sql = Directory('../../supabase/migrations')
      .listSync()
      .whereType<File>()
      .where((file) => file.path.endsWith('.sql'))
      .map((file) => file.readAsStringSync())
      .join('\n');
  final pattern = RegExp(
    r'create type public\.(\w+) as enum \(([^)]*)\)',
    caseSensitive: false,
  );
  return {
    for (final match in pattern.allMatches(sql))
      match[1]!: [
        for (final value in RegExp(r"'((?:[^']|'')*)'").allMatches(match[2]!))
          value[1]!.replaceAll("''", "'"),
      ],
  };
}

void main() {
  final sql = _sqlEnums();
  final dart = <String, List<String>>{
    'cancer_tag': [for (final v in CancerTag.values) v.wire],
    'evidence_stage': [for (final v in EvidenceStage.values) v.wire],
    'jurisdiction': [for (final v in Jurisdiction.values) v.wire],
    'approval_pathway': [for (final v in ApprovalPathway.values) v.wire],
    'editorial_status': [for (final v in EditorialStatus.values) v.wire],
    'retraction_status': [for (final v in RetractionStatus.values) v.wire],
    'source_authority': [for (final v in SourceAuthority.values) v.wire],
    'license_tier': [for (final v in LicenseTier.values) v.wire],
    'source_lane': [for (final v in SourceLane.values) v.wire],
    'candidate_status': [for (final v in CandidateStatus.values) v.wire],
  };

  test('every database enum has a Dart counterpart', () {
    expect(sql.keys.toSet(), dart.keys.toSet());
  });

  for (final MapEntry(key: name, value: values) in dart.entries) {
    test('$name matches the migration value for value, in order', () {
      expect(sql[name], values);
    });
  }

  test('the counts the rules depend on hold', () {
    expect(sql['cancer_tag'], hasLength(13));
    expect(sql['evidence_stage'], hasLength(6));
    expect(sql['jurisdiction'], hasLength(5));
    expect(sql['approval_pathway'], hasLength(3));
  });
}
