import StoreKit
import SwiftUI
import UIKit

/// The whole edition: one story on each page, and rest on the last.
///
/// Only buttons turn a page. Nothing depends on a swipe. When a page has
/// turned, assistive technology lands on the reader's new place in the edition.
struct EditionScreen: View {
  private typealias Tokens = ChairsideLayoutTokens

  /// The edition and the reader's choices.
  let model: ReaderModel

  /// Whether a keyboard covers the bottom of the window.
  let isTyping: Bool

  @State private var sheet: OpenSheet?

  /// The side from which the next page arrives: 1 from the right, -1 from the
  /// left.
  @State private var direction = 1.0

  /// Counts page turns so each turn cancels any previous focus handoff.
  @State private var turnCount = 0

  /// The arriving page waiting for focus, or nil when no turn is pending.
  @State private var pendingFocus: String?

  /// Plans coalesced VoiceOver announcements across page turns.
  @State private var noticeAnnouncements = NoticeAnnouncementPlanner()

  @AccessibilityFocusState private var focus: String?
  @FocusState private var keyboardFocus: String?
  @Environment(\.theme) private var theme

  /// Identifies a page turn whose focus handoff runs while no sheet is open.
  private struct FocusHandoff: Equatable, Sendable {
    let page: String
    let turn: Int
    let hasSheet: Bool
  }

  /// Combines active notices with whether the screen is ready to announce them.
  private struct NoticeAnnouncementTrigger: Equatable, Sendable {
    let notices: NoticeSnapshot
    let canAnnounce: Bool
  }

  var body: some View {
    let page = model.page
    let buttons = dockActions
    let dock = DockShape(theme, hasTurns: buttons.main != nil)
    let allowsKeyboardFocus = pendingFocus == page.name || keyboardFocus == page.name
    let notices = NoticeSnapshot(
      retractedSaved: model.retractedSavedNotice,
      edition: model.editionNotice,
      empty: model.emptyNotice
    )
    let canAnnounceNotices = pendingFocus == nil && sheet == nil
    let frame = PageFrame(
      name: page.name, focus: $focus, keyboardFocus: $keyboardFocus,
      allowsKeyboardFocus: allowsKeyboardFocus,
      bottomRoom: bottomRoom(above: dock),
      bottomPadding: bottomPadding(above: dock),
      hasSheet: sheet != nil,
      rows: dock.layout == .stacked ? buttons : nil)
    ZStack {
      Color(token: theme.palette.canvas)
      ZStack {
        content(of: page, in: frame)
          .id(page)
          .transition(turning)
      }
      .animation(theme.animation(Tokens.Motion.advance), value: page)
      .safeAreaInset(edge: .bottom, spacing: 0) {
        if isTypingOnPage {
          DoneBar(surface: theme.palette.canvas, isTyping: true) { Keyboard.hide() }
        } else {
          VStack(spacing: Tokens.Space.s) {
            if sheet == nil, model.lastRemoved != nil {
              InlineUndoSection(model: model, isVisible: true)
                .padding(.bottom, dock.height > 0 ? 0 : theme.bottomMargin)
            }
            if dock.height > 0 {
              ZStack(alignment: .bottom) {
                DockFade(height: dock.height + theme.bottomMargin - Tokens.Space.xxl)
                Dock(shape: dock, actions: buttons)
                  .padding(.bottom, theme.bottomMargin)
              }
            }
          }
        }
      }
    }
    // A keyboard that belongs to a sheet moves nothing on the page below.
    .ignoresSafeArea(sheet == nil ? .container : .all)
    .sheet(item: $sheet) {
      SheetView(sheet: $0, model: model) { jumpToStory($0) }
    }
    .onChange(of: sheet) { _, next in
      Self.handleSheetPresentation(next, model: model)
    }
    .task(id: FocusHandoff(page: page.name, turn: turnCount, hasSheet: sheet != nil)) {
      if sheet != nil {
        pendingFocus = nil
        return
      }
      guard let target = pendingFocus, target == page.name else { return }
      if theme.reducesMotion {
        await Task.yield()
      } else {
        // The new page has to stand still before anything can land on it.
        try? await Task.sleep(for: .seconds(0.5))
      }
      guard !Task.isCancelled, sheet == nil else { return }
      focus = target
      keyboardFocus = target
      pendingFocus = nil
    }
    .onChange(
      of: NoticeAnnouncementTrigger(notices: notices, canAnnounce: canAnnounceNotices),
      initial: true
    ) { _, trigger in
      if let announcement = noticeAnnouncements.update(
        trigger.notices, canAnnounce: trigger.canAnnounce
      ) {
        postNoticeAnnouncement(announcement)
      }
    }
  }

  /// Pauses active read-aloud whenever a modal sheet opens and leaves it paused
  /// when the sheet closes.
  @MainActor
  static func handleSheetPresentation(_ sheet: OpenSheet?, model: ReaderModel) {
    if sheet != nil {
      model.pauseListening()
    }
  }

  /// Wraps a planned notice announcement so VoiceOver queues it behind active
  /// focus readouts instead of cutting them off.
  static func queuedAnnouncement(_ text: String) -> NSAttributedString {
    NSAttributedString(
      string: text,
      attributes: [.accessibilitySpeechQueueAnnouncement: true]
    )
  }

  private func postNoticeAnnouncement(_ text: String) {
    UIAccessibility.post(notification: .announcement, argument: Self.queuedAnnouncement(text))
  }

  /// Whether the reader is typing on the page itself, and not in a sheet.
  private var isTypingOnPage: Bool { isTyping && sheet == nil }

  /// The space at the end of a page that the dock covers.
  private func bottomRoom(above dock: DockShape) -> Double {
    dock.height == 0
      ? theme.bottomMargin + Tokens.Space.xl
      : dock.height + theme.bottomMargin + Tokens.Space.xxl
  }

  /// Extra bottom scroll padding beyond the dock or `DoneBar` safe-area inset.
  private func bottomPadding(above dock: DockShape) -> Double {
    if isTypingOnPage { return 0 }
    return dock.height == 0 ? theme.bottomMargin + Tokens.Space.xl : Tokens.Space.xxl
  }

  // MARK: Pages

  @ViewBuilder
  private func content(of page: ReaderPage, in frame: PageFrame) -> some View {
    switch page {
    case .story(let id):
      if let index = model.stories.firstIndex(where: { $0.id == id }) {
        StoryPage(
          story: model.stories[index], place: .story(index + 1, of: model.stories.count),
          model: model, frame: frame, openWord: { sheet = .word($0) },
          openVisitPrep: { sheet = .visitPrep })
      }
    case .notice: NoticePage(model: model, frame: frame, openVisitPrep: { sheet = .visitPrep })
    case .end: RestingPage(model: model, frame: frame, openVisitPrep: { sheet = .visitPrep })
    }
  }

  /// One page fades into the next, with a short step in the same direction.
  private var turning: AnyTransition {
    .asymmetric(
      insertion: .offset(x: direction * Tokens.Space.xl).combined(with: .opacity),
      removal: .opacity)
  }

  private func turn(toward side: Double, _ change: @MainActor () -> Void) {
    direction = side
    change()
    turnCount += 1
    pendingFocus = model.page.name
  }

  private func jumpToStory(_ storyID: String) {
    let previousIndex = model.deck.index
    model.jumpToStory(storyID)
    direction = model.deck.index < previousIndex ? -1 : 1
    sheet = nil
    turnCount += 1
    pendingFocus = model.page.name
  }

  // MARK: Buttons

  private var dockActions: DockActions {
    let filter = model.filter
    let filterLabel: String
    if filter.savedOnly {
      filterLabel = ChairsideCopy.filterSaved
    } else if !filter.topics.isEmpty {
      filterLabel = ChairsideCopy.dockFilterCount(count: filter.topics.count)
    } else {
      filterLabel = ChairsideCopy.dockFilter
    }
    let visitPrepLabel =
      model.hasRetractedSaved
      ? ChairsideCopy.dockVisitPrepCount(count: model.retractedSavedCount)
      : ChairsideCopy.dockVisitPrep
    var actions = DockActions(tools: [
      DockAction(label: filterLabel, symbol: .filter, isActive: !filter.isEverything) {
        sheet = .filter
      },
      DockAction(label: ChairsideCopy.dockComfort, symbol: .comfort) { sheet = .comfort },
      DockAction(
        label: visitPrepLabel, symbol: .visitPrep, isAttention: model.hasRetractedSaved,
        accessibilityLabel: model.hasRetractedSaved
          ? (model.retractedSavedCount == 1
            ? ChairsideCopy.dockVisitPrepRetractedOne
            : ChairsideCopy.dockVisitPrepRetractedMany(count: model.retractedSavedCount))
          : nil
      ) { sheet = .visitPrep },
      DockAction(label: ChairsideCopy.dockAbout, symbol: .about) { sheet = .about },
    ])
    guard !model.stories.isEmpty else { return actions }
    if model.deck.canGoBack {
      actions.previous = DockAction(label: ChairsideCopy.dockPrevious, symbol: .previous) {
        turn(toward: -1) { model.turnBack() }
      }
    }
    actions.main =
      model.deck.isAtEnd
      ? DockAction(label: ChairsideCopy.dockTop, symbol: .top) {
        turn(toward: -1) { model.turnToTop() }
      }
      : DockAction(label: ChairsideCopy.dockNext, symbol: .next) {
        turn(toward: 1) { model.turnOn() }
      }
    return actions
  }
}

/// What every page needs to know about the window around it.
private struct PageFrame {
  /// The name of the page.
  let name: String

  /// Receives the focus of assistive technology when a page has turned.
  let focus: AccessibilityFocusState<String?>.Binding

  /// Receives keyboard focus when a page has turned.
  let keyboardFocus: FocusState<String?>.Binding

  /// Whether static header text accepts keyboard focus for the active handoff.
  let allowsKeyboardFocus: Bool

  /// The space that the dock covers.
  let bottomRoom: Double

  /// Extra bottom scroll padding beyond the safe-area inset.
  let bottomPadding: Double

  /// Whether a modal sheet currently covers the page.
  let hasSheet: Bool

  /// The buttons that left the dock, if any.
  let rows: DockActions?
}

/// The canvas behind the dock, so that words fade out before they reach it.
private struct DockFade: View {
  let height: Double

  @Environment(\.theme) private var theme

  var body: some View {
    let canvas = Color(token: theme.palette.canvas)
    LinearGradient(
      stops: [
        Gradient.Stop(color: canvas.opacity(0), location: 0),
        Gradient.Stop(color: canvas, location: 0.6),
      ], startPoint: .top, endPoint: .bottom
    )
    .frame(height: max(0, height))
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

// MARK: - Scrolling

/// How far the reader has scrolled one page. Only the header reads it, so
/// nothing else is drawn again while the page moves.
@MainActor
@Observable
final class PageScroll {
  private(set) var offset = 0.0

  /// Takes note of a new `offset`. Beyond `limit` nothing changes any more.
  func move(to offset: Double, limit: Double) {
    let ceiling = max(0, limit)
    let clamped = min(max(0, offset), ceiling)
    let next: Double
    if clamped <= 0 {
      next = 0
    } else if clamped >= ceiling {
      next = ceiling
    } else {
      next = min((clamped * 2).rounded() / 2, ceiling)
    }
    if next != self.offset { self.offset = next }
  }
}

/// The name of the space in which a page measures its own scrolling.
private let pageSpace = "page"

/// A header, and content that scrolls under it.
private struct ScrollingPage<Background: View, Content: View>: View {
  /// The sizes of the header.
  let header: MastheadLayout

  /// The window around the page.
  let frame: PageFrame

  /// What stands behind everything.
  @ViewBuilder let background: Background

  /// The page below its header.
  @ViewBuilder let content: Content

  @State private var scroll = PageScroll()
  @Environment(\.theme) private var theme

  var body: some View {
    // Whatever stays at the top of the window covers the page under it.
    let cover = header.scrollsAway ? theme.safeTop : header.strip
    let limit = header.scrollsAway ? theme.safeTop : header.full - header.strip
    ZStack(alignment: .top) {
      background
        .ignoresSafeArea(edges: .bottom)
      // The header is named first, because a page is heard in this order. The
      // index puts it in front of the page all the same.
      Group {
        if header.scrollsAway {
          ClockCover(scroll: scroll)
        } else {
          FoldingHeader(layout: header, frame: frame, scroll: scroll)
            .accessibilitySortPriority(1)
        }
      }
      .zIndex(1)
      ScrollView {
        VStack(spacing: 0) {
          if header.scrollsAway {
            Masthead(
              layout: header, foldedBy: 0, page: frame.name, focus: frame.focus,
              keyboardFocus: frame.keyboardFocus,
              allowsKeyboardFocus: frame.allowsKeyboardFocus)
              .padding(.top, -cover)
          } else {
            Color.clear.frame(height: limit)
          }
          content
        }
        .onGeometryChange(for: Double.self) {
          Double($0.frame(in: .named(pageSpace)).minY)
        } action: { top in
          scroll.move(to: cover - top, limit: limit)
        }
      }
      .scrollDismissesKeyboard(.interactively)
      .safeAreaPadding(.top, cover)
      .safeAreaPadding(.bottom, frame.bottomPadding)
    }
    .coordinateSpace(.named(pageSpace))
    .accessibilityElement(children: .contain)
  }
}

/// The header of a page that scrolls under it.
private struct FoldingHeader: View {
  let layout: MastheadLayout
  let frame: PageFrame
  let scroll: PageScroll

  var body: some View {
    Masthead(
      layout: layout, foldedBy: scroll.offset, page: frame.name, focus: frame.focus,
      keyboardFocus: frame.keyboardFocus,
      allowsKeyboardFocus: frame.allowsKeyboardFocus)
      // A finger that starts on the header scrolls the page.
      .allowsHitTesting(false)
  }
}

/// Covers the page behind the clock once the header has scrolled away.
private struct ClockCover: View {
  let scroll: PageScroll

  @Environment(\.theme) private var theme

  var body: some View {
    let share = theme.safeTop > 0 ? scroll.offset / theme.safeTop : 0
    Color(token: theme.palette.canvas)
      .opacity(share)
      .frame(height: theme.safeTop)
      .allowsHitTesting(false)
  }
}

/// A page on the sheet of paper.
private struct SheetPage<Content: View>: View {
  let header: MastheadLayout
  let frame: PageFrame
  @ViewBuilder let content: Content

  @Environment(\.theme) private var theme

  var body: some View {
    ScrollingPage(header: header, frame: frame) {
      Color(token: theme.palette.card)
        .frame(width: theme.columnWidth)
    } content: {
      VStack(alignment: .leading, spacing: 0) {
        content
        if let rows = frame.rows {
          DockRows(actions: rows).inside(top: ChairsideLayoutTokens.Space.xxl)
        }
      }
      .frame(width: theme.columnWidth, alignment: .leading)
    }
  }
}

// MARK: - The three kinds of pages

/// The page of one story.
///
/// It holds the story itself and not its number in the list. A page is drawn
/// again while it leaves, and by then the filter can have emptied the list.
private struct StoryPage: View {
  let story: ChairsideStory
  let place: EditionPlace
  let model: ReaderModel
  let frame: PageFrame
  let openWord: @MainActor (ChairsideGlossaryItem) -> Void
  let openVisitPrep: @MainActor () -> Void

  @Environment(\.theme) private var theme

  var body: some View {
    let isFirst = place.current == 1
    let filter = model.filter
    let header =
      isFirst
      ? MastheadLayout.opening(
        theme, date: model.editionDate, savedOnly: filter.savedOnly, place: place)
      : MastheadLayout.strip(theme, place: place, savedOnly: filter.savedOnly)
    let notices = [
      model.editionNotice,
      model.retractedSavedNotice,
    ].compactMap { $0 }
    let showFilterBanner = !filter.isEverything
    SheetPage(header: header, frame: frame) {
      if !notices.isEmpty || showFilterBanner {
        ShadedPart {
          VStack(alignment: .leading, spacing: ChairsideLayoutTokens.Space.l) {
            ForEach(notices, id: \.self) { notice in
              NoticeText(notice: notice, model: model, openVisitPrep: openVisitPrep)
            }
            if showFilterBanner {
              FilterBanner(filter: filter, count: place.total, model: model)
            }
          }
        }
      }
      StoryView(story: story, model: model, openWord: openWord)
    }
  }
}

/// Names the active filter on each story page and offers a one-tap reset.
private struct FilterBanner: View {
  let filter: StoryFilter
  let count: Int
  let model: ReaderModel

  private var summary: String {
    if filter.savedOnly {
      return count == 1
        ? ChairsideCopy.filterBannerSavedOne
        : ChairsideCopy.filterBannerSaved(count: count)
    }
    let topics = CancerTag.allCases
      .filter { filter.topics.contains($0) }
      .map(\.rawValue)
      .joined(separator: ", ")
    return count == 1
      ? ChairsideCopy.filterBannerTopicsOne(topics: topics)
      : ChairsideCopy.filterBannerTopics(count: count, topics: topics)
  }

  private var buttonLabel: String {
    filter.savedOnly ? ChairsideCopy.backToToday : ChairsideCopy.filterClear
  }

  var body: some View {
    VStack(alignment: .leading, spacing: ChairsideLayoutTokens.Space.m) {
      Words(summary, ChairsideType.note)
      CapsuleGroup {
        CapsuleButton(label: buttonLabel) { model.showEverything() }
      }
    }
  }
}

/// The first page when there is no story to show.
private struct NoticePage: View {
  let model: ReaderModel
  let frame: PageFrame
  let openVisitPrep: @MainActor () -> Void

  @Environment(\.theme) private var theme

  var body: some View {
    let header = MastheadLayout.opening(
      theme, date: model.editionDate, savedOnly: model.filter.savedOnly, place: nil)
    let notices = [model.editionNotice, model.emptyNotice].compactMap { $0 }
    SheetPage(header: header, frame: frame) {
      if let retracted = model.retractedSavedNotice {
        ShadedPart {
          NoticeText(notice: retracted, model: model, openVisitPrep: openVisitPrep)
        }
      }
      ForEach(notices, id: \.self) { notice in
        NoticeText(
          notice: notice, style: ChairsideType.lead, model: model, openVisitPrep: openVisitPrep
        )
        .inside(top: ChairsideLayoutTokens.Space.xxl)
      }
    }
  }
}

/// A calm sentence, and a way to do something about it if there is one.
private struct NoticeText: View {
  let notice: ReaderNotice
  var style = ChairsideType.note
  let model: ReaderModel
  var openVisitPrep: @MainActor () -> Void = {}

  var body: some View {
    let ink: Ink = notice == .retractedSaved ? .attention : .primary
    VStack(alignment: .leading, spacing: ChairsideLayoutTokens.Space.m) {
      Words(notice.text, style, ink)
      if notice.canRetry || notice == .checking {
        CapsuleGroup {
          CapsuleButton(label: ChairsideCopy.retry, isEnabled: notice.canRetry) {
            Task { await model.refresh(manual: true) }
          }
        }
      } else if notice == .filterEmpty {
        CapsuleGroup {
          CapsuleButton(label: ChairsideCopy.filterClear) { model.showEverything() }
        }
      } else if notice == .nothingSaved {
        CapsuleGroup {
          CapsuleButton(label: ChairsideCopy.backToToday) { model.showEverything() }
        }
      } else if notice == .retractedSaved {
        CapsuleGroup {
          CapsuleButton(label: ChairsideCopy.reviewVisitPrep, action: openVisitPrep)
        }
      }
    }
  }
}

/// The last page. It has nothing left to do.
///
/// Now and then, after a reader has rested here on five different days, the
/// system may ask for a review. It decides by itself whether it really asks.
private struct RestingPage: View {
  private typealias Space = ChairsideLayoutTokens.Space

  let model: ReaderModel
  let frame: PageFrame
  let openVisitPrep: @MainActor () -> Void

  @Environment(\.theme) private var theme
  @Environment(\.requestReview) private var requestReview

  private var railWords: String {
    if model.emptyNotice != nil { return ChairsideCopy.railEnd }
    if model.filter.savedOnly { return ChairsideCopy.railEndSaved }
    if !model.filter.topics.isEmpty { return ChairsideCopy.railEndFiltered }
    return ChairsideCopy.railEnd
  }

  private var headline: String {
    if let emptyNotice = model.emptyNotice { return emptyNotice.text }
    if model.filter.savedOnly { return ChairsideCopy.endCardSavedHeadline }
    if !model.filter.topics.isEmpty { return ChairsideCopy.endCardFilteredHeadline }
    return ChairsideCopy.endCardHeadline
  }

  var body: some View {
    let filter = model.filter
    let isNoStories = model.emptyNotice == .noStories
    let header = MastheadLayout.strip(
      theme, place: .end(of: model.stories.count, words: railWords), isClear: true)
    let notices = [
      model.editionNotice,
      model.retractedSavedNotice,
    ].compactMap { $0 }
    ScrollingPage(header: header, frame: frame) {
      WindowLight(panes: ChairsideLayoutTokens.endCardLight)
    } content: {
      VStack(alignment: .leading, spacing: 0) {
        if !notices.isEmpty {
          ShadedPart {
            VStack(alignment: .leading, spacing: ChairsideLayoutTokens.Space.l) {
              ForEach(notices, id: \.self) { notice in
                NoticeText(notice: notice, model: model, openVisitPrep: openVisitPrep)
              }
            }
          }
        }
        WholeWords(headline, ChairsideType.endHeadline, room: theme.textWidth)
          .accessibilityAddTraits(.isHeader)
          .accessibilityHeading(.h2)
          .inside(top: Space.xxxl)
        Words(ChairsideCopy.endCardReminder, ChairsideType.body)
          .inside(top: Space.l)
        if !isNoStories && !filter.isEverything {
          CapsuleGroup {
            CapsuleButton(label: ChairsideCopy.backToToday) { model.showEverything() }
          }
          .inside(top: Space.xl)
        }
        if let rows = frame.rows {
          DockRows(actions: rows).inside(top: Space.xxl)
        }
      }
      .frame(width: theme.columnWidth, alignment: .leading)
      .frame(
        minHeight: max(0, theme.height - header.full - frame.bottomRoom),
        alignment: notices.isEmpty ? .bottom : .top)
    }
    .task {
      guard model.emptyNotice == nil, model.lastRemoved == nil else { return }
      try? await Task.sleep(for: .seconds(2))
      if !Task.isCancelled, model.lastRemoved == nil, model.rest() { requestReview() }
    }
  }
}
