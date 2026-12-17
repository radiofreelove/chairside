/// The source a draft was written from, with what the editor picked in the
/// draft highlighted where it appears.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../desk/models.dart';
import '../ui/format.dart';
import '../ui/theme.dart';
import 'marks.dart';

class SourcePane extends StatefulWidget {
  const SourcePane({required this.candidate, this.focus, super.key});

  final CandidateDetail candidate;

  /// What to highlight, picked from the draft. Null for nothing.
  final SourceFocus? focus;

  @override
  State<SourcePane> createState() => _SourcePaneState();
}

class _SourcePaneState extends State<SourcePane> {
  final _keys = <int, GlobalKey>{};

  List<String> get _paragraphs {
    final record = widget.candidate.sourceRecord;
    if (record == null) return const [];
    return [
      record.title,
      for (final p in record.text.split(RegExp(r'\n\s*\n|\n')))
        if (p.trim().isNotEmpty) p.trim(),
    ];
  }

  @override
  void initState() {
    super.initState();
    if (widget.focus != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToFirst());
    }
  }

  @override
  void didUpdateWidget(SourcePane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focus != oldWidget.focus && widget.focus != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToFirst());
    }
  }

  void _scrollToFirst() {
    final focus = widget.focus;
    if (focus == null || !mounted) return;
    final paragraphs = _paragraphs;
    for (var i = 0; i < paragraphs.length; i++) {
      if (focus.rangesIn(paragraphs[i]).isNotEmpty) {
        final context = _keys[i]?.currentContext;
        if (context != null) {
          unawaited(
            Scrollable.ensureVisible(
              context,
              alignment: 0.2,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 250),
            ),
          );
        }
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.candidate;
    final theme = Theme.of(context);
    final focus = widget.focus;
    final paragraphs = _paragraphs;
    final matches = focus == null
        ? 0
        : paragraphs.fold<int>(0, (n, p) => n + focus.rangesIn(p).length);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Semantics(
          header: true,
          child: Text('Source', style: theme.textTheme.labelLarge),
        ),
        const SizedBox(height: 4),
        Text(c.title, style: headlineStyle(context, size: 18)),
        const SizedBox(height: 8),
        _facts(context),
        if (c.editorNote case final note?) ...[
          const SizedBox(height: 12),
          _note(
            context,
            'You asked the new draft to change:',
            note,
            theme.colorScheme.secondary,
          ),
        ],
        const SizedBox(height: 12),
        if (focus != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Semantics(
              liveRegion: true,
              child: Text(
                matches == 0
                    ? 'The source does not have ${focus.label}.'
                    : 'Highlighted: ${focus.label}, $matches '
                          'time${matches == 1 ? '' : 's'}.',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        if (paragraphs.isEmpty)
          _note(
            context,
            'The source text has been purged.',
            'Text that is not public domain is kept for 14 days after the '
                'decision. The rules can no longer be run on this story; '
                'read the source at its link.',
            findingRed,
          )
        else
          for (var i = 0; i < paragraphs.length; i++)
            Padding(
              key: _keys.putIfAbsent(i, GlobalKey.new),
              padding: const EdgeInsets.only(bottom: 10),
              child: SelectableText.rich(
                _highlighted(context, paragraphs[i], focus),
                style: i == 0
                    ? theme.textTheme.titleSmall
                    : theme.textTheme.bodyMedium?.copyWith(height: 1.45),
              ),
            ),
      ],
    );
  }

  Widget _facts(BuildContext context) {
    final c = widget.candidate;
    final style = monoStyle(context);
    final lines = [
      c.sourceName,
      if (c.publisher != null) 'Publisher: ${c.publisher}',
      if (c.publishedOn != null) 'Published: ${c.publishedOn}',
      if (c.doi != null) 'DOI: ${c.doi}',
      if (c.nct != null) 'Trial: ${c.nct}',
      if (c.pmid != null) 'PubMed: ${c.pmid}',
      'License: ${c.licenseTier.replaceAll('_', ' ')}',
      if (c.textPurgeAfter != null)
        'Source text purged after ${utcTime(c.textPurgeAfter)}',
      for (final MapEntry(:key, :value) in c.integrity.entries)
        'Integrity, $key: $value',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText(c.url, style: style),
        for (final line in lines) Text(line, style: style),
      ],
    );
  }

  Widget _note(BuildContext context, String title, String body, Color tint) =>
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          border: Border.all(color: tint),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: TextStyle(color: tint)),
            const SizedBox(height: 4),
            Text(body),
          ],
        ),
      );

  TextSpan _highlighted(
    BuildContext context,
    String paragraph,
    SourceFocus? focus,
  ) {
    if (focus == null) return TextSpan(text: paragraph);
    final ranges = focus.rangesIn(paragraph)
      ..sort((a, b) => a.$1.compareTo(b.$1));
    if (ranges.isEmpty) return TextSpan(text: paragraph);
    final mark = TextStyle(
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      decoration: TextDecoration.underline,
      decorationThickness: 2,
      fontWeight: FontWeight.w700,
    );
    final spans = <TextSpan>[];
    var at = 0;
    for (final (start, end) in ranges) {
      if (start < at) continue;
      spans
        ..add(TextSpan(text: paragraph.substring(at, start)))
        ..add(TextSpan(text: paragraph.substring(start, end), style: mark));
      at = end;
    }
    spans.add(TextSpan(text: paragraph.substring(at)));
    return TextSpan(children: spans);
  }
}
