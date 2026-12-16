/// Small formatting helpers shared by the screens.
library;

import 'package:chairside_model/chairside_model.dart';

/// A UTC time as "2026-12-15 14:07 UTC".
String utcTime(DateTime? time) {
  if (time == null) return 'never';
  final t = time.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} '
      '${two(t.hour)}:${two(t.minute)} UTC';
}

/// Millionths of a dollar as "$12.34".
String dollars(int micros) {
  final cents = (micros / 10000).round();
  final whole = cents ~/ 100;
  final rest = (cents % 100).toString().padLeft(2, '0');
  return '\$$whole.$rest';
}

/// A status as words: "needs review", "held".
String statusWords(EditorialStatus status) => status.wire.replaceAll('_', ' ');

/// An evidence stage as words.
String stageWords(EvidenceStage stage) => switch (stage) {
  EvidenceStage.regulatoryDecision => 'Regulatory decision',
  EvidenceStage.clinicalGuideline => 'Clinical guideline',
  EvidenceStage.phase3Trial => 'Phase 3 trial',
  EvidenceStage.phase2Trial => 'Phase 2 trial',
  EvidenceStage.systematicReview => 'Systematic review',
  EvidenceStage.safetyNotice => 'Safety notice',
};

/// Today's date in UTC, the calendar editions use.
CalendarDate todayUtc([DateTime? now]) =>
    CalendarDate.ofUtc(now ?? DateTime.now().toUtc());
