/// Optional reader emphasis perspective stored strictly on device.
enum PerspectiveLens {
  /// Balanced ordering for both chairs.
  bothChairs('both_chairs', 'Both chairs'),

  /// Emphasizes active treatment, trial stage, and visit questions first.
  inTreatment('in_treatment', 'In treatment'),

  /// Emphasizes caregiver logistics, policy drops, and household shields first.
  besideSomeone('beside_someone', 'Beside someone');

  const PerspectiveLens(this.wireValue, this.label);

  /// Wire JSON identifier.
  final String wireValue;

  /// Human-readable control label.
  final String label;

  /// Parses a lens identifier, defaulting to [bothChairs].
  static PerspectiveLens fromWire(String? value) {
    for (final lens in values) {
      if (lens.wireValue == value) return lens;
    }
    return bothChairs;
  }
}

/// Four-step evidence certainty ladder rendered by `EvidenceStageMeter`.
enum EvidenceStage {
  /// Early Phase 2 clinical trial.
  phase2('phase_2', 'Phase 2', 1),

  /// Randomized Phase 3 clinical trial.
  phase3Rct('phase_3_rct', 'Phase 3 RCT', 2),

  /// Systematic review or clinical practice guideline.
  guidelineReview('guideline_review', 'Guideline / Review', 3),

  /// Regulatory approval (FDA, EMA, or MHRA).
  approved('approved', 'Approved', 4);

  const EvidenceStage(this.wireValue, this.label, this.stepIndex);

  /// Wire JSON identifier.
  final String wireValue;

  /// Short display label.
  final String label;

  /// Ordinal step index (`1..4`).
  final int stepIndex;

  /// Parses a stage string, defaulting to [phase2].
  static EvidenceStage fromWire(String? value) {
    for (final stage in values) {
      if (stage.wireValue == value) return stage;
    }
    return phase2;
  }
}

/// Verified intake status of a US lifeline program.
enum LifelineLiveStatus {
  /// Program page indicated open intake.
  open('open', 'Open'),

  /// Waitlist or seasonal registration window.
  waitlistSeasonal('waitlist_seasonal', 'Waitlist / Seasonal'),

  /// Program page indicated paused or exhausted funding.
  paused('paused', 'Paused'),

  /// Default honest status when unverified or bot-challenged.
  verifyOnSite('verify_on_site', 'Verify on Site');

  const LifelineLiveStatus(this.wireValue, this.label);

  /// Wire JSON identifier.
  final String wireValue;

  /// Human-readable status pill label.
  final String label;

  /// Parses a status wire value, defaulting to [verifyOnSite].
  static LifelineLiveStatus fromWire(String? value) {
    for (final status in values) {
      if (status.wireValue == value) return status;
    }
    return verifyOnSite;
  }
}

/// A single Smart Brevity takeaway bullet.
final class StoryTakeaway {
  /// Creates a takeaway.
  const StoryTakeaway({required this.label, required this.text});

  /// Parses a takeaway from JSON.
  factory StoryTakeaway.fromJson(Map<String, Object?> json) => StoryTakeaway(
    label: json['label']! as String,
    text: json['text']! as String,
  );

  /// Short lead-in label (`<= 4` words).
  final String label;

  /// Single-sentence takeaway (`<= 22` words).
  final String text;

  /// Serializes this takeaway to JSON.
  Map<String, Object?> toJson() => {'label': label, 'text': text};
}

/// Inline plain-language glossary definition chip.
final class GlossaryEntry {
  /// Creates a glossary entry.
  const GlossaryEntry({required this.term, required this.definition});

  /// Parses a glossary entry from JSON.
  factory GlossaryEntry.fromJson(Map<String, Object?> json) => GlossaryEntry(
    term: json['term']! as String,
    definition: json['definition']! as String,
  );

  /// Short clinical or policy term.
  final String term;

  /// Plain-language definition.
  final String definition;

  /// Serializes this entry to JSON.
  Map<String, Object?> toJson() => {'term': term, 'definition': definition};
}

/// Published plain-language oncology research story.
final class ResearchStory {
  /// Creates a research story.
  const ResearchStory({
    required this.id,
    required this.badge,
    required this.headline,
    required this.whyItMatters,
    required this.evidenceStage,
    required this.takeaways,
    required this.howItWorks,
    required this.whatsMissing,
    required this.sourceUrl,
    required this.sourceCredit,
    required this.glossary,
    this.topicTags = const [],
    this.supportiveCare = false,
    this.caregiverRelevant = false,
    this.retracted = false,
    this.correctionNote,
    this.publishedDate,
  });

  /// Parses a story from JSON.
  factory ResearchStory.fromJson(Map<String, Object?> json) {
    final rawTakeaways = json['takeaways'] as List<Object?>? ?? const [];
    final rawGlossary = json['glossary'] as List<Object?>? ?? const [];
    final rawTags = json['topic_tags'] as List<Object?>? ?? const [];
    return ResearchStory(
      id: json['id']! as String,
      badge: json['badge']! as String,
      headline: json['headline']! as String,
      whyItMatters: json['why_it_matters']! as String,
      evidenceStage: EvidenceStage.fromWire(json['evidence_stage'] as String?),
      takeaways: rawTakeaways
          .map((e) => StoryTakeaway.fromJson(e! as Map<String, Object?>))
          .toList(growable: false),
      howItWorks: json['how_it_works']! as String,
      whatsMissing: json['whats_missing']! as String,
      sourceUrl: json['source_url']! as String,
      sourceCredit: json['source_credit'] as String? ?? '',
      glossary: rawGlossary
          .map((e) => GlossaryEntry.fromJson(e! as Map<String, Object?>))
          .toList(growable: false),
      topicTags: rawTags.map((e) => e! as String).toList(growable: false),
      supportiveCare: json['supportive_care'] as bool? ?? false,
      caregiverRelevant: json['caregiver_relevant'] as bool? ?? false,
      retracted: json['retracted'] as bool? ?? false,
      correctionNote: json['correction_note'] as String?,
      publishedDate: json['published_date'] as String?,
    );
  }

  /// Stable story identifier.
  final String id;

  /// Short category badge (`<= 12` words).
  final String badge;

  /// One-sentence headline (`<= 20` words).
  final String headline;

  /// Layer 1 summary (`<= 65` words, `<= 3` sentences).
  final String whyItMatters;

  /// Evidence certainty step.
  final EvidenceStage evidenceStage;

  /// Smart Brevity takeaway bullets (`2..3`).
  final List<StoryTakeaway> takeaways;

  /// Layer 2 study method summary (`<= 140` words, `<= 5` sentences).
  final String howItWorks;

  /// Layer 2 limitations summary (`<= 120` words, `<= 4` sentences).
  final String whatsMissing;

  /// Primary HTTPS source URL.
  final String sourceUrl;

  /// Attribution line required by license tier.
  final String sourceCredit;

  /// Optional inline glossary entries (`0..4`).
  final List<GlossaryEntry> glossary;

  /// Topic filter tags.
  final List<String> topicTags;

  /// Whether this story fills a supportive-care slot.
  final bool supportiveCare;

  /// Whether this story is emphasized for `beside_someone`.
  final bool caregiverRelevant;

  /// Whether a correction or live retraction blocked this story.
  final bool retracted;

  /// Public correction or retraction notice (`<= 80` words).
  final String? correctionNote;

  /// Calendar publication date (`YYYY-MM-DD`) when known.
  final String? publishedDate;

  /// Serializes this story to JSON.
  Map<String, Object?> toJson() => {
    'id': id,
    'badge': badge,
    'headline': headline,
    'why_it_matters': whyItMatters,
    'evidence_stage': evidenceStage.wireValue,
    'takeaways': takeaways.map((t) => t.toJson()).toList(growable: false),
    'how_it_works': howItWorks,
    'whats_missing': whatsMissing,
    'source_url': sourceUrl,
    'source_credit': sourceCredit,
    'glossary': glossary.map((g) => g.toJson()).toList(growable: false),
    'topic_tags': topicTags,
    'supportive_care': supportiveCare,
    'caregiver_relevant': caregiverRelevant,
    'retracted': retracted,
    if (correctionNote != null) 'correction_note': correctionNote,
    if (publishedDate != null) 'published_date': publishedDate,
  };
}

/// Twice-weekly practical policy or caregiver drop.
final class PracticalDrop {
  /// Creates a practical drop.
  const PracticalDrop({
    required this.id,
    required this.badge,
    required this.headline,
    required this.body,
    required this.skepticNote,
    required this.sourceUrl,
    this.retracted = false,
    this.correctionNote,
    this.publishedDate,
  });

  /// Parses a practical drop from JSON.
  factory PracticalDrop.fromJson(Map<String, Object?> json) => PracticalDrop(
    id: json['id']! as String,
    badge: json['badge']! as String,
    headline: json['headline']! as String,
    body: json['body']! as String,
    skepticNote: json['skeptic_note']! as String,
    sourceUrl: json['source_url']! as String,
    retracted: json['retracted'] as bool? ?? false,
    correctionNote: json['correction_note'] as String?,
    publishedDate: json['published_date'] as String?,
  );

  /// Stable drop identifier.
  final String id;

  /// Badge label (`<= 8` words).
  final String badge;

  /// Single-sentence headline (`<= 18` words).
  final String headline;

  /// Plain-language body (`<= 65` words).
  final String body;

  /// Caveat or state-limit note (`<= 35` words).
  final String skepticNote;

  /// Verified HTTPS source URL.
  final String sourceUrl;

  /// Whether an owner retraction removed this drop body.
  final bool retracted;

  /// Public retraction or correction note (`<= 80` words).
  final String? correctionNote;

  /// Calendar publication date (`YYYY-MM-DD`) when known.
  final String? publishedDate;

  /// Serializes this drop to JSON.
  Map<String, Object?> toJson() => {
    'id': id,
    'badge': badge,
    'headline': headline,
    'body': body,
    'skeptic_note': skepticNote,
    'source_url': sourceUrl,
    if (retracted) 'retracted': retracted,
    if (correctionNote != null) 'correction_note': correctionNote,
    if (publishedDate != null) 'published_date': publishedDate,
  };
}

/// Verified US nonprofit or public household assistance program.
final class LifelineProgram {
  /// Creates a lifeline program.
  const LifelineProgram({
    required this.id,
    required this.name,
    required this.category,
    required this.kidsOnly,
    required this.tagline,
    required this.whatItActuallyIs,
    required this.whoReallyQualifies,
    required this.theCatch,
    required this.applyMinutes,
    required this.url,
    required this.liveStatus,
    required this.statusNote,
  });

  /// Parses a lifeline program from JSON.
  factory LifelineProgram.fromJson(Map<String, Object?> json) =>
      LifelineProgram(
        id: json['id']! as String,
        name: json['name']! as String,
        category: json['category']! as String,
        kidsOnly: json['kids_only'] as bool? ?? false,
        tagline: json['tagline']! as String,
        whatItActuallyIs: json['what_it_actually_is']! as String,
        whoReallyQualifies: json['who_really_qualifies']! as String,
        theCatch: json['the_catch']! as String,
        applyMinutes: (json['apply_minutes']! as num).toInt(),
        url: json['url']! as String,
        liveStatus: LifelineLiveStatus.fromWire(json['live_status'] as String?),
        statusNote: json['status_note'] as String? ?? '',
      );

  /// Stable program identifier.
  final String id;

  /// Organization name.
  final String name;

  /// Category slug.
  final String category;

  /// Whether this entry stays hidden unless kids mode is enabled.
  final bool kidsOnly;

  /// Short summary tagline (`<= 14` words).
  final String tagline;

  /// Plain description (`<= 55` words).
  final String whatItActuallyIs;

  /// Eligibility summary (`<= 45` words).
  final String whoReallyQualifies;

  /// Mandatory honest limit (`<= 40` words).
  final String theCatch;

  /// Estimated application duration in minutes.
  final int applyMinutes;

  /// Verified `.org` or `.gov` HTTPS URL.
  final String url;

  /// Current watchdog-verified intake status.
  final LifelineLiveStatus liveStatus;

  /// Short human-readable status note.
  final String statusNote;

  /// Returns a copy with an updated status and note.
  LifelineProgram copyWith({
    LifelineLiveStatus? liveStatus,
    String? statusNote,
  }) => LifelineProgram(
    id: id,
    name: name,
    category: category,
    kidsOnly: kidsOnly,
    tagline: tagline,
    whatItActuallyIs: whatItActuallyIs,
    whoReallyQualifies: whoReallyQualifies,
    theCatch: theCatch,
    applyMinutes: applyMinutes,
    url: url,
    liveStatus: liveStatus ?? this.liveStatus,
    statusNote: statusNote ?? this.statusNote,
  );

  /// Serializes this program to JSON.
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'category': category,
    'kids_only': kidsOnly,
    'tagline': tagline,
    'what_it_actually_is': whatItActuallyIs,
    'who_really_qualifies': whoReallyQualifies,
    'the_catch': theCatch,
    'apply_minutes': applyMinutes,
    'url': url,
    'live_status': liveStatus.wireValue,
    'status_note': statusNote,
  };
}

/// CoreHaptics breath pacing configuration for a reset exercise.
final class HapticPattern {
  /// Creates a haptic pattern.
  const HapticPattern({
    required this.cycles,
    required this.inhaleMs,
    required this.topUpInhaleMs,
    this.holdMs = 0,
    required this.exhaleMs,
    required this.pauseMs,
    required this.intensityMilli,
  });

  /// Parses a haptic pattern from JSON.
  factory HapticPattern.fromJson(Map<String, Object?> json) => HapticPattern(
    cycles: (json['cycles']! as num).toInt(),
    inhaleMs: (json['inhale_ms']! as num).toInt(),
    topUpInhaleMs: (json['top_up_inhale_ms']! as num).toInt(),
    holdMs: (json['hold_ms'] as num?)?.toInt() ?? 0,
    exhaleMs: (json['exhale_ms']! as num).toInt(),
    pauseMs: (json['pause_ms']! as num).toInt(),
    intensityMilli: (json['intensity_milli']! as num).toInt(),
  );

  /// Number of breath cycles (`3..24`).
  final int cycles;

  /// Primary inhale duration in ms (`500..12000`).
  final int inhaleMs;

  /// Optional cyclic-sigh top-up inhale in ms (`0` or `500..12000`).
  final int topUpInhaleMs;

  /// Optional top-of-breath hold duration in ms (`0` or `500..12000`).
  final int holdMs;

  /// Exhale duration in ms (`500..12000`).
  final int exhaleMs;

  /// Quiet pause duration in ms (`0` or `500..12000`).
  final int pauseMs;

  /// Normalized CoreHaptics intensity multiplied by 1000 (`200..850`).
  final int intensityMilli;

  /// Total duration in seconds across all cycles.
  int get totalDurationSeconds =>
      ((cycles * (inhaleMs + topUpInhaleMs + holdMs + exhaleMs + pauseMs)) /
              1000)
          .round();

  /// Serializes this pattern to JSON.
  Map<String, Object?> toJson() => {
    'cycles': cycles,
    'inhale_ms': inhaleMs,
    'top_up_inhale_ms': topUpInhaleMs,
    'hold_ms': holdMs,
    'exhale_ms': exhaleMs,
    'pause_ms': pauseMs,
    'intensity_milli': intensityMilli,
  };
}

/// Metadata for a SHA-256-addressed mono `.m4a` reset audio clip.
final class ResetAudioAsset {
  /// Creates reset audio metadata.
  const ResetAudioAsset({
    required this.url,
    required this.sha256,
    required this.bytes,
    required this.durationSeconds,
    required this.voiceId,
  });

  /// Parses audio metadata from JSON.
  factory ResetAudioAsset.fromJson(Map<String, Object?> json) =>
      ResetAudioAsset(
        url: json['url']! as String,
        sha256: json['sha256']! as String,
        bytes: (json['bytes']! as num).toInt(),
        durationSeconds: (json['duration_seconds']! as num).toInt(),
        voiceId: json['voice_id']! as String,
      );

  /// Immutable HTTPS URL under `/audio/v1/`.
  final String url;

  /// 64-char lowercase hex SHA-256 digest.
  final String sha256;

  /// File length in bytes (`<= 1500000`).
  final int bytes;

  /// Duration in seconds (`<= 320`).
  final int durationSeconds;

  /// Gemini TTS voice label.
  final String voiceId;

  /// Serializes this asset metadata to JSON.
  Map<String, Object?> toJson() => {
    'url': url,
    'sha256': sha256,
    'bytes': bytes,
    'duration_seconds': durationSeconds,
    'voice_id': voiceId,
  };
}

/// A single spoken reset segment paired with trailing silence in milliseconds.
final class ResetTtsSegment {
  /// Creates a spoken segment with trailing silence duration [pauseMs].
  const ResetTtsSegment({required this.text, required this.pauseMs});

  /// Parses a segment from JSON.
  factory ResetTtsSegment.fromJson(Map<String, Object?> json) =>
      ResetTtsSegment(
        text: json['text']! as String,
        pauseMs: (json['pause_ms'] as num?)?.toInt() ?? 0,
      );

  /// Natural spoken text without pause tags or square brackets.
  final String text;

  /// Exact silence inserted after this spoken segment in milliseconds (`>= 0`).
  final int pauseMs;

  /// Serializes this segment to JSON.
  Map<String, Object?> toJson() => {'text': text, 'pause_ms': pauseMs};
}

/// Grounded situational reset exercise.
final class GroundedReset {
  /// Creates a grounded reset.
  const GroundedReset({
    required this.id,
    required this.situation,
    required this.title,
    required this.subtitle,
    required this.durationSeconds,
    required this.evidenceMechanism,
    required this.skepticNote,
    required this.citationUrl,
    required this.hapticPattern,
    required this.transcript,
    this.ttsSegments = const [],
    this.audio,
  });

  /// Parses a reset from JSON.
  factory GroundedReset.fromJson(Map<String, Object?> json) {
    final rawAudio = json['audio'];
    final rawSegments = json['tts_segments'];
    return GroundedReset(
      id: json['id']! as String,
      situation: json['situation']! as String,
      title: json['title']! as String,
      subtitle: json['subtitle']! as String,
      durationSeconds: (json['duration_seconds']! as num).toInt(),
      evidenceMechanism: json['evidence_mechanism']! as String,
      skepticNote: json['skeptic_note']! as String,
      citationUrl: json['citation_url']! as String,
      hapticPattern: HapticPattern.fromJson(
        json['haptic_pattern']! as Map<String, Object?>,
      ),
      transcript:
          (json['transcript'] ?? json['default_transcript'] ?? '') as String,
      ttsSegments: rawSegments is List<Object?>
          ? rawSegments
                .whereType<Map<Object?, Object?>>()
                .map(
                  (e) => ResetTtsSegment.fromJson(Map<String, Object?>.from(e)),
                )
                .toList(growable: false)
          : const [],
      audio: rawAudio is Map<String, Object?>
          ? ResetAudioAsset.fromJson(rawAudio)
          : null,
    );
  }

  /// Stable reset identifier.
  final String id;

  /// Situation slug.
  final String situation;

  /// Short title.
  final String title;

  /// Short subtitle.
  final String subtitle;

  /// Target duration in seconds.
  final int durationSeconds;

  /// Evidence mechanism identifier.
  final String evidenceMechanism;

  /// Plain honesty note naming study population limits.
  final String skepticNote;

  /// Crossref-verified DOI HTTPS URL.
  final String citationUrl;

  /// Dual-modality haptic and visual pacing curve.
  final HapticPattern hapticPattern;

  /// Verbatim spoken script transcript (`120..450` words).
  final String transcript;

  /// Structured spoken segments paired with exact silent breathing pauses.
  final List<ResetTtsSegment> ttsSegments;

  /// Optional signed audio attachment once synthesized.
  final ResetAudioAsset? audio;

  /// Serializes this reset to JSON.
  Map<String, Object?> toJson() => {
    'id': id,
    'situation': situation,
    'title': title,
    'subtitle': subtitle,
    'duration_seconds': durationSeconds,
    'evidence_mechanism': evidenceMechanism,
    'skeptic_note': skepticNote,
    'citation_url': citationUrl,
    'haptic_pattern': hapticPattern.toJson(),
    'transcript': transcript,
    if (ttsSegments.isNotEmpty)
      'tts_segments': ttsSegments
          .map((s) => s.toJson())
          .toList(growable: false),
    if (audio != null) 'audio': audio!.toJson(),
  };
}

/// One-tap boundary text script template.
final class BoundaryScript {
  /// Creates a boundary script.
  const BoundaryScript({
    required this.id,
    required this.category,
    required this.title,
    required this.promptHint,
    required this.body,
  });

  /// Parses a boundary script from JSON.
  factory BoundaryScript.fromJson(Map<String, Object?> json) => BoundaryScript(
    id: json['id']! as String,
    category: json['category']! as String,
    title: json['title']! as String,
    promptHint: json['prompt_hint']! as String,
    body: json['body']! as String,
  );

  /// Stable script ID.
  final String id;

  /// Category slug.
  final String category;

  /// Script display title.
  final String title;

  /// Short usage hint.
  final String promptHint;

  /// Template body supporting `[Name]`, `[Partner]`, and `[Day]`.
  final String body;

  /// Serializes this script to JSON.
  Map<String, Object?> toJson() => {
    'id': id,
    'category': category,
    'title': title,
    'prompt_hint': promptHint,
    'body': body,
  };
}

/// Five-minute non-medical partner conversation prompt.
final class StillUsPrompt {
  /// Creates a Still Us prompt.
  const StillUsPrompt({
    required this.id,
    required this.title,
    required this.body,
    required this.minutes,
  });

  /// Parses a prompt from JSON.
  factory StillUsPrompt.fromJson(Map<String, Object?> json) => StillUsPrompt(
    id: json['id']! as String,
    title: json['title']! as String,
    body: json['body']! as String,
    minutes: (json['minutes']! as num).toInt(),
  );

  /// Stable prompt ID.
  final String id;

  /// Short title.
  final String title;

  /// Prompt copy.
  final String body;

  /// Suggested duration in minutes.
  final int minutes;

  /// Serializes this prompt to JSON.
  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'minutes': minutes,
  };
}

/// Entry inside the public corrections and retractions ledger.
final class CorrectionEntry {
  /// Creates a correction entry.
  const CorrectionEntry({
    required this.id,
    required this.targetId,
    required this.actionKind,
    required this.publicNote,
    required this.createdAt,
    this.targetTitle,
  });

  /// Parses a correction entry from JSON.
  factory CorrectionEntry.fromJson(Map<String, Object?> json) =>
      CorrectionEntry(
        id: json['id']! as String,
        targetId: json['target_id']! as String,
        actionKind: json['action_kind']! as String,
        publicNote: json['public_note']! as String,
        createdAt: json['created_at']! as String,
        targetTitle: json['target_title'] as String?,
      );

  /// Entry ID.
  final String id;

  /// Target story or lifeline ID.
  final String targetId;

  /// Action (`retract-story`, `correct-story`, `retire-lifeline`).
  final String actionKind;

  /// Public plain-language explanation.
  final String publicNote;

  /// ISO-8601 UTC timestamp.
  final String createdAt;

  /// Optional human-readable story headline or lifeline name.
  final String? targetTitle;

  /// Serializes this entry to JSON.
  Map<String, Object?> toJson() => {
    'id': id,
    'target_id': targetId,
    'action_kind': actionKind,
    'public_note': publicNote,
    'created_at': createdAt,
    if (targetTitle != null) 'target_title': targetTitle,
  };
}

/// Unsigned daily edition payload carried inside an [EditionEnvelope].
final class EditionPayload {
  /// Creates an edition payload.
  const EditionPayload({
    required this.editionDate,
    required this.publishedAt,
    required this.summary,
    required this.stories,
    required this.drops,
    required this.lifelines,
    required this.resets,
    required this.corrections,
    this.a2uiSurfaces = const [],
  });

  /// Parses an edition payload from JSON.
  factory EditionPayload.fromJson(Map<String, Object?> json) {
    final stories = (json['stories'] as List<Object?>? ?? const [])
        .map((e) => ResearchStory.fromJson(e! as Map<String, Object?>))
        .toList(growable: false);
    final drops = (json['drops'] as List<Object?>? ?? const [])
        .map((e) => PracticalDrop.fromJson(e! as Map<String, Object?>))
        .toList(growable: false);
    final lifelines = (json['lifelines'] as List<Object?>? ?? const [])
        .map((e) => LifelineProgram.fromJson(e! as Map<String, Object?>))
        .toList(growable: false);
    final resets = (json['resets'] as List<Object?>? ?? const [])
        .map((e) => GroundedReset.fromJson(e! as Map<String, Object?>))
        .toList(growable: false);
    final corrections = (json['corrections'] as List<Object?>? ?? const [])
        .map((e) => CorrectionEntry.fromJson(e! as Map<String, Object?>))
        .toList(growable: false);
    final surfaces = (json['a2ui_surfaces'] as List<Object?>? ?? const [])
        .map((e) => Map<String, Object?>.from(e! as Map<Object?, Object?>))
        .toList(growable: false);
    return EditionPayload(
      editionDate: json['edition_date']! as String,
      publishedAt: DateTime.parse(json['published_at']! as String).toUtc(),
      summary: json['summary']! as String,
      stories: stories,
      drops: drops,
      lifelines: lifelines,
      resets: resets,
      corrections: corrections,
      a2uiSurfaces: surfaces,
    );
  }

  /// Calendar date (`YYYY-MM-DD`).
  final String editionDate;

  /// Monotonic UTC publication timestamp.
  final DateTime publishedAt;

  /// Short edition masthead summary.
  final String summary;

  /// Daily stories (`<= 6`).
  final List<ResearchStory> stories;

  /// Weekly practical drops (`<= 4`).
  final List<PracticalDrop> drops;

  /// Seeded or watchdog-updated lifelines.
  final List<LifelineProgram> lifelines;

  /// Grounded resets with optional verified audio.
  final List<GroundedReset> resets;

  /// Active corrections ledger entries.
  final List<CorrectionEntry> corrections;

  /// Standard A2UI v1.0 message envelopes compiled for this edition.
  final List<Map<String, Object?>> a2uiSurfaces;

  /// Converts [instant] to US Pacific local wall-clock components (PST/PDT).
  static DateTime toUsPacific(DateTime instant) {
    final utc = instant.toUtc();
    final year = utc.year;
    final march1 = DateTime.utc(year, 3, 1);
    final secondSundayMarch = 8 + ((7 - march1.weekday) % 7);
    final dstStartUtc = DateTime.utc(year, 3, secondSundayMarch, 10, 0);
    final nov1 = DateTime.utc(year, 11, 1);
    final firstSundayNov = 1 + ((7 - nov1.weekday) % 7);
    final dstEndUtc = DateTime.utc(year, 11, firstSundayNov, 9, 0);
    final isDst = !utc.isBefore(dstStartUtc) && utc.isBefore(dstEndUtc);
    return utc.subtract(Duration(hours: isDst ? 7 : 8));
  }

  /// Formats [instant] in 12-hour US Pacific time (for example `3:30 a.m. PT`).
  static String formatPacificTime(DateTime instant) {
    final pt = toUsPacific(instant);
    final hour12 = pt.hour % 12 == 0 ? 12 : pt.hour % 12;
    final minute = pt.minute.toString().padLeft(2, '0');
    final period = pt.hour < 12 ? 'a.m.' : 'p.m.';
    return '$hour12:$minute $period PT';
  }

  /// Pacific check time derived from [publishedAt].
  String get pacificCheckTimeLabel => formatPacificTime(publishedAt);

  /// Count of non-retracted stories in this edition window.
  int get activeStoryCount => stories.where((s) => !s.retracted).length;

  /// Count of non-retracted practical drops in this edition window.
  int get activeDropCount => drops.where((d) => !d.retracted).length;

  /// Count of non-retracted stories published on [editionDate].
  int get newTodayStoryCount => stories
      .where(
        (s) => !s.retracted && (s.publishedDate ?? editionDate) == editionDate,
      )
      .length;

  /// Count of non-retracted drops published on [editionDate].
  int get newTodayDropCount =>
      drops.where((d) => !d.retracted && d.publishedDate == editionDate).length;

  /// Whether this edition carries forward active items with zero new items today.
  bool get isCarryoverQuietDay =>
      (activeStoryCount > 0 || activeDropCount > 0) &&
      newTodayStoryCount == 0 &&
      newTodayDropCount == 0;

  /// Serializes this payload to JSON.
  Map<String, Object?> toJson() => {
    'edition_date': editionDate,
    'published_at': publishedAt.toUtc().toIso8601String(),
    'summary': summary,
    'stories': stories.map((e) => e.toJson()).toList(growable: false),
    'drops': drops.map((e) => e.toJson()).toList(growable: false),
    'lifelines': lifelines.map((e) => e.toJson()).toList(growable: false),
    'resets': resets.map((e) => e.toJson()).toList(growable: false),
    'corrections': corrections.map((e) => e.toJson()).toList(growable: false),
    'a2ui_surfaces': a2uiSurfaces,
  };
}

/// Signed edition envelope served from `/edition/v1/latest.json`.
final class EditionEnvelope {
  /// Creates a signed edition envelope.
  const EditionEnvelope({
    required this.keyId,
    required this.payloadBase64,
    required this.signatureBase64,
  });

  /// Parses an envelope from JSON without decoding or trusting the payload.
  factory EditionEnvelope.fromJson(Map<String, Object?> json) =>
      EditionEnvelope(
        keyId: json['key_id']! as String,
        payloadBase64: json['payload']! as String,
        signatureBase64: json['signature']! as String,
      );

  /// Key ID matching an entry in `config/edition_keys.json`.
  final String keyId;

  /// Base64-encoded UTF-8 JSON bytes of [EditionPayload].
  final String payloadBase64;

  /// Base64-encoded 64-byte raw Ed25519 signature over the decoded payload bytes.
  final String signatureBase64;

  /// Serializes this envelope to JSON.
  Map<String, Object?> toJson() => {
    'key_id': keyId,
    'payload': payloadBase64,
    'signature': signatureBase64,
  };
}

/// Trusted Ed25519 public key ring loaded from `config/edition_keys.json`.
final class EditionKeySet {
  /// Creates a trusted key set.
  const EditionKeySet({required this.activeKeyId, required this.keys});

  /// Parses `config/edition_keys.json`.
  factory EditionKeySet.fromJson(Map<String, Object?> json) {
    final rawKeys = json['keys']! as Map<String, Object?>;
    return EditionKeySet(
      activeKeyId: json['active_key_id']! as String,
      keys: {
        for (final entry in rawKeys.entries) entry.key: entry.value! as String,
      },
    );
  }

  /// Currently active signing key ID.
  final String activeKeyId;

  /// Map of key ID to base64-encoded raw 32-byte Ed25519 public key.
  final Map<String, String> keys;
}

/// Public discovery source metadata from `config/sources.json`.
final class SourceConfig {
  /// Creates a source configuration record.
  const SourceConfig({
    required this.id,
    required this.kind,
    required this.stream,
    required this.url,
    required this.licenseTier,
    required this.maxItems,
    this.query,
    this.credit = '',
    this.filter,
    this.lookbackDays = 10,
    this.spacingMs = 0,
  });

  /// Parses a source record from JSON.
  factory SourceConfig.fromJson(Map<String, Object?> json) => SourceConfig(
    id: json['id']! as String,
    kind: json['kind']! as String,
    stream: json['stream']! as String,
    url: json['url']! as String,
    licenseTier: json['license_tier']! as String,
    maxItems: (json['max_items']! as num).toInt(),
    query: json['query'] as String?,
    credit: json['credit'] as String? ?? '',
    filter: json['filter'] as String?,
    lookbackDays: (json['lookback_days'] as num?)?.toInt() ?? 10,
    spacingMs: (json['spacing_ms'] as num?)?.toInt() ?? 0,
  );

  /// Unique source ID.
  final String id;

  /// Adapter kind (`rss`, `ncbi_eutils`, `europe_pmc`, etc.).
  final String kind;

  /// Target pipeline stream (`research`, `supportive`, `safety`, `drop`, `lifeline`).
  final String stream;

  /// HTTPS feed or API endpoint URL.
  final String url;

  /// License tier (`public_domain`, `open_access`, `abstract_only`).
  final String licenseTier;

  /// Maximum records fetched per sweep.
  final int maxItems;

  /// Optional search query.
  final String? query;

  /// Optional required attribution string.
  final String credit;

  /// Optional oncology/caregiver filter mode.
  final String? filter;

  /// Lookback window in days.
  final int lookbackDays;

  /// Minimum spacing between requests in ms.
  final int spacingMs;
}
