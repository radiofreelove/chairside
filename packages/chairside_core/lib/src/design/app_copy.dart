/// Canonical UI copy, crisis helpline details, and verbatim dedication.
abstract final class AppCopy {
  /// Application display name.
  static const String appName = 'Chairside';

  /// Finite end-of-edition resting message.
  static const String restingEndLine =
      "You're all caught up for today. Rest easy.";

  /// Non-medical disclaimer displayed on About, Support, and Visit Prep.
  static const String nonMedicalDisclaimer =
      'Chairside summarizes public oncology research and practical support '
      'resources for reading and visit preparation. It does not provide '
      'medical advice, diagnosis, or therapy.';

  /// Primary 988 Suicide and Crisis Lifeline phone and SMS number.
  static const String crisis988Number = '988';

  /// Cancer Support Helpline toll-free US number.
  static const String cancerHelplineNumber = '888-793-9355';

  /// Cancer Support Helpline label.
  static const String cancerHelplineLabel = 'Cancer Support Helpline';

  /// Accurate staffed hours for the Cancer Support Helpline.
  static const String cancerHelplineHours =
      'Monday through Thursday 9 a.m. to 7 p.m. ET, Friday 9 a.m. to 6 p.m. ET '
      '(closed weekends and holidays).';

  /// Canonical emergency 911 and oncology on-call nurse line guidance.
  static const String urgentMedicalGuidance =
      'Call 911 immediately (or go to the nearest emergency room) for sudden '
      'or severe trouble breathing, chest pain, blue or pale lips, fainting, '
      'or trouble speaking. For treatment-related fever, new mild symptoms, '
      "or infusion-line questions, call your oncology clinic's 24-hour "
      'on-call nurse line.';

  /// 988 Lifeline label.
  static const String crisis988Label = '988 Suicide and Crisis Lifeline';

  /// Toggle label for optional kids-in-the-house assistance filter.
  static const String kidsToggleLabel =
      'Include programs for kids in the house';

  /// Third slot label in Two Things Today bandwidth triage.
  static const String leaveUndoneLabel = 'Permission to leave undone today';

  /// Pillar 1 navigation label.
  static const String pillarToday = 'Today';

  /// Pillar 2 navigation label.
  static const String pillarLifelines = 'Lifelines';

  /// Pillar 3 navigation label.
  static const String pillarResets = 'Resets';

  /// Pillar 4 navigation label.
  static const String pillarPrepAndShield = 'Prep & Shield';

  /// Verbatim dedication heading honoring Amanda and everyone in both chairs.
  static const String dedicationHeading =
      'For Amanda, and for everyone in both chairs';

  /// Verbatim first paragraph of the dedication to Amanda.
  static const String dedicationParagraphOne =
      'Chairside was made first for Amanda, with deep love, admiration, and '
      'steady company through every early clinic morning, every long wait '
      'between scans, and every ordinary evening reclaimed at home.';

  /// Verbatim second paragraph of the dedication to Amanda.
  static const String dedicationParagraphTwo =
      'It is dedicated as well to everyone moving through cancer treatment '
      'right now, and to the partners, spouses, family members, and friends '
      'sitting in the chair beside them: reading late to make sense of '
      'unfamiliar terms, keeping track of questions for the care team, '
      'fielding texts, protecting rest, and holding onto the humor and '
      'everyday life that still belong to you. You deserve clear facts '
      'without hype, practical help without runaround, and a quiet tool that '
      'respects how much you are already carrying.';

  /// Allowed interpolation tokens inside boundary script templates.
  static const Set<String> allowedScriptTokens = {
    '[Name]',
    '[Partner]',
    '[Helper]',
    '[Day]',
  };
}
