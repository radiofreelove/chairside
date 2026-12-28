import 'package:chairside_core/chairside_core.dart';
import 'package:cupertino_ui/cupertino_ui.dart';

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

enum _UtilitySheet { none, support, comfort, about }

final class _ChairsideAppState extends State<ChairsideApp> {
  static const ChairsideStateMachine _sm = ChairsideStateMachine();
  late ChairsideState _state;
  late int _pillarIndex;
  _UtilitySheet _sheet = _UtilitySheet.none;
  String _lifelineCategory = 'all';
  final Set<String> _expandedStoryIds = {};
  final TextEditingController _questionController = TextEditingController();
  bool _hapticRunning = false;
  String? _pdfStatus;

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

  ChairsidePalette get _palette {
    return widget.seedBundle.palettes[_state.comfort.paletteId] ??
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

  @override
  Widget build(BuildContext context) {
    final palette = _palette;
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
    final canvas = _hex(palette.canvas);

    return CupertinoPageScaffold(
      backgroundColor: canvas,
      child: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                _buildUtilityStrip(palette),
                Expanded(
                  child: isWide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              flex: 5,
                              child: _buildPillarContent(
                                palette,
                                scale,
                                showSecondaryPane: true,
                              ),
                            ),
                            Container(
                              width: 1,
                              color: _hex(palette.controlBorder),
                            ),
                            Expanded(
                              flex: 4,
                              child: _buildIpadCompanionPane(palette),
                            ),
                          ],
                        )
                      : Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 680),
                            child: _buildPillarContent(
                              palette,
                              scale,
                              showSecondaryPane: false,
                            ),
                          ),
                        ),
                ),
                _buildDock(palette),
              ],
            ),
            if (_sheet != _UtilitySheet.none) _buildSheetOverlay(palette),
          ],
        ),
      ),
    );
  }

  Widget _buildUtilityStrip(ChairsidePalette palette) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: _hex(palette.dock),
        border: Border(bottom: BorderSide(color: _hex(palette.controlBorder))),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _utilityButton(
            palette: palette,
            label: '988 & Support',
            onTap: () => setState(() => _sheet = _UtilitySheet.support),
          ),
          _utilityButton(
            palette: palette,
            label: 'Comfort',
            onTap: () => setState(() => _sheet = _UtilitySheet.comfort),
          ),
          _utilityButton(
            palette: palette,
            label: 'About',
            onTap: () => setState(() => _sheet = _UtilitySheet.about),
          ),
        ],
      ),
    );
  }

  Widget _utilityButton({
    required ChairsidePalette palette,
    required String label,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        child: CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          color: _hex(palette.card),
          borderRadius: BorderRadius.circular(24),
          onPressed: onTap,
          child: Text(
            label,
            style: TextStyle(
              color: _hex(palette.primaryText),
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPillarContent(
    ChairsidePalette palette,
    double scale, {
    required bool showSecondaryPane,
  }) {
    final content = switch (_pillarIndex) {
      0 => _buildToday(palette, scale),
      1 => _buildLifelines(palette),
      2 => _buildResets(palette),
      _ => _buildPrepAndShield(palette),
    };
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: content,
    );
  }

  Widget _buildIpadCompanionPane(ChairsidePalette palette) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Quiet Companion',
            style: TextStyle(
              fontFamily: 'Newsreader',
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: _hex(palette.primaryText),
            ),
          ),
          const SizedBox(height: 12),
          _card(
            palette,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Saved for next visit: ${_state.savedStoryIds.length} stories, ${_state.questions.length} questions',
                  style: TextStyle(color: _hex(palette.primaryText)),
                ),
                const SizedBox(height: 8),
                Text(
                  AppCopy.nonMedicalDisclaimer,
                  style: TextStyle(
                    color: _hex(palette.secondaryText),
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToday(ChairsidePalette palette, double scale) {
    final ordered = _sm.orderStoriesForLens(
      widget.seedBundle.stories,
      _state.lens,
    );
    final rawTitleSize = 28.0 * scale;
    final cappedTitle = rawTitleSize > 52.0 ? 52.0 : rawTitleSize;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'CHAIRSIDE EDITION',
          style: TextStyle(
            fontFamily: 'JetBrains Mono',
            fontSize: 12,
            color: _hex(palette.secondaryText),
          ),
        ),
        const SizedBox(height: 6),
        MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.noScaling),
          child: Text(
            'Today',
            style: TextStyle(
              fontFamily: 'Newsreader',
              fontSize: cappedTitle,
              fontWeight: FontWeight.w600,
              color: _hex(palette.primaryText),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final lens in PerspectiveLens.values)
              _pillButton(
                palette: palette,
                label: lens.label,
                selected: _state.lens == lens,
                onTap: () =>
                    setState(() => _state = _sm.selectLens(_state, lens)),
              ),
          ],
        ),
        const SizedBox(height: 16),
        for (final story in ordered) _buildStoryCard(palette, story),
        for (final drop in widget.seedBundle.drops)
          _buildDropCard(palette, drop),
        _card(
          palette,
          Column(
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

  Widget _buildStoryCard(ChairsidePalette palette, ResearchStory story) {
    final expanded = _expandedStoryIds.contains(story.id);
    final saved = _state.savedStoryIds.contains(story.id);
    return _card(
      palette,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            story.badge.toUpperCase(),
            style: TextStyle(
              fontFamily: 'JetBrains Mono',
              fontSize: 12,
              color: _hex(palette.accentPrimary),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            story.headline,
            style: TextStyle(
              fontFamily: 'Newsreader',
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: _hex(palette.primaryText),
            ),
          ),
          const SizedBox(height: 8),
          _buildEvidenceMeter(palette, story.evidenceStage),
          const SizedBox(height: 8),
          Text(
            story.whyItMatters,
            style: TextStyle(color: _hex(palette.primaryText)),
          ),
          const SizedBox(height: 8),
          for (final t in story.takeaways)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${t.label}: ${t.text}',
                style: TextStyle(
                  color: _hex(palette.secondaryText),
                  fontSize: 14,
                ),
              ),
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _pillButton(
                palette: palette,
                label: expanded ? 'Hide study notes' : 'How it worked',
                selected: expanded,
                onTap: () => setState(() {
                  if (!expanded) {
                    _expandedStoryIds.add(story.id);
                  } else {
                    _expandedStoryIds.remove(story.id);
                  }
                }),
              ),
              _pillButton(
                palette: palette,
                label: saved ? 'Saved' : 'Save',
                selected: saved,
                onTap: () => setState(
                  () => _state = _sm.toggleSavedStory(_state, story.id),
                ),
              ),
            ],
          ),
          if (expanded) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _hex(palette.inset),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    story.howItWorks,
                    style: TextStyle(
                      color: _hex(palette.primaryText),
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Still missing: ${story.whatsMissing}',
                    style: TextStyle(
                      color: _hex(palette.secondaryText),
                      fontSize: 14,
                    ),
                  ),
                  for (final g in story.glossary) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${g.term}: ${g.definition}',
                      style: TextStyle(
                        color: _hex(palette.primaryText),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEvidenceMeter(ChairsidePalette palette, EvidenceStage stage) {
    return Semantics(
      label: 'Evidence stage step ${stage.stepIndex} of 4: ${stage.label}',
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
                          : _hex(palette.inset),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: _hex(palette.controlBorder)),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Stage ${stage.stepIndex}/4: ${stage.label}',
            style: TextStyle(
              fontFamily: 'JetBrains Mono',
              fontSize: 12,
              color: _hex(palette.secondaryText),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDropCard(ChairsidePalette palette, PracticalDrop drop) {
    return _card(
      palette,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            drop.badge.toUpperCase(),
            style: TextStyle(
              fontFamily: 'JetBrains Mono',
              fontSize: 12,
              color: _hex(palette.accentSecondary),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            drop.headline,
            style: TextStyle(
              fontFamily: 'Newsreader',
              fontSize: 19,
              fontWeight: FontWeight.w600,
              color: _hex(palette.primaryText),
            ),
          ),
          const SizedBox(height: 6),
          Text(drop.body, style: TextStyle(color: _hex(palette.primaryText))),
          const SizedBox(height: 6),
          Text(
            'Limit: ${drop.skepticNote}',
            style: TextStyle(color: _hex(palette.secondaryText), fontSize: 14),
          ),
        ],
      ),
    );
  }

  Widget _buildLifelines(ChairsidePalette palette) {
    final visible = _sm.filterLifelines(
      _state,
      widget.seedBundle.lifelines,
      category: _lifelineCategory,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Lifelines',
          style: TextStyle(
            fontFamily: 'Newsreader',
            fontSize: 28,
            fontWeight: FontWeight.w600,
            color: _hex(palette.primaryText),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _pillButton(
              palette: palette,
              label: 'All',
              selected: _lifelineCategory == 'all',
              onTap: () => setState(() => _lifelineCategory = 'all'),
            ),
            _pillButton(
              palette: palette,
              label: 'Money',
              selected: _lifelineCategory == 'money_and_bills',
              onTap: () =>
                  setState(() => _lifelineCategory = 'money_and_bills'),
            ),
            _pillButton(
              palette: palette,
              label: 'House',
              selected: _lifelineCategory == 'house_and_meals',
              onTap: () =>
                  setState(() => _lifelineCategory = 'house_and_meals'),
            ),
            _pillButton(
              palette: palette,
              label: 'Work',
              selected: _lifelineCategory == 'work_and_legal',
              onTap: () => setState(() => _lifelineCategory = 'work_and_legal'),
            ),
            _pillButton(
              palette: palette,
              label: AppCopy.kidsToggleLabel,
              selected: _state.includeKidsPrograms,
              onTap: () => setState(
                () => _state = _sm.setIncludeKidsPrograms(
                  _state,
                  !_state.includeKidsPrograms,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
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
    final glyph = switch (item.liveStatus) {
      LifelineLiveStatus.open => '●',
      LifelineLiveStatus.waitlistSeasonal => '▲',
      LifelineLiveStatus.paused => '■',
      LifelineLiveStatus.verifyOnSite => '◇',
    };
    return _card(
      palette,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            label: 'Status: ${item.liveStatus.label}',
            child: Text(
              '$glyph ${item.liveStatus.label}',
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.name,
            style: TextStyle(
              fontFamily: 'Newsreader',
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: _hex(palette.primaryText),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.whatItActuallyIs,
            style: TextStyle(color: _hex(palette.primaryText)),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _hex(palette.inset),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'The catch: ${item.theCatch}',
              style: TextStyle(color: _hex(palette.primaryText), fontSize: 14),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResets(ChairsidePalette palette) {
    final reset = widget.seedBundle.resets.first;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Resets',
          style: TextStyle(
            fontFamily: 'Newsreader',
            fontSize: 28,
            fontWeight: FontWeight.w600,
            color: _hex(palette.primaryText),
          ),
        ),
        const SizedBox(height: 12),
        _card(
          palette,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                reset.title,
                style: TextStyle(
                  fontFamily: 'Newsreader',
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: _hex(palette.primaryText),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                reset.skepticNote,
                style: TextStyle(
                  color: _hex(palette.secondaryText),
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 12),
              Semantics(
                label: reduceMotion
                    ? 'Static breath step bar for reduced motion'
                    : 'Calm breath horizon pacer',
                child: Container(
                  height: 56,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _hex(palette.inset),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _hex(palette.controlBorder)),
                  ),
                  child: Container(
                    width: reduceMotion ? 120 : 96,
                    height: 12,
                    decoration: BoxDecoration(
                      color: _hex(palette.accentSecondary),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _pillButton(
                    palette: palette,
                    label: _hapticRunning ? 'Stop pacing' : 'Start pacing',
                    selected: _hapticRunning,
                    onTap: () async {
                      if (_hapticRunning) {
                        await widget.hostBridge.hapticStop();
                      } else {
                        await widget.hostBridge.hapticStart(
                          intensityMilli: reset.hapticPattern.intensityMilli,
                        );
                      }
                      if (mounted) {
                        setState(() => _hapticRunning = !_hapticRunning);
                      }
                    },
                  ),
                  _pillButton(
                    palette: palette,
                    label: 'Read aloud offline',
                    selected: false,
                    onTap: () => widget.hostBridge.ttsSpeak(reset.transcript),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                reset.transcript,
                style: TextStyle(
                  color: _hex(palette.primaryText),
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPrepAndShield(ChairsidePalette palette) {
    final script = widget.seedBundle.scripts.first;
    final stillUs = widget.seedBundle.stillUsPrompts.first;
    final interpolated = _sm.interpolateScript(_state, script.body);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Prep & Shield',
          style: TextStyle(
            fontFamily: 'Newsreader',
            fontSize: 28,
            fontWeight: FontWeight.w600,
            color: _hex(palette.primaryText),
          ),
        ),
        const SizedBox(height: 12),
        _card(
          palette,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Private care-team questions (max 280 chars)',
                style: TextStyle(
                  color: _hex(palette.primaryText),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              CupertinoTextField(
                controller: _questionController,
                maxLength: ChairsideState.maxQuestionRunes,
                placeholder: 'Add one question for your next visit',
                style: TextStyle(color: _hex(palette.primaryText)),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _pillButton(
                    palette: palette,
                    label: 'Save question',
                    selected: false,
                    onTap: () {
                      final text = _questionController.text.trim();
                      if (text.isEmpty || text.runes.length > 280) return;
                      setState(() {
                        _state = _sm.addQuestion(_state, text);
                        _questionController.clear();
                      });
                    },
                  ),
                  _pillButton(
                    palette: palette,
                    label: 'Build PDF handout',
                    selected: false,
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
                ],
              ),
              if (_pdfStatus != null) ...[
                const SizedBox(height: 6),
                Text(
                  _pdfStatus!,
                  style: TextStyle(
                    color: _hex(palette.secondaryText),
                    fontSize: 13,
                  ),
                ),
              ],
              for (final q in _state.questions) ...[
                const SizedBox(height: 6),
                Text(
                  '- $q',
                  style: TextStyle(
                    color: _hex(palette.primaryText),
                    fontSize: 14,
                  ),
                ),
              ],
            ],
          ),
        ),
        _card(
          palette,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                script.title,
                style: TextStyle(
                  color: _hex(palette.primaryText),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                interpolated,
                style: TextStyle(
                  color: _hex(palette.primaryText),
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 8),
              _pillButton(
                palette: palette,
                label: 'Share script',
                selected: false,
                onTap: () => widget.hostBridge.share(interpolated),
              ),
            ],
          ),
        ),
        _card(
          palette,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                stillUs.title,
                style: TextStyle(
                  color: _hex(palette.primaryText),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                stillUs.body,
                style: TextStyle(
                  color: _hex(palette.primaryText),
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDock(ChairsidePalette palette) {
    const labels = [
      AppCopy.pillarToday,
      AppCopy.pillarLifelines,
      AppCopy.pillarResets,
      AppCopy.pillarPrepAndShield,
    ];
    final orderedIndices = _state.comfort.dockHandedness == DockHandedness.right
        ? const [0, 1, 2, 3]
        : const [3, 2, 1, 0];
    return Container(
      decoration: BoxDecoration(
        color: _hex(palette.dock),
        border: Border(top: BorderSide(color: _hex(palette.controlBorder))),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Row(
        children: [
          for (final idx in orderedIndices)
            Expanded(
              child: Semantics(
                button: true,
                selected: _pillarIndex == idx,
                label: labels[idx],
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: 56,
                    minWidth: 56,
                  ),
                  child: CupertinoButton(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 8,
                    ),
                    color: _pillarIndex == idx
                        ? _hex(palette.accentPrimary)
                        : null,
                    borderRadius: BorderRadius.circular(12),
                    onPressed: () => setState(() => _pillarIndex = idx),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        labels[idx],
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _pillarIndex == idx
                              ? _hex(palette.primaryCtaText)
                              : _hex(palette.primaryText),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSheetOverlay(ChairsidePalette palette) {
    return ColoredBox(
      color: const Color(0x88000000),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: _hex(palette.sheet),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _hex(palette.controlBorder)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_sheet == _UtilitySheet.support) ...[
                    Text(
                      '988 & Support',
                      style: TextStyle(
                        fontFamily: 'Newsreader',
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                        color: _hex(palette.primaryText),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      AppCopy.nonMedicalDisclaimer,
                      style: TextStyle(color: _hex(palette.primaryText)),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${AppCopy.crisis988Label}: call or text ${AppCopy.crisis988Number}',
                      style: TextStyle(
                        color: _hex(palette.primaryText),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${AppCopy.cancerHelplineLabel}: ${AppCopy.cancerHelplineNumber}',
                      style: TextStyle(
                        color: _hex(palette.primaryText),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ] else if (_sheet == _UtilitySheet.comfort) ...[
                    Text(
                      'Comfort',
                      style: TextStyle(
                        fontFamily: 'Newsreader',
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                        color: _hex(palette.primaryText),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final entry in widget.seedBundle.palettes.entries)
                          _pillButton(
                            palette: palette,
                            label: entry.value.label,
                            selected: _state.comfort.paletteId == entry.key,
                            onTap: () => setState(
                              () => _state = _sm.updateComfort(
                                _state,
                                _state.comfort.copyWith(paletteId: entry.key),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final s in const [1.0, 1.2, 1.4])
                          _pillButton(
                            palette: palette,
                            label: '${s}x text',
                            selected: _state.comfort.comfortScale == s,
                            onTap: () => setState(
                              () => _state = _sm.updateComfort(
                                _state,
                                _state.comfort.copyWith(comfortScale: s),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ] else if (_sheet == _UtilitySheet.about) ...[
                    Text(
                      'About Chairside',
                      style: TextStyle(
                        fontFamily: 'Newsreader',
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                        color: _hex(palette.primaryText),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      AppCopy.dedicationHeading,
                      style: TextStyle(
                        fontFamily: 'Newsreader',
                        fontSize: 19,
                        fontWeight: FontWeight.w600,
                        color: _hex(palette.accentPrimary),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      AppCopy.dedicationParagraphOne,
                      style: TextStyle(color: _hex(palette.primaryText)),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      AppCopy.dedicationParagraphTwo,
                      style: TextStyle(color: _hex(palette.primaryText)),
                    ),
                  ],
                  const SizedBox(height: 14),
                  _pillButton(
                    palette: palette,
                    label: 'Close',
                    selected: true,
                    onTap: () => setState(() => _sheet = _UtilitySheet.none),
                  ),
                ],
              ),
            ),
          ),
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
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: CupertinoButton(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        color: selected ? _hex(palette.accentPrimary) : _hex(palette.card),
        borderRadius: BorderRadius.circular(26),
        onPressed: onTap,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: selected
                ? _hex(palette.primaryCtaText)
                : _hex(palette.primaryText),
          ),
        ),
      ),
    );
  }

  Widget _card(ChairsidePalette palette, Widget child) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _hex(palette.card),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _hex(palette.controlBorder)),
      ),
      child: child,
    );
  }
}
