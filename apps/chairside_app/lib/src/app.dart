import 'package:chairside_core/chairside_core.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import 'bridge/host_bridge.dart';
import 'data/seed_data.dart';
import 'pdf/visit_prep_pdf.dart';

/// Root universal iOS and iPadOS Flutter 3.50 application widget for Chairside.
final class ChairsideApp extends StatefulWidget {
  /// Creates the Chairside app backed by [hostBridge] and [seedBundle].
  const ChairsideApp({
    required this.hostBridge,
    required this.seedBundle,
    this.initialPillarIndex = 0,
    super.key,
  });

  /// Native Apple-framework bridge (or [FakeHostBridge] in Linux tests).
  final HostBridge hostBridge;

  /// Offline seed content bundle and adaptive palettes.
  final ChairsideSeedBundle seedBundle;

  /// Initial active pillar index (`0=Today, 1=Lifelines, 2=Resets, 3=Prep`).
  final int initialPillarIndex;

  @override
  State<ChairsideApp> createState() => _ChairsideAppState();
}

enum _UtilitySheet { none, support, aboutComfort }

enum _PaletteMode { auto, daylight, evening, highContrast }

final class _ChairsideAppState extends State<ChairsideApp> {
  static const ChairsideStateMachine _sm = ChairsideStateMachine();
  static const double _radiusXs = 2;
  static const double _radiusSm = 4;
  static const double _radiusMd = 6;
  static const double _radiusPill = 999;

  late ChairsideState _state;
  late int _pillarIndex;
  _UtilitySheet _sheet = _UtilitySheet.none;
  _PaletteMode _paletteMode = _PaletteMode.auto;
  String _lifelineCategory = 'all';
  int _selectedResetIndex = 0;
  final Set<String> _expandedStoryIds = {};
  final Set<String> _copiedScriptIds = {};
  final TextEditingController _questionController = TextEditingController();
  bool _voicePlaying = false;
  bool _hapticEnabled = false;
  String? _pdfStatus;

  static const List<(String, String)> _lifelineCategories = [
    ('all', 'All'),
    ('house_and_meals', 'House & meals'),
    ('money_and_bills', 'Money & bills'),
    ('work_and_legal', 'Work & legal'),
    ('travel_and_flights', 'Travel'),
    ('resets_and_retreats', 'Retreats'),
    ('peer_low_pressure', 'Peer'),
    ('kids_at_home', 'Kids'),
  ];

  @override
  void initState() {
    super.initState();
    _pillarIndex = widget.initialPillarIndex;
    _state = ChairsideState(
      activeEditionStoryIds: widget.seedBundle.stories
          .map((s) => s.id)
          .toList(),
    );
  }

  @override
  void dispose() {
    _questionController.dispose();
    super.dispose();
  }

  ChairsidePalette _resolvePalette(BuildContext context) {
    final platformDark =
        MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final platformHighContrast = MediaQuery.highContrastOf(context);
    final key = switch (_paletteMode) {
      _PaletteMode.auto =>
        platformDark
            ? (platformHighContrast ? 'evening_high_contrast' : 'evening')
            : (platformHighContrast ? 'daylight_high_contrast' : 'daylight'),
      _PaletteMode.daylight => 'daylight',
      _PaletteMode.evening => 'evening',
      _PaletteMode.highContrast =>
        platformDark ? 'evening_high_contrast' : 'daylight_high_contrast',
    };
    return widget.seedBundle.palettes[key] ??
        widget.seedBundle.palettes['daylight']!;
  }

  Color _hex(String raw) {
    final clean = raw.replaceFirst('#', '');
    return Color(int.parse('FF$clean', radix: 16));
  }

  double _clampedScale(BuildContext context) {
    final system = MediaQuery.textScalerOf(context).scale(16.0) / 16.0;
    final combined = system * _state.comfort.comfortScale;
    if (combined < 0.85) return 0.85;
    if (combined > 3.1) return 3.1;
    return combined;
  }

  bool _stackCompact(double width, double scale) => width < 360 || scale > 1.4;

  @override
  Widget build(BuildContext context) {
    final palette = _resolvePalette(context);
    final clamped = _clampedScale(context);
    final canvas = _hex(palette.canvas);
    final ink = _hex(palette.primaryText);
    final brightness = palette.isDark ? Brightness.dark : Brightness.light;

    return CupertinoApp(
      title: AppCopy.appName,
      debugShowCheckedModeBanner: false,
      theme: CupertinoThemeData(
        brightness: brightness,
        scaffoldBackgroundColor: canvas,
        primaryColor: _hex(palette.accentPrimary),
        textTheme: CupertinoTextThemeData(
          textStyle: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            color: ink,
            fontSize: 16,
          ),
        ),
      ),
      home: MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(clamped)),
        child: _buildScaffold(context, palette, clamped),
      ),
    );
  }

  Widget _buildScaffold(
    BuildContext context,
    ChairsidePalette palette,
    double scale,
  ) {
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 840;
    final compact = _stackCompact(width, scale);
    final canvas = _hex(palette.canvas);

    return CupertinoPageScaffold(
      backgroundColor: canvas,
      child: SafeArea(
        child: Stack(
          children: [
            if (isWide)
              _buildIpadWorkbench(palette, scale, compact)
            else
              Column(
                children: [
                  if (!compact) _buildPhoneHeader(palette, compact),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 680),
                        child: _buildPillarScroll(
                          palette,
                          scale,
                          compact,
                          includeHeader: compact,
                        ),
                      ),
                    ),
                  ),
                  _buildBottomDock(palette),
                ],
              ),
            if (_sheet != _UtilitySheet.none)
              _buildSheetOverlay(palette, compact),
          ],
        ),
      ),
    );
  }

  Widget _buildIpadWorkbench(
    ChairsidePalette palette,
    double scale,
    bool compact,
  ) {
    final border = _hex(palette.controlBorder);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildIpadLeftRail(palette),
        Container(width: 1, color: border),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: _buildPillarScroll(palette, scale, compact),
            ),
          ),
        ),
        Container(width: 1, color: border),
        _buildIpadMarginInspector(palette),
      ],
    );
  }

  Widget _buildIpadLeftRail(ChairsidePalette palette) {
    const items = <(int, String, IconData, IconData)>[
      (0, AppCopy.pillarToday, CupertinoIcons.book, CupertinoIcons.book_fill),
      (
        1,
        AppCopy.pillarLifelines,
        CupertinoIcons.archivebox,
        CupertinoIcons.archivebox_fill,
      ),
      (
        2,
        AppCopy.pillarResets,
        CupertinoIcons.waveform_path,
        CupertinoIcons.waveform_path,
      ),
      (
        3,
        AppCopy.pillarPrepAndShield,
        CupertinoIcons.doc_text,
        CupertinoIcons.doc_text_fill,
      ),
    ];

    return Container(
      width: 232,
      color: _hex(palette.dock),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: _hex(palette.controlBorder)),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppCopy.appName,
                  style: TextStyle(
                    fontFamily: 'Newsreader',
                    fontSize: 30,
                    fontWeight: FontWeight.w500,
                    color: _hex(palette.primaryText),
                    height: 1.0,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'For both chairs',
                  style: TextStyle(
                    fontFamily: 'Newsreader',
                    fontStyle: FontStyle.italic,
                    fontSize: 14,
                    color: _hex(palette.secondaryText),
                  ),
                ),
                const SizedBox(height: 10),
                _verifiedOfflineBadge(palette),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final item in items) ...[
                    _railNavItem(
                      palette: palette,
                      label: item.$2,
                      icon: _pillarIndex == item.$1 ? item.$4 : item.$3,
                      selected: _pillarIndex == item.$1,
                      onTap: () => setState(() => _pillarIndex = item.$1),
                    ),
                    const SizedBox(height: 6),
                  ],
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.only(top: 14),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: _hex(palette.controlBorder)),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _outlinedActionButton(
                  palette: palette,
                  label: 'Reading Comfort',
                  icon: CupertinoIcons.slider_horizontal_3,
                  minHeight: 48,
                  onTap: () =>
                      setState(() => _sheet = _UtilitySheet.aboutComfort),
                ),
                const SizedBox(height: 8),
                _outlinedActionButton(
                  palette: palette,
                  label: '988 & Support',
                  icon: CupertinoIcons.phone,
                  minHeight: 48,
                  onTap: () => setState(() => _sheet = _UtilitySheet.support),
                ),
                const SizedBox(height: 10),
                Text(
                  'Mon, Dec 28, 2026',
                  style: TextStyle(
                    fontFamily: 'JetBrains Mono',
                    fontSize: 12,
                    color: _hex(palette.secondaryText),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _railNavItem({
    required ChairsidePalette palette,
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final fg = selected
        ? _hex(palette.accentPrimary)
        : _hex(palette.primaryText);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        decoration: BoxDecoration(
          color: selected ? _hex(palette.card) : null,
          borderRadius: BorderRadius.circular(_radiusSm),
          border: Border.all(
            color: selected
                ? _hex(palette.controlBorder)
                : const Color(0x00000000),
          ),
        ),
        child: CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          alignment: Alignment.centerLeft,
          onPressed: onTap,
          child: Row(
            children: [
              Icon(icon, size: 19, color: fg),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIpadMarginInspector(ChairsidePalette palette) {
    final ordered = _sm.orderStoriesForLens(
      widget.seedBundle.stories,
      _state.lens,
    );
    final leadStory = ordered.isNotEmpty ? ordered.first : null;
    final secondaryText = _hex(palette.secondaryText);

    return Container(
      width: 268,
      color: _hex(palette.sheet),
      padding: const EdgeInsets.all(20),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: _hex(palette.controlBorder)),
                ),
              ),
              child: Text(
                'MARGIN INSPECTOR',
                style: TextStyle(
                  fontFamily: 'JetBrains Mono',
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: secondaryText,
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (leadStory != null) ...[
              _amberRuleInset(
                palette: palette,
                title: 'What is still missing',
                body: leadStory.whatsMissing,
              ),
              const SizedBox(height: 16),
              Text(
                'GLOSSARY TERMS',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                  color: _hex(palette.primaryText),
                ),
              ),
              const SizedBox(height: 8),
              for (final g in leadStory.glossary)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _hex(palette.card),
                    borderRadius: BorderRadius.circular(_radiusSm),
                    border: Border.all(color: _hex(palette.controlBorder)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        g.term,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: _hex(palette.primaryText),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        g.definition,
                        style: TextStyle(fontSize: 13, color: secondaryText),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
            ],
            Container(
              padding: const EdgeInsets.only(top: 12),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: _hex(palette.controlBorder)),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'SAVED VISIT QUESTIONS (${_state.questions.length})',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.3,
                      color: _hex(palette.primaryText),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_state.questions.isEmpty)
                    Text(
                      'Tap Add question to Visit Prep on any dispatch to collect notes for your next appointment.',
                      style: TextStyle(fontSize: 13, color: secondaryText),
                    )
                  else
                    for (final q in _state.questions)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          '"$q"',
                          style: TextStyle(
                            fontSize: 13,
                            color: secondaryText,
                            height: 1.45,
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPhoneHeader(ChairsidePalette palette, bool compact) {
    final (title, subtitleWidget) = switch (_pillarIndex) {
      0 => (
        AppCopy.appName,
        Text(
          'Mon, Dec 28, 2026',
          style: TextStyle(
            fontFamily: 'JetBrains Mono',
            fontSize: 12,
            color: _hex(palette.secondaryText),
          ),
        ),
      ),
      1 => (
        'Pocket Index',
        Text(
          '${widget.seedBundle.lifelines.length} checked US programs',
          style: TextStyle(
            fontFamily: 'JetBrains Mono',
            fontSize: 12,
            color: _hex(palette.secondaryText),
          ),
        ),
      ),
      2 => (
        'Audio Pacer',
        Text(
          '${palette.label} palette - Offline ready',
          style: TextStyle(
            fontFamily: 'JetBrains Mono',
            fontSize: 12,
            color: _hex(palette.secondaryText),
          ),
        ),
      ),
      _ => (
        'Visit Prep',
        Wrap(
          spacing: 4,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(
              CupertinoIcons.lock_fill,
              size: 13,
              color: _hex(palette.accentSecondary),
            ),
            Text(
              'Stored only on this iPhone/iPad',
              style: TextStyle(
                fontFamily: 'JetBrains Mono',
                fontSize: 11,
                color: _hex(palette.accentSecondary),
              ),
            ),
          ],
        ),
      ),
    };

    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              title,
              style: TextStyle(
                fontFamily: 'Newsreader',
                fontSize: 22,
                fontWeight: FontWeight.w500,
                color: _hex(palette.primaryText),
                height: 1.05,
              ),
            ),
            if (_pillarIndex == 0 && !compact) _verifiedOfflineBadge(palette),
          ],
        ),
        const SizedBox(height: 3),
        subtitleWidget,
      ],
    );

    final actions = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _headerButton(
          palette: palette,
          label: '988 & Support',
          icon: CupertinoIcons.phone,
          onTap: () => setState(() => _sheet = _UtilitySheet.support),
        ),
        _headerButton(
          palette: palette,
          label: 'About',
          icon: CupertinoIcons.book,
          onTap: () => setState(() => _sheet = _UtilitySheet.aboutComfort),
        ),
      ],
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      decoration: BoxDecoration(
        color: _hex(palette.dock),
        border: Border(bottom: BorderSide(color: _hex(palette.controlBorder))),
      ),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [titleBlock, const SizedBox(height: 8), actions],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: titleBlock),
                const SizedBox(width: 8),
                actions,
              ],
            ),
    );
  }

  Widget _verifiedOfflineBadge(ChairsidePalette palette) {
    final pine = _hex(palette.accentSecondary);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_radiusPill),
        border: Border.all(color: pine),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(CupertinoIcons.checkmark_seal, size: 13, color: pine),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              'Verified offline',
              style: TextStyle(
                fontFamily: 'JetBrains Mono',
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: pine,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _headerButton({
    required ChairsidePalette palette,
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        decoration: BoxDecoration(
          color: _hex(palette.card),
          borderRadius: BorderRadius.circular(_radiusSm),
          border: Border.all(color: _hex(palette.controlBorder)),
        ),
        child: CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          onPressed: onTap,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: _hex(palette.primaryText)),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _hex(palette.primaryText),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPillarScroll(
    ChairsidePalette palette,
    double scale,
    bool compact, {
    bool includeHeader = false,
  }) {
    final content = switch (_pillarIndex) {
      0 => _buildToday(palette, scale, compact),
      1 => _buildLifelines(palette, compact),
      2 => _buildResets(palette, compact),
      _ => _buildPrepAndShield(palette, compact),
    };
    return SingleChildScrollView(
      padding: includeHeader
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(20, 18, 20, 28),
      child: includeHeader
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildPhoneHeader(palette, compact),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
                  child: content,
                ),
              ],
            )
          : content,
    );
  }

  Widget _buildToday(ChairsidePalette palette, double scale, bool compact) {
    final ordered = _sm.orderStoriesForLens(
      widget.seedBundle.stories,
      _state.lens,
    );
    final rawTitleSize = 28.0 * scale;
    final cappedTitle = rawTitleSize > 52.0 ? 52.0 : rawTitleSize;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.noScaling),
          child: Text(
            'Morning Edition',
            style: TextStyle(
              fontFamily: 'Newsreader',
              fontSize: cappedTitle,
              fontWeight: FontWeight.w500,
              color: _hex(palette.primaryText),
              height: 1.15,
            ),
          ),
        ),
        const SizedBox(height: 12),
        _buildLensSegmentedBar(palette, compact),
        const SizedBox(height: 18),
        for (final story in ordered) _buildStoryCard(palette, story, compact),
        for (final drop in widget.seedBundle.drops)
          _buildDropCard(palette, drop),
        _paperCard(
          palette,
          inset: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'FINITE EDITION',
                style: TextStyle(
                  fontFamily: 'JetBrains Mono',
                  fontSize: 12,
                  color: _hex(palette.secondaryText),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                AppCopy.restingEndLine,
                style: TextStyle(
                  color: _hex(palette.primaryText),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLensSegmentedBar(ChairsidePalette palette, bool compact) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _hex(palette.inset),
        borderRadius: BorderRadius.circular(_radiusMd),
        border: Border.all(color: _hex(palette.controlBorder)),
      ),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final lens in PerspectiveLens.values) ...[
                  _lensSegment(palette, lens),
                  if (lens != PerspectiveLens.values.last)
                    const SizedBox(height: 4),
                ],
              ],
            )
          : Row(
              children: [
                for (final lens in PerspectiveLens.values) ...[
                  Expanded(child: _lensSegment(palette, lens)),
                  if (lens != PerspectiveLens.values.last)
                    const SizedBox(width: 4),
                ],
              ],
            ),
    );
  }

  Widget _lensSegment(ChairsidePalette palette, PerspectiveLens lens) {
    final selected = _state.lens == lens;
    return Semantics(
      button: true,
      selected: selected,
      label: lens.label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        decoration: BoxDecoration(
          color: selected ? _hex(palette.accentPrimary) : null,
          borderRadius: BorderRadius.circular(_radiusSm),
        ),
        child: CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          onPressed: () =>
              setState(() => _state = _sm.selectLens(_state, lens)),
          child: Text(
            lens.label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: selected
                  ? _hex(palette.primaryCtaText)
                  : _hex(palette.primaryText),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStoryCard(
    ChairsidePalette palette,
    ResearchStory story,
    bool compact,
  ) {
    final expanded = _expandedStoryIds.contains(story.id);
    final saved = _state.savedStoryIds.contains(story.id);
    final defaultQuestion =
        'How does "${story.headline}" apply to our treatment plan?';
    final alreadyAdded = _state.questions.contains(defaultQuestion);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: _hex(palette.card),
        borderRadius: BorderRadius.circular(_radiusXs),
        border: Border.all(color: _hex(palette.controlBorder)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_radiusXs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(height: 2, color: _hex(palette.primaryText)),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _stampBadge(
                        label: story.badge,
                        color: _hex(palette.accentSecondary),
                      ),
                      Text(
                        'STAGE ${story.evidenceStage.stepIndex} / 4',
                        style: TextStyle(
                          fontFamily: 'JetBrains Mono',
                          fontSize: 12,
                          color: _hex(palette.secondaryText),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    story.headline,
                    style: TextStyle(
                      fontFamily: 'Newsreader',
                      fontSize: 24,
                      fontWeight: FontWeight.w500,
                      color: _hex(palette.primaryText),
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildEvidenceMeter(palette, story.evidenceStage),
                  const SizedBox(height: 14),
                  Text(
                    story.whyItMatters,
                    style: TextStyle(
                      fontSize: 16,
                      height: 1.55,
                      color: _hex(palette.primaryText),
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (var i = 0; i < story.takeaways.length; i++)
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: EdgeInsets.only(
                        left:
                            (_state.lens != PerspectiveLens.bothChairs &&
                                i == 0)
                            ? 10
                            : 0,
                      ),
                      decoration:
                          (_state.lens != PerspectiveLens.bothChairs && i == 0)
                          ? BoxDecoration(
                              border: Border(
                                left: BorderSide(
                                  color:
                                      _state.lens ==
                                          PerspectiveLens.besideSomeone
                                      ? _hex(palette.accentSecondary)
                                      : _hex(palette.accentPrimary),
                                  width: 3,
                                ),
                              ),
                            )
                          : null,
                      child: Text(
                        '${story.takeaways[i].label}: ${story.takeaways[i].text}',
                        style: TextStyle(
                          color: _hex(palette.secondaryText),
                          fontSize: 14,
                          height: 1.5,
                        ),
                      ),
                    ),
                  const SizedBox(height: 10),
                  _amberRuleInset(
                    palette: palette,
                    title: 'What is still missing',
                    body: story.whatsMissing,
                  ),
                  const SizedBox(height: 12),
                  Container(
                    decoration: BoxDecoration(
                      color: _hex(palette.sheet),
                      borderRadius: BorderRadius.circular(_radiusSm),
                      border: Border.all(color: _hex(palette.controlBorder)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CupertinoButton(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          onPressed: () => setState(() {
                            if (!expanded) {
                              _expandedStoryIds.add(story.id);
                            } else {
                              _expandedStoryIds.remove(story.id);
                            }
                          }),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  expanded
                                      ? 'Hide study notes and glossary'
                                      : 'How it worked and glossary',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: _hex(palette.primaryText),
                                  ),
                                ),
                              ),
                              Icon(
                                expanded
                                    ? CupertinoIcons.chevron_up
                                    : CupertinoIcons.chevron_down,
                                size: 16,
                                color: _hex(palette.accentPrimary),
                              ),
                            ],
                          ),
                        ),
                        if (expanded)
                          Container(
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                            decoration: BoxDecoration(
                              border: Border(
                                top: BorderSide(
                                  color: _hex(palette.controlBorder),
                                ),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  story.howItWorks,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: _hex(palette.primaryText),
                                    height: 1.5,
                                  ),
                                ),
                                for (final g in story.glossary) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    '${g.term}: ${g.definition}',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: _hex(palette.secondaryText),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (compact)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _primaryActionButton(
                          palette: palette,
                          label: alreadyAdded
                              ? 'Added to Visit Prep'
                              : 'Add question to Visit Prep',
                          icon: CupertinoIcons.bookmark,
                          onTap: () {
                            if (alreadyAdded ||
                                defaultQuestion.runes.length >
                                    ChairsideState.maxQuestionRunes) {
                              return;
                            }
                            setState(
                              () => _state = _sm.addQuestion(
                                _state,
                                defaultQuestion,
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 8),
                        _outlinedActionButton(
                          palette: palette,
                          label: saved ? 'Saved' : 'Save',
                          icon: saved
                              ? CupertinoIcons.bookmark_fill
                              : CupertinoIcons.bookmark,
                          onTap: () => setState(
                            () =>
                                _state = _sm.toggleSavedStory(_state, story.id),
                          ),
                        ),
                      ],
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          child: _primaryActionButton(
                            palette: palette,
                            label: alreadyAdded
                                ? 'Added to Visit Prep'
                                : 'Add question to Visit Prep',
                            icon: CupertinoIcons.bookmark,
                            onTap: () {
                              if (alreadyAdded ||
                                  defaultQuestion.runes.length >
                                      ChairsideState.maxQuestionRunes) {
                                return;
                              }
                              setState(
                                () => _state = _sm.addQuestion(
                                  _state,
                                  defaultQuestion,
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        _outlinedActionButton(
                          palette: palette,
                          label: saved ? 'Saved' : 'Save',
                          icon: saved
                              ? CupertinoIcons.bookmark_fill
                              : CupertinoIcons.bookmark,
                          onTap: () => setState(
                            () =>
                                _state = _sm.toggleSavedStory(_state, story.id),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEvidenceMeter(ChairsidePalette palette, EvidenceStage stage) {
    return Semantics(
      label: 'Evidence stage step ${stage.stepIndex} of 4: ${stage.label}',
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: _hex(palette.inset),
          borderRadius: BorderRadius.circular(_radiusSm),
          border: Border.all(color: _hex(palette.controlBorder)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                for (var i = 1; i <= 4; i++)
                  Expanded(
                    child: Container(
                      height: 8,
                      margin: EdgeInsets.only(right: i < 4 ? 4 : 0),
                      decoration: BoxDecoration(
                        color: i <= stage.stepIndex
                            ? _hex(palette.accentSecondary)
                            : _hex(palette.card),
                        borderRadius: BorderRadius.circular(_radiusXs),
                        border: Border.all(
                          color: i <= stage.stepIndex
                              ? _hex(palette.accentSecondary)
                              : _hex(palette.controlBorder),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 2,
              children: [
                Text(
                  'Stage ${stage.stepIndex} of 4',
                  style: TextStyle(
                    fontFamily: 'JetBrains Mono',
                    fontSize: 12,
                    color: _hex(palette.secondaryText),
                  ),
                ),
                Text(
                  stage.label,
                  style: TextStyle(
                    fontFamily: 'JetBrains Mono',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: _hex(palette.accentSecondary),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDropCard(ChairsidePalette palette, PracticalDrop drop) {
    return _paperCard(
      palette,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _stampBadge(label: drop.badge, color: _hex(palette.accentSecondary)),
          const SizedBox(height: 8),
          Text(
            drop.headline,
            style: TextStyle(
              fontFamily: 'Newsreader',
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: _hex(palette.primaryText),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            drop.body,
            style: TextStyle(
              fontSize: 15,
              height: 1.55,
              color: _hex(palette.primaryText),
            ),
          ),
          const SizedBox(height: 10),
          _amberRuleInset(
            palette: palette,
            title: 'Skeptic note',
            body: drop.skepticNote,
          ),
        ],
      ),
    );
  }

  Widget _buildLifelines(ChairsidePalette palette, bool compact) {
    final visible = _sm.filterLifelines(
      _state,
      widget.seedBundle.lifelines,
      category: _lifelineCategory,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Practical Index',
          style: TextStyle(
            fontFamily: 'Newsreader',
            fontSize: 28,
            fontWeight: FontWeight.w500,
            color: _hex(palette.primaryText),
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final cat in _lifelineCategories) ...[
                _pillButton(
                  palette: palette,
                  label: cat.$1 == 'all'
                      ? 'All ${widget.seedBundle.lifelines.length}'
                      : cat.$2,
                  selected: _lifelineCategory == cat.$1,
                  onTap: () => setState(() => _lifelineCategory = cat.$1),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        Semantics(
          button: true,
          toggled: _state.includeKidsPrograms,
          label: AppCopy.kidsToggleLabel,
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            decoration: BoxDecoration(
              color: _state.includeKidsPrograms
                  ? _hex(palette.accentSecondary)
                  : _hex(palette.card),
              borderRadius: BorderRadius.circular(_radiusSm),
              border: Border.all(color: _hex(palette.accentSecondary)),
            ),
            child: CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              onPressed: () => setState(
                () => _state = _sm.setIncludeKidsPrograms(
                  _state,
                  !_state.includeKidsPrograms,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    CupertinoIcons.person_2,
                    size: 18,
                    color: _state.includeKidsPrograms
                        ? _hex(palette.primaryCtaText)
                        : _hex(palette.accentSecondary),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      compact ? 'Kids at home' : AppCopy.kidsToggleLabel,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _state.includeKidsPrograms
                            ? _hex(palette.primaryCtaText)
                            : _hex(palette.accentSecondary),
                      ),
                    ),
                  ),
                  Text(
                    _state.includeKidsPrograms ? 'ON' : 'OFF',
                    style: TextStyle(
                      fontFamily: 'JetBrains Mono',
                      fontSize: 12,
                      color: _state.includeKidsPrograms
                          ? _hex(palette.primaryCtaText)
                          : _hex(palette.accentSecondary),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        for (final item in visible) _buildLifelineCard(palette, item),
      ],
    );
  }

  Widget _buildLifelineCard(ChairsidePalette palette, LifelineProgram item) {
    final color = switch (item.liveStatus) {
      LifelineLiveStatus.open => _hex(palette.statusOpen),
      LifelineLiveStatus.waitlistSeasonal => _hex(palette.statusWaitlist),
      LifelineLiveStatus.paused => _hex(palette.statusPaused),
      LifelineLiveStatus.verifyOnSite => _hex(palette.statusVerify),
    };
    return _paperCard(
      palette,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: _hex(palette.controlBorder)),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    _stampBadge(label: item.liveStatus.label, color: color),
                    Text(
                      '~${item.applyMinutes} min apply',
                      style: TextStyle(
                        fontFamily: 'JetBrains Mono',
                        fontSize: 12,
                        color: _hex(palette.secondaryText),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  item.name,
                  style: TextStyle(
                    fontFamily: 'Newsreader',
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: _hex(palette.primaryText),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _labeledLine(palette, 'What it actually is', item.whatItActuallyIs),
          const SizedBox(height: 8),
          _labeledLine(
            palette,
            'Who really qualifies',
            item.whoReallyQualifies,
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _hex(palette.inset),
              borderRadius: BorderRadius.circular(_radiusSm),
              border: Border.all(color: _hex(palette.controlBorder)),
            ),
            child: _labeledLine(
              palette,
              'The catch',
              item.theCatch,
              labelColor: _hex(palette.accentPrimary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResets(ChairsidePalette palette, bool compact) {
    final resets = widget.seedBundle.resets;
    final idx = _selectedResetIndex < resets.length ? _selectedResetIndex : 0;
    final reset = resets[idx];
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final durLabel = _formatDuration(reset.durationSeconds);
    final trackLabel = 'TRACK ${(idx + 1).toString().padLeft(2, '0')}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Grounded Resets',
          style: TextStyle(
            fontFamily: 'Newsreader',
            fontSize: 28,
            fontWeight: FontWeight.w500,
            color: _hex(palette.primaryText),
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < resets.length; i++) ...[
                _pillButton(
                  palette: palette,
                  label: _situationLabel(resets[i].situation),
                  selected: i == idx,
                  onTap: () => setState(() {
                    _selectedResetIndex = i;
                    _voicePlaying = false;
                  }),
                ),
                if (i != resets.length - 1) const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: _hex(palette.card),
            borderRadius: BorderRadius.circular(_radiusMd),
            border: Border.all(color: _hex(palette.controlBorder)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: _hex(palette.controlBorder)),
                  ),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.start,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$trackLabel - $durLabel',
                          style: TextStyle(
                            fontFamily: 'JetBrains Mono',
                            fontSize: 12,
                            color: _hex(palette.secondaryText),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          reset.title,
                          style: TextStyle(
                            fontFamily: 'Newsreader',
                            fontSize: 22,
                            fontWeight: FontWeight.w600,
                            color: _hex(palette.primaryText),
                          ),
                        ),
                      ],
                    ),
                    _stampBadge(
                      label: _mechanismLabel(reset.evidenceMechanism),
                      color: _hex(palette.accentSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _hex(palette.inset),
                  borderRadius: BorderRadius.circular(_radiusSm),
                  border: Border.all(color: _hex(palette.controlBorder)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (compact)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _primaryActionButton(
                            palette: palette,
                            label: _voicePlaying ? 'Stop voice' : 'Play voice',
                            icon: _voicePlaying
                                ? CupertinoIcons.pause_fill
                                : CupertinoIcons.play_fill,
                            onTap: () async {
                              if (_voicePlaying) {
                                await widget.hostBridge.ttsStop();
                              } else {
                                await widget.hostBridge.ttsSpeak(
                                  reset.transcript,
                                );
                              }
                              if (mounted) {
                                setState(() => _voicePlaying = !_voicePlaying);
                              }
                            },
                          ),
                          const SizedBox(height: 8),
                          _outlinedActionButton(
                            palette: palette,
                            label: _hapticEnabled
                                ? 'Haptic pulse ON'
                                : 'Haptic pulse OFF',
                            icon: CupertinoIcons.radiowaves_right,
                            onTap: () async {
                              final next = !_hapticEnabled;
                              if (next) {
                                await widget.hostBridge.hapticStart(
                                  intensityMilli:
                                      reset.hapticPattern.intensityMilli,
                                );
                              } else {
                                await widget.hostBridge.hapticStop();
                              }
                              if (mounted) {
                                setState(() => _hapticEnabled = next);
                              }
                            },
                          ),
                        ],
                      )
                    else
                      Row(
                        children: [
                          Expanded(
                            child: _primaryActionButton(
                              palette: palette,
                              label: _voicePlaying
                                  ? 'Stop voice'
                                  : 'Play voice',
                              icon: _voicePlaying
                                  ? CupertinoIcons.pause_fill
                                  : CupertinoIcons.play_fill,
                              onTap: () async {
                                if (_voicePlaying) {
                                  await widget.hostBridge.ttsStop();
                                } else {
                                  await widget.hostBridge.ttsSpeak(
                                    reset.transcript,
                                  );
                                }
                                if (mounted) {
                                  setState(
                                    () => _voicePlaying = !_voicePlaying,
                                  );
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _outlinedActionButton(
                              palette: palette,
                              label: _hapticEnabled
                                  ? 'Haptic pulse ON'
                                  : 'Haptic pulse OFF',
                              icon: CupertinoIcons.radiowaves_right,
                              onTap: () async {
                                final next = !_hapticEnabled;
                                if (next) {
                                  await widget.hostBridge.hapticStart(
                                    intensityMilli:
                                        reset.hapticPattern.intensityMilli,
                                  );
                                } else {
                                  await widget.hostBridge.hapticStop();
                                }
                                if (mounted) {
                                  setState(() => _hapticEnabled = next);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 12),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 8,
                      runSpacing: 2,
                      children: [
                        Text(
                          _cadenceLabel(reset.hapticPattern),
                          style: TextStyle(
                            fontFamily: 'JetBrains Mono',
                            fontSize: 12,
                            color: _hex(palette.secondaryText),
                          ),
                        ),
                        Text(
                          '00:00 / $durLabel',
                          style: TextStyle(
                            fontFamily: 'JetBrains Mono',
                            fontSize: 12,
                            color: _hex(palette.secondaryText),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Semantics(
                      label: reduceMotion
                          ? 'Static Horizon Pacer bar for reduced motion'
                          : 'Horizon Pacer breathing bar',
                      child: Container(
                        height: 12,
                        width: double.infinity,
                        alignment: Alignment.centerLeft,
                        decoration: BoxDecoration(
                          color: _hex(palette.canvas),
                          borderRadius: BorderRadius.circular(_radiusPill),
                          border: Border.all(
                            color: _hex(palette.controlBorder),
                          ),
                        ),
                        child: FractionallySizedBox(
                          widthFactor: reduceMotion
                              ? 0.5
                              : (_voicePlaying ? 0.72 : 0.4),
                          child: Container(
                            decoration: BoxDecoration(
                              color: _hex(palette.accentSecondary),
                              borderRadius: BorderRadius.circular(_radiusPill),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'TRANSCRIPT (READABLE MUTED)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                  color: _hex(palette.secondaryText),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                reset.transcript,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.6,
                  color: _hex(palette.primaryText),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _hex(palette.inset),
                  borderRadius: BorderRadius.circular(_radiusSm),
                ),
                child: _labeledLine(
                  palette,
                  'Physiological mechanism',
                  '${_mechanismLabel(reset.evidenceMechanism)}. ${reset.subtitle}.',
                  labelColor: _hex(palette.accentSecondary),
                ),
              ),
              const SizedBox(height: 10),
              _amberRuleInset(
                palette: palette,
                title: 'Skeptic note',
                body: reset.skepticNote,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPrepAndShield(ChairsidePalette palette, bool compact) {
    final scripts = widget.seedBundle.scripts;
    final stillUs = widget.seedBundle.stillUsPrompts.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _paperCard(
          palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Clinic Visit Checklist',
                style: TextStyle(
                  fontFamily: 'Newsreader',
                  fontSize: 24,
                  fontWeight: FontWeight.w500,
                  color: _hex(palette.primaryText),
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 5,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(
                    CupertinoIcons.lock_fill,
                    size: 13,
                    color: _hex(palette.accentSecondary),
                  ),
                  Text(
                    'Stored only on this iPhone/iPad',
                    style: TextStyle(
                      fontFamily: 'JetBrains Mono',
                      fontSize: 12,
                      color: _hex(palette.accentSecondary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _notebookSection(
                palette: palette,
                heading: 'Questions for the oncologist',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_state.questions.isEmpty)
                      Text(
                        'No saved questions yet. Add one below or tap Add question to Visit Prep on any dispatch.',
                        style: TextStyle(
                          fontSize: 14,
                          color: _hex(palette.secondaryText),
                        ),
                      )
                    else
                      for (final q in _state.questions)
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: _hex(palette.controlBorder)
                                    .withValues(alpha: 0.35),
                              ),
                            ),
                          ),
                          child: Text(
                            '- $q',
                            style: TextStyle(
                              fontSize: 14,
                              color: _hex(palette.primaryText),
                            ),
                          ),
                        ),
                    const SizedBox(height: 10),
                    CupertinoTextField(
                      controller: _questionController,
                      maxLength: ChairsideState.maxQuestionRunes,
                      placeholder: 'Add one question (max 280 chars)',
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _hex(palette.canvas),
                        borderRadius: BorderRadius.circular(_radiusSm),
                        border: Border.all(color: _hex(palette.controlBorder)),
                      ),
                      style: TextStyle(color: _hex(palette.primaryText)),
                    ),
                    const SizedBox(height: 8),
                    _outlinedActionButton(
                      palette: palette,
                      label: 'Save question',
                      icon: CupertinoIcons.plus_circle,
                      onTap: () {
                        final text = _questionController.text.trim();
                        if (text.isEmpty || text.runes.length > 280) return;
                        setState(() {
                          _state = _sm.addQuestion(_state, text);
                          _questionController.clear();
                        });
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _notebookSection(
                palette: palette,
                heading: 'Symptoms and dates since last visit',
                child: Text(
                  _state.visitNotes.isEmpty
                      ? 'Note mild symptoms, fever readings, or dates here before clinic morning.'
                      : _state.visitNotes,
                  style: TextStyle(
                    fontSize: 14,
                    color: _hex(palette.secondaryText),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _notebookSection(
                palette: palette,
                heading: 'Meds and logistics to ask about',
                child: Text(
                  'Clinic signatures needed for financial or home-care forms, refill dates, and pharmacy delays.',
                  style: TextStyle(
                    fontSize: 14,
                    color: _hex(palette.secondaryText),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _primaryActionButton(
                palette: palette,
                label: 'Export 1-page print PDF',
                icon: CupertinoIcons.printer,
                onTap: () async {
                  final bytes = await VisitPrepPdfBuilder().buildPdf(
                    savedStories: widget.seedBundle.stories
                        .where((s) => _state.savedStoryIds.contains(s.id))
                        .toList(),
                    questions: _state.questions,
                    visitNotes: _state.visitNotes,
                    triage: _state.triage,
                  );
                  if (mounted) {
                    setState(
                      () => _pdfStatus =
                          'Prepared ${bytes.length} byte PDF locally.',
                    );
                  }
                },
              ),
              if (_pdfStatus != null) ...[
                const SizedBox(height: 8),
                Text(
                  _pdfStatus!,
                  style: TextStyle(
                    fontFamily: 'JetBrains Mono',
                    fontSize: 12,
                    color: _hex(palette.secondaryText),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Boundary Shield',
          style: TextStyle(
            fontFamily: 'Newsreader',
            fontSize: 24,
            fontWeight: FontWeight.w500,
            color: _hex(palette.primaryText),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Ready-to-send text replies for fielding group texts without guilt.',
          style: TextStyle(fontSize: 14, color: _hex(palette.secondaryText)),
        ),
        const SizedBox(height: 10),
        for (final script in scripts) ...[
          _paperCard(
            palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  script.title,
                  style: TextStyle(
                    fontFamily: 'Newsreader',
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: _hex(palette.primaryText),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _hex(palette.inset),
                    borderRadius: BorderRadius.circular(_radiusSm),
                  ),
                  child: Text(
                    _sm.interpolateScript(_state, script.body),
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: _hex(palette.primaryText),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                _outlinedActionButton(
                  palette: palette,
                  label: _copiedScriptIds.contains(script.id)
                      ? 'Copied reply'
                      : 'Copy text reply',
                  icon: CupertinoIcons.doc_on_doc,
                  onTap: () async {
                    final text = _sm.interpolateScript(_state, script.body);
                    await Clipboard.setData(ClipboardData(text: text));
                    await widget.hostBridge.share(text);
                    if (mounted) {
                      setState(() => _copiedScriptIds.add(script.id));
                    }
                  },
                ),
              ],
            ),
          ),
        ],
        _paperCard(
          palette,
          inset: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'STILL US - ${stillUs.minutes} MIN',
                style: TextStyle(
                  fontFamily: 'JetBrains Mono',
                  fontSize: 12,
                  color: _hex(palette.accentPrimary),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                stillUs.title,
                style: TextStyle(
                  fontFamily: 'Newsreader',
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                  color: _hex(palette.primaryText),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                stillUs.body,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: _hex(palette.primaryText),
                ),
              ),
            ],
          ),
        ),
        if (compact) const SizedBox(height: 8),
      ],
    );
  }

  Widget _buildBottomDock(ChairsidePalette palette) {
    const items = <(int, String, IconData, IconData)>[
      (0, AppCopy.pillarToday, CupertinoIcons.book, CupertinoIcons.book_fill),
      (
        1,
        AppCopy.pillarLifelines,
        CupertinoIcons.archivebox,
        CupertinoIcons.archivebox_fill,
      ),
      (
        2,
        AppCopy.pillarResets,
        CupertinoIcons.waveform_path,
        CupertinoIcons.waveform_path,
      ),
      (
        3,
        AppCopy.pillarPrepAndShield,
        CupertinoIcons.doc_text,
        CupertinoIcons.doc_text_fill,
      ),
    ];
    final orderedIndices = _state.comfort.dockHandedness == DockHandedness.right
        ? const [0, 1, 2, 3]
        : const [3, 2, 1, 0];

    return Container(
      decoration: BoxDecoration(
        color: _hex(palette.dock),
        border: Border(top: BorderSide(color: _hex(palette.controlBorder))),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Row(
        children: [
          for (final idx in orderedIndices)
            Expanded(
              child: Semantics(
                button: true,
                selected: _pillarIndex == idx,
                label: items[idx].$2,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: 56,
                    minWidth: 56,
                  ),
                  child: CupertinoButton(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 6,
                    ),
                    onPressed: () => setState(() => _pillarIndex = idx),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _pillarIndex == idx ? items[idx].$4 : items[idx].$3,
                          size: 20,
                          color: _pillarIndex == idx
                              ? _hex(palette.accentPrimary)
                              : _hex(palette.secondaryText),
                        ),
                        const SizedBox(height: 3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            items[idx].$2,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _pillarIndex == idx
                                  ? _hex(palette.accentPrimary)
                                  : _hex(palette.secondaryText),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSheetOverlay(ChairsidePalette palette, bool compact) {
    final isAbout = _sheet == _UtilitySheet.aboutComfort;
    return ColoredBox(
      color: const Color(0x88000000),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Container(
              decoration: BoxDecoration(
                color: _hex(palette.sheet),
                borderRadius: BorderRadius.circular(_radiusMd),
                border: Border.all(color: _hex(palette.controlBorder)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                    decoration: BoxDecoration(
                      color: _hex(palette.dock),
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(_radiusMd),
                        topRight: Radius.circular(_radiusMd),
                      ),
                      border: Border(
                        bottom: BorderSide(color: _hex(palette.controlBorder)),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            isAbout
                                ? 'About & Reading Comfort'
                                : '988 & Support',
                            style: TextStyle(
                              fontFamily: 'Newsreader',
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                              color: _hex(palette.primaryText),
                            ),
                          ),
                        ),
                        Semantics(
                          button: true,
                          label: 'Close sheet',
                          child: Container(
                            constraints: const BoxConstraints(
                              minHeight: 48,
                              minWidth: 48,
                            ),
                            decoration: BoxDecoration(
                              color: _hex(palette.card),
                              borderRadius: BorderRadius.circular(_radiusSm),
                              border: Border.all(
                                color: _hex(palette.controlBorder),
                              ),
                            ),
                            child: CupertinoButton(
                              padding: EdgeInsets.zero,
                              onPressed: () =>
                                  setState(() => _sheet = _UtilitySheet.none),
                              child: Icon(
                                CupertinoIcons.xmark,
                                size: 20,
                                color: _hex(palette.primaryText),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (isAbout)
                          ..._aboutComfortBody(palette, compact)
                        else
                          ..._supportSheetBody(palette),
                        const SizedBox(height: 16),
                        _primaryActionButton(
                          palette: palette,
                          label: 'Close',
                          onTap: () =>
                              setState(() => _sheet = _UtilitySheet.none),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _aboutComfortBody(ChairsidePalette palette, bool compact) {
    return [
      // Double-bordered Ex Libris letterpress bookplate dedication
      Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: _hex(palette.card),
          borderRadius: BorderRadius.circular(_radiusXs),
          border: Border.all(color: _hex(palette.controlBorder)),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          decoration: BoxDecoration(
            border: Border.all(color: _hex(palette.controlBorder)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                'EX LIBRIS - CHAIRSIDE',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'JetBrains Mono',
                  fontSize: 11,
                  letterSpacing: 0.8,
                  color: _hex(palette.secondaryText),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                AppCopy.dedicationHeading,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Newsreader',
                  fontStyle: FontStyle.italic,
                  fontSize: 22,
                  fontWeight: FontWeight.w500,
                  color: _hex(palette.primaryText),
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: 48,
                height: 1,
                color: _hex(palette.accentPrimary),
              ),
              const SizedBox(height: 12),
              Text(
                AppCopy.dedicationParagraphOne,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.55,
                  color: _hex(palette.primaryText),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                AppCopy.dedicationParagraphTwo,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.55,
                  color: _hex(palette.secondaryText),
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 18),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 8,
        runSpacing: 2,
        children: [
          Text(
            'COMFORT TEXT SCALE',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
              color: _hex(palette.primaryText),
            ),
          ),
          Text(
            'Dynamic Type up to 3.1x',
            style: TextStyle(
              fontFamily: 'JetBrains Mono',
              fontSize: 12,
              color: _hex(palette.secondaryText),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      _buildScaleSelector(palette, compact),
      const SizedBox(height: 16),
      Text(
        'PALETTE OVERRIDE',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
          color: _hex(palette.primaryText),
        ),
      ),
      const SizedBox(height: 8),
      _buildPaletteSelector(palette, compact),
      const SizedBox(height: 16),
      Text(
        'DOCK HANDEDNESS',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
          color: _hex(palette.primaryText),
        ),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _optionButton(
            palette: palette,
            label: 'Right thumb',
            selected: _state.comfort.dockHandedness == DockHandedness.right,
            onTap: () => setState(
              () => _state = _sm.updateComfort(
                _state,
                _state.comfort.copyWith(dockHandedness: DockHandedness.right),
              ),
            ),
          ),
          _optionButton(
            palette: palette,
            label: 'Left thumb',
            selected: _state.comfort.dockHandedness == DockHandedness.left,
            onTap: () => setState(
              () => _state = _sm.updateComfort(
                _state,
                _state.comfort.copyWith(dockHandedness: DockHandedness.left),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 16),
      _paperCard(
        palette,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Quiet, direct support',
              style: TextStyle(
                fontFamily: 'Newsreader',
                fontSize: 19,
                fontWeight: FontWeight.w600,
                color: _hex(palette.primaryText),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Free, confidential 24/7 support for either chair.',
              style: TextStyle(
                fontSize: 14,
                color: _hex(palette.secondaryText),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '${AppCopy.crisis988Label}: ${AppCopy.crisis988Number}',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: _hex(palette.primaryText),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${AppCopy.cancerHelplineLabel}: ${AppCopy.cancerHelplineNumber}',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: _hex(palette.primaryText),
              ),
            ),
          ],
        ),
      ),
      Text(
        AppCopy.nonMedicalDisclaimer,
        style: TextStyle(
          fontSize: 13,
          color: _hex(palette.secondaryText),
          height: 1.5,
        ),
      ),
    ];
  }

  Widget _buildScaleSelector(ChairsidePalette palette, bool compact) {
    const scales = [1.0, 1.2, 1.4];
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final s in scales) ...[
            _optionButton(
              palette: palette,
              label: '${s.toStringAsFixed(1)}x',
              mono: true,
              selected: _state.comfort.comfortScale == s,
              onTap: () => setState(
                () => _state = _sm.updateComfort(
                  _state,
                  _state.comfort.copyWith(comfortScale: s),
                ),
              ),
            ),
            if (s != scales.last) const SizedBox(height: 8),
          ],
        ],
      );
    }
    return Row(
      children: [
        for (final s in scales) ...[
          Expanded(
            child: _optionButton(
              palette: palette,
              label: '${s.toStringAsFixed(1)}x',
              mono: true,
              selected: _state.comfort.comfortScale == s,
              onTap: () => setState(
                () => _state = _sm.updateComfort(
                  _state,
                  _state.comfort.copyWith(comfortScale: s),
                ),
              ),
            ),
          ),
          if (s != scales.last) const SizedBox(width: 8),
        ],
      ],
    );
  }

  Widget _buildPaletteSelector(ChairsidePalette palette, bool compact) {
    const modes = <(_PaletteMode, String)>[
      (_PaletteMode.auto, 'Auto'),
      (_PaletteMode.daylight, 'Daylight'),
      (_PaletteMode.evening, 'Evening'),
      (_PaletteMode.highContrast, 'High Contrast'),
    ];
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final m in modes) ...[
            _optionButton(
              palette: palette,
              label: m.$2,
              selected: _paletteMode == m.$1,
              onTap: () => setState(() => _paletteMode = m.$1),
            ),
            if (m != modes.last) const SizedBox(height: 8),
          ],
        ],
      );
    }
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _optionButton(
                palette: palette,
                label: modes[0].$2,
                selected: _paletteMode == modes[0].$1,
                onTap: () => setState(() => _paletteMode = modes[0].$1),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _optionButton(
                palette: palette,
                label: modes[1].$2,
                selected: _paletteMode == modes[1].$1,
                onTap: () => setState(() => _paletteMode = modes[1].$1),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _optionButton(
                palette: palette,
                label: modes[2].$2,
                selected: _paletteMode == modes[2].$1,
                onTap: () => setState(() => _paletteMode = modes[2].$1),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _optionButton(
                palette: palette,
                label: modes[3].$2,
                selected: _paletteMode == modes[3].$1,
                onTap: () => setState(() => _paletteMode = modes[3].$1),
              ),
            ),
          ],
        ),
      ],
    );
  }

  List<Widget> _supportSheetBody(ChairsidePalette palette) {
    return [
      _paperCard(
        palette,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '24 / 7 - CALL OR TEXT',
              style: TextStyle(
                fontFamily: 'JetBrains Mono',
                fontSize: 12,
                color: _hex(palette.accentSecondary),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              AppCopy.crisis988Label,
              style: TextStyle(
                fontFamily: 'Newsreader',
                fontSize: 22,
                fontWeight: FontWeight.w500,
                color: _hex(palette.primaryText),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Free, confidential support from a trained counselor. Call or text ${AppCopy.crisis988Number}.',
              style: TextStyle(
                fontSize: 14,
                color: _hex(palette.secondaryText),
              ),
            ),
          ],
        ),
      ),
      _paperCard(
        palette,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'ONCOLOGY SOCIAL WORKERS',
              style: TextStyle(
                fontFamily: 'JetBrains Mono',
                fontSize: 12,
                color: _hex(palette.accentPrimary),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              AppCopy.cancerHelplineLabel,
              style: TextStyle(
                fontFamily: 'Newsreader',
                fontSize: 22,
                fontWeight: FontWeight.w500,
                color: _hex(palette.primaryText),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Call ${AppCopy.cancerHelplineNumber} for navigation and emotional support for either chair.',
              style: TextStyle(
                fontSize: 14,
                color: _hex(palette.secondaryText),
              ),
            ),
          ],
        ),
      ),
      _amberRuleInset(
        palette: palette,
        title: 'Urgent medical symptoms',
        body: "For fever, new shortness of breath, or infusion-line symptoms, call your oncology clinic's 24-hour nurse line first.",
      ),
      const SizedBox(height: 10),
      Text(
        AppCopy.nonMedicalDisclaimer,
        style: TextStyle(
          fontSize: 13,
          color: _hex(palette.secondaryText),
          height: 1.5,
        ),
      ),
    ];
  }

  Widget _paperCard(
    ChairsidePalette palette, {
    required Widget child,
    bool inset = false,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: inset ? _hex(palette.inset) : _hex(palette.card),
        borderRadius: BorderRadius.circular(_radiusSm),
        border: Border.all(color: _hex(palette.controlBorder)),
      ),
      child: child,
    );
  }

  Widget _amberRuleInset({
    required ChairsidePalette palette,
    required String title,
    required String body,
  }) {
    return ClipRRect(
      borderRadius: const BorderRadius.only(
        topRight: Radius.circular(_radiusSm),
        bottomRight: Radius.circular(_radiusSm),
      ),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _hex(palette.inset),
          border: Border(
            left: BorderSide(color: _hex(palette.accentPrimary), width: 3),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title.toUpperCase(),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4,
                color: _hex(palette.accentPrimary),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              body,
              style: TextStyle(
                fontSize: 14,
                height: 1.5,
                color: _hex(palette.primaryText),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _notebookSection({
    required ChairsidePalette palette,
    required String heading,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: _hex(palette.controlBorder).withValues(alpha: 0.55),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            heading.toUpperCase(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
              color: _hex(palette.accentPrimary),
            ),
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }

  Widget _labeledLine(
    ChairsidePalette palette,
    String label,
    String body, {
    Color? labelColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
            color: labelColor ?? _hex(palette.secondaryText),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          body,
          style: TextStyle(
            fontSize: 14,
            height: 1.5,
            color: _hex(palette.primaryText),
          ),
        ),
      ],
    );
  }

  Widget _stampBadge({required String label, required Color color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_radiusPill),
        border: Border.all(color: color),
      ),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.5,
          color: color,
        ),
      ),
    );
  }

  Widget _pillButton({
    required ChairsidePalette palette,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        decoration: BoxDecoration(
          color: selected ? _hex(palette.accentPrimary) : _hex(palette.card),
          borderRadius: BorderRadius.circular(_radiusPill),
          border: Border.all(
            color: selected
                ? _hex(palette.accentPrimary)
                : _hex(palette.controlBorder),
          ),
        ),
        child: CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          onPressed: onTap,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: selected
                  ? _hex(palette.primaryCtaText)
                  : _hex(palette.primaryText),
            ),
          ),
        ),
      ),
    );
  }

  Widget _optionButton({
    required ChairsidePalette palette,
    required String label,
    required bool selected,
    required VoidCallback onTap,
    bool mono = false,
  }) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        decoration: BoxDecoration(
          color: selected ? _hex(palette.accentPrimary) : _hex(palette.card),
          borderRadius: BorderRadius.circular(_radiusSm),
          border: Border.all(
            color: selected
                ? _hex(palette.accentPrimary)
                : _hex(palette.controlBorder),
          ),
        ),
        child: CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          onPressed: onTap,
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: mono ? 'JetBrains Mono' : 'Plus Jakarta Sans',
              fontSize: mono ? 14 : 13,
              fontWeight: FontWeight.w600,
              color: selected
                  ? _hex(palette.primaryCtaText)
                  : _hex(palette.primaryText),
            ),
          ),
        ),
      ),
    );
  }

  Widget _primaryActionButton({
    required ChairsidePalette palette,
    required String label,
    required VoidCallback onTap,
    IconData? icon,
  }) {
    final fg = _hex(palette.primaryCtaText);
    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      decoration: BoxDecoration(
        color: _hex(palette.accentPrimary),
        borderRadius: BorderRadius.circular(_radiusMd),
      ),
      child: CupertinoButton(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onPressed: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _outlinedActionButton({
    required ChairsidePalette palette,
    required String label,
    required VoidCallback onTap,
    IconData? icon,
    double minHeight = 52,
  }) {
    final fg = _hex(palette.primaryText);
    return Container(
      constraints: BoxConstraints(minHeight: minHeight),
      decoration: BoxDecoration(
        color: _hex(palette.card),
        borderRadius: BorderRadius.circular(_radiusSm),
        border: Border.all(color: _hex(palette.controlBorder)),
      ),
      child: CupertinoButton(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        onPressed: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 17, color: _hex(palette.accentPrimary)),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _situationLabel(String slug) => switch (slug) {
    'parked_car_before_clinic' => 'Car before walking in',
    'waiting_on_scan_results' => 'Waiting on scan results',
    'snapped_over_dishes' => 'Snapped over dishes',
    'two_forty_am_doomscroll' => '2:40 AM doomscroll',
    'insurance_hold_music' => 'Insurance hold music',
    'after_bad_news' => 'After hard news',
    'infusion_bay_restless' => 'Infusion chair',
    'guilt_about_taking_a_break' => 'Guilt on a break',
    'sunday_dread' => 'Sunday dread',
    'before_sleep' => 'Before sleep',
    'unsolicited_advice_rage' => 'Unsolicited advice',
    'first_day_home_from_hospital' => 'First day home',
    _ => slug.replaceAll('_', ' '),
  };

  String _mechanismLabel(String wire) => switch (wire) {
    'cyclic_sighing_rct' => 'Cyclic sighing',
    'act_cognitive_defusion' => 'Cognitive defusion',
    'threat_system_compassion' => 'Threat-system reset',
    'cbt_i_stimulus_control' => 'Sleep stimulus control',
    'somatic_pmr' => 'Muscle release',
    'dyadic_coping' => 'Partner grounding',
    _ => wire.replaceAll('_', ' '),
  };

  String _cadenceLabel(HapticPattern p) {
    final inSec = (p.inhaleMs / 1000).round();
    final topSec = (p.topUpInhaleMs / 1000).round();
    final exSec = (p.exhaleMs / 1000).round();
    if (topSec > 0) {
      return 'HORIZON PACER - ${inSec}s+${topSec}s IN - ${exSec}s OUT';
    }
    return 'HORIZON PACER - ${inSec}s IN - ${exSec}s OUT';
  }

  String _formatDuration(int totalSeconds) {
    final mins = totalSeconds ~/ 60;
    final secs = totalSeconds % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }
}
