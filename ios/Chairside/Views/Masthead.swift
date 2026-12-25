import SwiftUI

/// Where the reader is in the edition, in words and in panes.
struct EditionPlace: Hashable, Sendable {
  /// The open story, counted from 1, or nil at the end.
  let current: Int?

  /// The number of stories.
  let total: Int

  /// What the reader sees and hears.
  let words: String

  /// The place of a story.
  static func story(_ current: Int, of total: Int) -> EditionPlace {
    EditionPlace(
      current: current, total: total,
      words: ChairsideCopy.storyPosition(current: current, total: total))
  }

  /// The end of a list of stories.
  static func end(of total: Int, words: String = ChairsideCopy.railEnd) -> EditionPlace {
    EditionPlace(current: nil, total: total, words: words)
  }

  /// Whether there is a pane for every story.
  ///
  /// An edition always has one. A long list of saved stories does not.
  var hasPanes: Bool { (1...ChairsideLimits.maxStories).contains(total) }
}

/// The heights and text sizes of the header of one page.
///
/// Everything is measured before it is drawn, so a page knows from its first
/// frame where its story starts, and the header can fold without a jump.
struct MastheadLayout: Equatable, Sendable {
  private typealias Space = ChairsideLayoutTokens.Space

  /// One line under the name.
  struct Line: Hashable, Sendable {
    let text: String
    let style: ChairsideTypeStyle
    let ink: Ink
    let top: Double
    let bottom: Double
  }

  /// The height before anything folds.
  let full: Double

  /// The height after everything has folded.
  let strip: Double

  /// Where the name starts on an open header.
  let nameTop: Double

  /// The size of the name on an open header.
  let namePoints: Double

  /// Where the name starts in the strip.
  let stripNameTop: Double

  /// The size of the name in the strip.
  let stripNamePoints: Double

  /// A mode line kept in the compact strip, such as Saved stories on later pages.
  let stripLine: Line?

  /// The day and the lines after it. The strip of a later page has none.
  let lines: [Line]

  /// Where the last line ends, or the name if there is no line.
  let linesBottom: Double

  /// The reader's place, or nil when there is no story.
  let place: EditionPlace?

  /// The height of the panes and the words that say the place.
  let placeHeight: Double

  /// The size of those words.
  let placePoints: Double

  /// Whether those words stand beside the panes and not under them.
  let placeIsBesidePanes: Bool

  /// Whether the page behind the header shows through.
  let isClear: Bool

  /// Whether the header leaves with the page. The header of a story folds and
  /// stays, until text is very large.
  let scrollsAway: Bool

  /// The header of the first page, with the day of the edition or saved mode.
  @MainActor
  static func opening(
    _ theme: ChairsideTheme, date: ChairsideDate?, savedOnly: Bool = false, place: EditionPlace?
  ) -> MastheadLayout {
    var words = [
      (ChairsideCopy.mastheadPresenceLine, ChairsideType.note, Ink.primary),
      (ChairsideCopy.mastheadDisclaimer, ChairsideType.caption, Ink.secondary),
    ]
    if savedOnly {
      words.insert((ChairsideCopy.mastheadSaved, ChairsideType.date, .primary), at: 0)
    } else if let date {
      words.insert((date.editionText, ChairsideType.date, .primary), at: 0)
    }
    return MastheadLayout(theme, words: words, place: place, isClear: false)
  }

  /// The strip of a later page. A clear one lets the light behind it show.
  @MainActor
  static func strip(
    _ theme: ChairsideTheme, place: EditionPlace?, savedOnly: Bool = false, isClear: Bool = false
  ) -> MastheadLayout {
    MastheadLayout(
      theme, words: [], stripMode: savedOnly ? ChairsideCopy.mastheadSaved : nil, place: place,
      isClear: isClear)
  }

  @MainActor
  private init(
    _ theme: ChairsideTheme, words: [(String, ChairsideTypeStyle, Ink)], stripMode: String? = nil,
    place: EditionPlace?, isClear: Bool
  ) {
    let room = theme.textWidth
    let name = ChairsideCopy.mastheadTitle
    let fittedNamePoints = theme.pointsForWholeWords(
      name, in: ChairsideType.masthead, room: room)
    func fitted(_ style: ChairsideTypeStyle) -> Double {
      min(theme.points(style), fittedNamePoints)
    }
    func nameHeight(_ points: Double) -> Double {
      theme.lineHeight(ChairsideType.masthead, points: points)
    }

    self.place = place
    self.isClear = isClear
    scrollsAway = isClear || theme.isVeryLarge

    // The place: panes, and words beside them or under them.
    let placeWords = place?.words ?? ""
    let points = theme.pointsForWholeWords(
      placeWords, in: ChairsideType.date, room: room, onOneLine: true)
    placePoints = points
    var placeHeight = 0.0
    var isBesidePanes = false
    if let place {
      let wordsHeight = theme.height(
        of: placeWords, in: ChairsideType.date, points: points, room: room)
      placeHeight = wordsHeight
      if place.hasPanes {
        let railWidth = RailDrawing(total: place.total).width * theme.drawingScale
        let railHeight = RailDrawing.height * theme.drawingScale
        let wordsWidth = theme.width(of: placeWords, in: ChairsideType.date, points: points)
        isBesidePanes = railWidth + Space.m + wordsWidth <= room
        placeHeight =
          isBesidePanes ? max(railHeight, wordsHeight) : railHeight + Space.xs + wordsHeight
      }
    }
    placeIsBesidePanes = isBesidePanes
    self.placeHeight = placeHeight

    // The strip. One that scrolls away can give large letters room to breathe.
    let railGap = theme.isVeryLarge ? Space.m : Space.xs
    stripNamePoints = fitted(ChairsideType.sheetTitle)
    stripNameTop = theme.safeTop + Self.stripTop
    var stripBottomOfName = stripNameTop + nameHeight(stripNamePoints)
    if let stripMode {
      let top = stripBottomOfName + Space.xs
      let bottom = top + theme.height(of: stripMode, in: ChairsideType.date, room: room)
      stripLine = Line(
        text: stripMode, style: ChairsideType.date, ink: .primary, top: top, bottom: bottom)
      stripBottomOfName = bottom
    } else {
      stripLine = nil
    }
    let stripPlace = place == nil ? 0 : railGap + placeHeight
    let stripContent =
      (stripBottomOfName - theme.safeTop) + stripPlace + Self.stripBottom
    strip = theme.safeTop + max(ChairsideLayoutTokens.Page.mastheadMinHeight, stripContent)

    // The open header.
    namePoints = fitted(ChairsideType.masthead)
    nameTop = theme.safeTop + (theme.height < 600 ? Space.m : Space.xl)
    var bottom = nameTop + nameHeight(namePoints)
    lines = words.map { text, style, ink in
      let top = bottom + Space.xs
      bottom = top + theme.height(of: text, in: style, room: room)
      return Line(text: text, style: style, ink: ink, top: top, bottom: bottom)
    }
    linesBottom = bottom
    let openPlace = place == nil ? 0 : Space.xl + placeHeight
    full = words.isEmpty ? strip : max(bottom + openPlace + Self.railBottom, strip)
  }

  private static let stripTop: Double = 2

  /// The space under the place in the strip.
  private static let stripBottom: Double = 11

  /// The space under the place on an open header.
  private static let railBottom = ChairsideLayoutTokens.Space.l
}

// MARK: - Folding

extension MastheadLayout {
  /// The height when it has folded by `distance` points.
  func height(foldedBy distance: Double) -> Double {
    max(full - max(0, distance), strip)
  }

  /// How far open it still is, from 0 for the strip to 1.
  func openness(foldedBy distance: Double) -> Double {
    full > strip ? (height(foldedBy: distance) - strip) / (full - strip) : 0
  }

  /// The space under the reader's place.
  func spaceUnderPlace(foldedBy distance: Double) -> Double {
    Self.stripBottom
      + (Self.railBottom - Self.stripBottom) * openness(foldedBy: distance)
  }

  /// Where the reader's place starts.
  func placeTop(foldedBy distance: Double) -> Double {
    height(foldedBy: distance) - spaceUnderPlace(foldedBy: distance) - placeHeight
  }

  /// The lines that the reader's place has not reached yet.
  ///
  /// A line is all there until then, and goes at once. The reader can stop
  /// anywhere, so nothing may rest half faded.
  func linesLeft(foldedBy distance: Double) -> [Line] {
    let end = place == nil ? height(foldedBy: distance) : placeTop(foldedBy: distance)
    return lines.filter { $0.bottom + Space.xs <= end }
  }
}

/// The name of the edition and the reader's place in it.
///
/// The first page opens with all of it, over window light. While the reader
/// scrolls it folds into a strip with the name and the place, and later pages
/// start with that strip. A screen reader hears the name as the first heading
/// of the page, then the lines and the place.
struct Masthead: View {
  /// The sizes for this width and text.
  let layout: MastheadLayout

  /// How far it has folded already, in points.
  let foldedBy: Double

  /// The page that the header belongs to.
  let page: String

  /// Moves assistive technology to the place in the edition when a page has
  /// turned.
  let focus: AccessibilityFocusState<String?>.Binding

  /// Moves keyboard focus to the place in the edition when a page has turned.
  let keyboardFocus: FocusState<String?>.Binding

  /// Keeps static header words out of the permanent keyboard Tab ring except
  /// during or right after a programmatic page-turn handoff.
  let allowsKeyboardFocus: Bool

  @Environment(\.theme) private var theme

  var body: some View {
    let open = layout.openness(foldedBy: foldedBy)
    let shown = layout.linesLeft(foldedBy: foldedBy)
    let side = theme.columnInset + theme.gutter
    func between(_ folded: Double, _ opened: Double) -> Double {
      folded + (opened - folded) * open
    }
    let basePoints = open > 0 ? layout.namePoints : layout.stripNamePoints
    let titleScale =
      open <= 0 || open >= 1 || basePoints <= 0
      ? 1
      : between(layout.stripNamePoints, layout.namePoints) / basePoints
    // Nothing in here may be higher than the folded header, not even a drawing. The
    // system would take the page below for covered, and a finger that explores the
    // page with a screen reader could miss the buttons there.
    return ZStack(alignment: .topLeading) {
      if !layout.lines.isEmpty {
        ArrivingLight(height: layout.full)
          .opacity(open)
      }
      name(points: basePoints, scale: titleScale)
        .padding(.top, between(layout.stripNameTop, layout.nameTop))
        .padding(.horizontal, side)
      if let stripLine = layout.stripLine {
        Words(stripLine.text, stripLine.style, stripLine.ink)
          .padding(.top, stripLine.top)
          .padding(.horizontal, side)
      }
      MastheadLines(shown: shown)
        .equatable()
        .padding(.horizontal, side)
        .animation(theme.animation(ChairsideLayoutTokens.Motion.press), value: shown)
      if let place = layout.place {
        position(place)
          .padding(.top, layout.placeTop(foldedBy: foldedBy))
          .padding(.horizontal, side)
      }
    }
    .frame(maxWidth: .infinity, alignment: .topLeading)
    .frame(height: layout.height(foldedBy: foldedBy), alignment: .top)
    .background(layout.isClear ? .clear : Color(token: theme.palette.canvas))
    .clipped()
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("header")
  }

  private func name(points: Double, scale: Double) -> some View {
    let title = Words(ChairsideCopy.mastheadTitle, ChairsideType.masthead, points: points)
      .lineLimit(1)
      .fixedSize()
      .scaleEffect(scale, anchor: .topLeading)
      .accessibilityAddTraits(.isHeader)
      .accessibilityHeading(.h1)
    return Group {
      if layout.place == nil {
        title
          .focusable(allowsKeyboardFocus)
          .focused(keyboardFocus, equals: page)
          .accessibilityFocused(focus, equals: page)
      } else {
        title
      }
    }
  }

  private func position(_ place: EditionPlace) -> some View {
    let words = Words(place.words, ChairsideType.date, points: layout.placePoints)
      .focusable(allowsKeyboardFocus)
      .focused(keyboardFocus, equals: page)
      .accessibilityFocused(focus, equals: page)
    return Group {
      if !place.hasPanes {
        words
      } else if layout.placeIsBesidePanes {
        HStack(spacing: ChairsideLayoutTokens.Space.m) {
          ProgressRail(current: place.current, total: place.total)
          // The mark under the open pane is not part of its height.
          words.offset(y: -RailDrawing.wordShift * theme.drawingScale)
        }
      } else {
        VStack(alignment: .leading, spacing: ChairsideLayoutTokens.Space.xs) {
          ProgressRail(current: place.current, total: place.total)
          words
        }
      }
    }
  }
}

/// The header lines that are still visible while the masthead folds.
private struct MastheadLines: View, Equatable {
  let shown: [MastheadLayout.Line]

  nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.shown == rhs.shown
  }

  var body: some View {
    ZStack(alignment: .topLeading) {
      ForEach(shown, id: \.self) { line in
        Words(line.text, line.style, line.ink)
          .padding(.top, line.top)
          .transition(.opacity)
      }
    }
  }
}

/// The light behind an open header. It arrives once, when an edition opens.
private struct ArrivingLight: View {
  /// The height of the open header. A folded one shows the upper part of the light.
  let height: Double

  @Environment(\.theme) private var theme
  @State private var hasArrived = false

  var body: some View {
    WindowLight(panes: ChairsideLayoutTokens.mastheadLight, fullHeight: height)
      .opacity(hasArrived ? 1 : 0)
      .offset(x: hasArrived ? 0 : -0.05 * theme.width)
      .onAppear {
        withAnimation(theme.animation(ChairsideLayoutTokens.Motion.lightArrives)) {
          hasArrived = true
        }
      }
  }
}
