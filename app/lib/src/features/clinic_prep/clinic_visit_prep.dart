import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/platform/clinic_tools_channel.dart';
import '../../design_system/adaptive_controls.dart';
import '../../design_system/companion_theme.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/typography_scale.dart';
import '../feed/story.dart';

/// Locally persisted snapshot of one saved [Story] plus an optional private
/// oncologist question note (zero network transmission).
@immutable
class SavedStoryEntry {
  const SavedStoryEntry({
    required this.story,
    this.question = '',
    this.savedAt,
  });

  static const int maxQuestionLength = AppConfig.maxClinicQuestionLength;

  final Story story;
  final String question;
  final DateTime? savedAt;

  bool get hasQuestion => question.trim().isNotEmpty;

  static String clampQuestion(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final chars = trimmed.characters;
    if (chars.length <= maxQuestionLength) {
      return trimmed;
    }
    return chars.take(maxQuestionLength).toString().trimRight();
  }

  SavedStoryEntry copyWith({
    Story? story,
    String? question,
    DateTime? savedAt,
  }) {
    return SavedStoryEntry(
      story: story ?? this.story,
      question: question != null ? clampQuestion(question) : this.question,
      savedAt: savedAt ?? this.savedAt,
    );
  }

  factory SavedStoryEntry.fromJson(Map<String, dynamic> json) {
    final rawStory = json['story'];
    if (rawStory is! Map<String, dynamic>) {
      throw const FormatException('SavedStoryEntry missing "story" object');
    }
    final story = Story.fromJson(rawStory);
    final rawQuestion = json['question'];
    final rawSavedAt = json['saved_at'];
    return SavedStoryEntry(
      story: story,
      question: rawQuestion is String ? clampQuestion(rawQuestion) : '',
      savedAt: rawSavedAt is String ? DateTime.tryParse(rawSavedAt.trim()) : null,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'story': story.toJson(),
        if (question.trim().isNotEmpty) 'question': clampQuestion(question),
        if (savedAt != null) 'saved_at': savedAt!.toUtc().toIso8601String(),
      };

  @override
  bool operator ==(Object other) =>
      other is SavedStoryEntry &&
      other.story == story &&
      other.question == question &&
      other.savedAt == savedAt;

  @override
  int get hashCode => Object.hash(story, question, savedAt);
}

/// Formats saved summaries, absolute study numbers, study limitations,
/// primary source URLs, and personal appointment questions into calm plain text.
class ClinicVisitFormatter {
  const ClinicVisitFormatter._();

  static String formatVisitList({
    required List<Story> stories,
    required Map<String, SavedStoryEntry> snapshots,
    required Set<String> inactiveIds,
    String generalQuestion = '',
  }) {
    final buf = StringBuffer()
      ..writeln('Chairside - Clinic Visit Prep')
      ..writeln('Private appointment notes (saved locally on device)');

    final trimmedGeneral = SavedStoryEntry.clampQuestion(generalQuestion);
    if (trimmedGeneral.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('General question for my care team:')
        ..writeln(trimmedGeneral);
    }

    for (int i = 0; i < stories.length; i++) {
      final story = stories[i];
      final entry = snapshots[story.id];
      final question = entry?.question.trim() ?? '';
      final dateLabel = story.formattedDate;
      buf
        ..writeln()
        ..writeln('----------------------------------------')
        ..writeln('${i + 1}. ${story.headline}')
        ..writeln(
          dateLabel != null
              ? '${story.formattedBadge} | Source: ${story.resolvedSourceName} ($dateLabel)'
              : '${story.formattedBadge} | Source: ${story.resolvedSourceName}',
        );

      if (inactiveIds.contains(story.id)) {
        buf.writeln('Status note: ${AppConfig.inactiveSavedStoryBannerText}');
      }
      if (question.isNotEmpty) {
        buf.writeln('Question for my oncologist: $question');
      }
      buf
        ..writeln('Takeaway & numbers: ${story.whyItMatters}')
        ..writeln(story.studyContext)
        ..writeln('Primary source: ${story.primarySourceUrl}');
    }

    buf
      ..writeln()
      ..writeln('----------------------------------------')
      ..writeln(AppConfig.medicalDisclaimerVerbatim)
      ..write(AppConfig.clinicianGuidance);

    return buf.toString();
  }
}

/// Shares the formatted visit list through the native platform chooser, or
/// automatically copies it to the clipboard and shows a calm confirmation
/// dialog if no share target is available (including headless/widget tests).
Future<void> shareOrCopyVisitList(
  BuildContext context, {
  required String formattedText,
}) async {
  final shared = await ClinicToolsChannel.shareText(
    text: formattedText,
    subject: 'Chairside Clinic Visit Prep',
  );
  if (shared || !context.mounted) return;

  await Clipboard.setData(ClipboardData(text: formattedText));
  if (!context.mounted) return;

  final navigator = Navigator.maybeOf(context, rootNavigator: true);
  if (navigator == null) return;
  final tokens = context.tokens;
  final reduceMotion = MediaQuery.disableAnimationsOf(context);

  await showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.black54,
    transitionDuration:
        reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
    pageBuilder: (dialogContext, _, __) {
      return _VisitListCopyDialog(
        tokens: tokens,
        formattedText: formattedText,
      );
    },
  );
}

class _VisitListCopyDialog extends StatefulWidget {
  const _VisitListCopyDialog({
    required this.tokens,
    required this.formattedText,
  });

  final CompanionTokens tokens;
  final String formattedText;

  @override
  State<_VisitListCopyDialog> createState() => _VisitListCopyDialogState();
}

class _VisitListCopyDialogState extends State<_VisitListCopyDialog> {
  bool _copiedAgain = false;

  Future<void> _copyAgain() async {
    await Clipboard.setData(ClipboardData(text: widget.formattedText));
    if (!mounted) return;
    AdaptiveHaptics.selection(context);
    setState(() => _copiedAgain = true);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Material(
              key: const ValueKey<String>('visit-list-copy-dialog'),
              color: tokens.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: tokens.controlBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: AdaptiveScrollConfiguration(
                child: SingleChildScrollView(
                  physics: adaptiveScrollPhysics(context),
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Semantics(
                        header: true,
                        child: Text(
                          'Clinic visit list copied',
                          style: TypographyScale.headline(tokens),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Your visit list has been copied to the clipboard so you can paste it into Notes, Mail, or print it before your appointment.',
                        style: TypographyScale.bodyLayerTwo(tokens),
                      ),
                      const SizedBox(height: 16),
                      ConstrainedBox(
                        constraints:
                            const BoxConstraints(minHeight: 52, minWidth: 56),
                        child: OutlinedButton(
                          onPressed: _copyAgain,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(56, 52),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            side: BorderSide(color: tokens.sage),
                            backgroundColor:
                                _copiedAgain ? tokens.well : tokens.card,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            _copiedAgain
                                ? 'Visit list copied'
                                : 'Copy visit list',
                            softWrap: true,
                            textAlign: TextAlign.center,
                            style: TypographyScale.uiLabel(tokens).copyWith(
                              color: tokens.sage,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      ConstrainedBox(
                        constraints:
                            const BoxConstraints(minHeight: 52, minWidth: 56),
                        child: TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(56, 52),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                          ),
                          child: Text(
                            'Close',
                            style: TypographyScale.uiLabel(tokens).copyWith(
                              color: tokens.primaryText,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Calm inline editor for a private oncologist question stored strictly on
/// device (max 280 characters).
class InlineClinicQuestionEditor extends StatefulWidget {
  const InlineClinicQuestionEditor({
    super.key,
    required this.question,
    required this.onSave,
    this.title = 'Question for my oncologist',
    this.addButtonLabel = 'Add question for my oncologist',
    this.editButtonLabel = 'Edit question',
    this.hintText = 'Write a question for your care team',
    this.addButtonKey,
    this.inputKey,
  });

  static const List<String> starterQuestions = <String>[
    'Does this apply to my cancer type and stage?',
    'How do these side effects compare with my current plan?',
    'Is a related clinical trial open at our center?',
  ];

  final String question;
  final ValueChanged<String> onSave;
  final String title;
  final String addButtonLabel;
  final String editButtonLabel;
  final String hintText;
  final Key? addButtonKey;
  final Key? inputKey;

  @override
  State<InlineClinicQuestionEditor> createState() =>
      _InlineClinicQuestionEditorState();
}

class _InlineClinicQuestionEditorState
    extends State<InlineClinicQuestionEditor> {
  bool _editing = false;
  late TextEditingController _controller;
  late FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.question);
    _focusNode = FocusNode(debugLabel: 'clinic-question-input');
  }

  @override
  void didUpdateWidget(InlineClinicQuestionEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_editing && oldWidget.question != widget.question) {
      _controller.text = widget.question;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _startEditing() {
    _controller.text = widget.question;
    setState(() => _editing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
  }

  void _applyStarterQuestion(String suggestion) {
    AdaptiveHaptics.selection(context);
    final current = _controller.text.trim();
    final combined = current.isEmpty ? suggestion : '$current $suggestion';
    final clamped = SavedStoryEntry.clampQuestion(combined);
    _controller.value = TextEditingValue(
      text: clamped,
      selection: TextSelection.collapsed(offset: clamped.length),
    );
    setState(() {});
  }

  void _save() {
    widget.onSave(_controller.text);
    setState(() => _editing = false);
  }

  void _cancel() {
    _controller.text = widget.question;
    setState(() => _editing = false);
  }

  void _remove() {
    _controller.clear();
    widget.onSave('');
    setState(() => _editing = false);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final effectiveScale = MediaQuery.textScalerOf(context).scale(1.0);
    final existing = widget.question.trim();

    if (!_editing && existing.isEmpty) {
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52, minWidth: 56),
        child: OutlinedButton(
          key: widget.addButtonKey,
          onPressed: _startEditing,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(56, 52),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            side: BorderSide(color: tokens.controlBorder),
            backgroundColor: tokens.well,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ).copyWith(
            side: CompanionTheme.focusAwareSide(tokens, tokens.controlBorder),
            animationDuration: reduceMotion ? Duration.zero : null,
          ),
          child: Text(
            widget.addButtonLabel,
            softWrap: true,
            textAlign: TextAlign.center,
            style: TypographyScale.uiLabel(tokens).copyWith(
              color: tokens.sage,
            ),
          ),
        ),
      );
    }

    if (!_editing) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: tokens.well,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: tokens.controlBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              widget.title,
              style: TypographyScale.uiLabel(tokens).copyWith(
                color: tokens.sage,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              existing,
              style: TypographyScale.bodyLayerTwo(tokens),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52, minWidth: 56),
              child: OutlinedButton(
                key: widget.addButtonKey,
                onPressed: _startEditing,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(56, 52),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  side: BorderSide(color: tokens.controlBorder),
                  backgroundColor: tokens.card,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ).copyWith(
                  side: CompanionTheme.focusAwareSide(
                    tokens,
                    tokens.controlBorder,
                  ),
                  animationDuration: reduceMotion ? Duration.zero : null,
                ),
                child: Text(
                  widget.editButtonLabel,
                  softWrap: true,
                  textAlign: TextAlign.center,
                  style: TypographyScale.uiLabel(tokens).copyWith(
                    color: tokens.primaryText,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final charCount = _controller.text.characters.length;
    final saveButton = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52, minWidth: 56),
      child: OutlinedButton(
        onPressed: _save,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(56, 52),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          side: BorderSide(color: tokens.sage),
          backgroundColor: tokens.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ).copyWith(
          side: CompanionTheme.focusAwareSide(tokens, tokens.sage),
          animationDuration: reduceMotion ? Duration.zero : null,
        ),
        child: Text(
          'Save note',
          softWrap: true,
          textAlign: TextAlign.center,
          style: TypographyScale.uiLabel(tokens).copyWith(color: tokens.sage),
        ),
      ),
    );

    final cancelButton = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52, minWidth: 56),
      child: OutlinedButton(
        onPressed: _cancel,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(56, 52),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          side: BorderSide(color: tokens.controlBorder),
          backgroundColor: tokens.well,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ).copyWith(
          side: CompanionTheme.focusAwareSide(tokens, tokens.controlBorder),
          animationDuration: reduceMotion ? Duration.zero : null,
        ),
        child: Text(
          'Cancel',
          softWrap: true,
          textAlign: TextAlign.center,
          style: TypographyScale.uiLabel(tokens)
              .copyWith(color: tokens.primaryText),
        ),
      ),
    );

    final removeButton = existing.isEmpty
        ? null
        : ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52, minWidth: 56),
            child: TextButton(
              onPressed: _remove,
              style: TextButton.styleFrom(
                minimumSize: const Size(56, 52),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ).copyWith(
                animationDuration: reduceMotion ? Duration.zero : null,
              ),
              child: Text(
                'Remove note',
                softWrap: true,
                textAlign: TextAlign.center,
                style: TypographyScale.uiLabel(tokens)
                    .copyWith(color: tokens.amber),
              ),
            ),
          );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tokens.well,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: tokens.controlBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: <Widget>[
              Text(
                widget.title,
                style: TypographyScale.uiLabel(tokens)
                    .copyWith(color: tokens.sage, fontSize: 14.5),
              ),
              Text(
                '$charCount/${AppConfig.maxClinicQuestionLength}',
                style: TypographyScale.badge(tokens).copyWith(
                  color: tokens.secondaryText,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Stays privately on this device',
            style: TypographyScale.secondary(tokens).copyWith(fontSize: 14),
          ),
          const SizedBox(height: 10),
          Semantics(
            label: widget.title,
            textField: true,
            child: TextField(
              key: widget.inputKey,
              controller: _controller,
              focusNode: _focusNode,
              maxLength: AppConfig.maxClinicQuestionLength,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              style: TypographyScale.bodyLayerTwo(tokens),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                counterText: '',
                hintText: widget.hintText,
                hintStyle:
                    TypographyScale.secondary(tokens).copyWith(fontSize: 15.5),
                filled: true,
                fillColor: tokens.card,
                contentPadding: const EdgeInsets.all(12),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: tokens.controlBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: tokens.amber, width: 2.5),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Quick starter questions',
            style: TypographyScale.secondary(tokens).copyWith(fontSize: 13.5),
          ),
          const SizedBox(height: 8),
          for (int i = 0;
              i < InlineClinicQuestionEditor.starterQuestions.length;
              i++) ...<Widget>[
            if (i > 0) const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48, minWidth: 56),
              child: OutlinedButton(
                key: ValueKey<String>('starter-question-chip-$i'),
                onPressed: () => _applyStarterQuestion(
                  InlineClinicQuestionEditor.starterQuestions[i],
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(56, 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  alignment: AlignmentDirectional.centerStart,
                  side: BorderSide(color: tokens.controlBorder),
                  backgroundColor: tokens.card,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ).copyWith(
                  side: CompanionTheme.focusAwareSide(
                    tokens,
                    tokens.controlBorder,
                  ),
                  animationDuration: reduceMotion ? Duration.zero : null,
                ),
                child: Text(
                  InlineClinicQuestionEditor.starterQuestions[i],
                  softWrap: true,
                  textAlign: TextAlign.start,
                  style: TypographyScale.secondary(tokens).copyWith(
                    color: tokens.primaryText,
                    fontSize: 14,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (effectiveScale > 1.5)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                saveButton,
                const SizedBox(height: 8),
                cancelButton,
                if (removeButton != null) ...<Widget>[
                  const SizedBox(height: 8),
                  removeButton,
                ],
              ],
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: <Widget>[
                saveButton,
                cancelButton,
                if (removeButton != null) removeButton,
              ],
            ),
        ],
      ),
    );
  }
}
