import Foundation

/// The pages of an edition: one for each story, then the resting card.
struct EditionDeck: Hashable, Sendable {
  /// How many stories there are.
  let storyCount: Int

  /// The open page, from 0. The resting card is at `storyCount`.
  let index: Int

  /// Opens a deck, at its first page unless `index` says otherwise.
  init(storyCount: Int, index: Int = 0) {
    self.storyCount = storyCount
    self.index = index
  }

  /// Whether the resting card is open.
  var isAtEnd: Bool { index >= storyCount }

  /// Whether there is an earlier page.
  var canGoBack: Bool { index > 0 }

  /// The deck at its next page. The resting card is the last one.
  func next() -> EditionDeck {
    isAtEnd ? self : EditionDeck(storyCount: storyCount, index: index + 1)
  }

  /// The deck at its previous page. The first story has none before it.
  func previous() -> EditionDeck {
    canGoBack ? EditionDeck(storyCount: storyCount, index: index - 1) : self
  }

  /// The deck at its first page.
  func toTop() -> EditionDeck { EditionDeck(storyCount: storyCount) }

  /// The same place in an edition with a different number of stories.
  func withStoryCount(_ count: Int) -> EditionDeck {
    EditionDeck(storyCount: count, index: min(index, count))
  }

  /// The place to open when the ids of the stories change from `before` to
  /// `after`.
  ///
  /// A reader stays with the open story while it is still there. When a new day
  /// has replaced it, reading starts again from the first story, so nobody
  /// lands in the middle of an edition they have not seen. When stories were
  /// only withdrawn, the page stays where it is.
  func follow(from before: [String], to after: [String]) -> EditionDeck {
    if index < before.count, let place = after.firstIndex(of: before[index]) {
      return EditionDeck(storyCount: after.count, index: place)
    }
    return after.allSatisfy(before.contains)
      ? withStoryCount(after.count) : EditionDeck(storyCount: after.count)
  }
}

/// When to ask for an edition, and when to say that it is late.
enum EditionTiming {
  /// Whether to ask for the edition again when the app comes back.
  ///
  /// The app makes its one request on launch, and again on a return to the
  /// foreground only when the last edition arrived more than 3 hours ago. A
  /// clock that moved backward also asks again.
  static func shouldRefetch(cachedAt: Date?, now: Date) -> Bool {
    guard let cachedAt else { return true }
    let age = now.timeIntervalSince(cachedAt)
    return age < 0 || age > TimeInterval(ChairsideLimits.refetchAfterSeconds)
  }

  /// Whether an edition that was signed at `publishedAt` is late enough to say
  /// so.
  static func isStale(publishedAt: ChairsideTimestamp, now: Date) -> Bool {
    now.timeIntervalSince1970 - TimeInterval(publishedAt.secondsSince1970)
      > TimeInterval(ChairsideLimits.staleAfterSeconds)
  }
}

/// How the latest request for the edition went.
enum EditionRequest: String, CaseIterable, Hashable, Sendable {
  /// It has not ended yet.
  case running

  /// An edition arrived and passed every check.
  case accepted

  /// There was no connection.
  case offline

  /// Something arrived, and it was not an edition that passes every check.
  case refused
}

/// Something calm to say when the day's stories are not simply there.
///
/// Every notice is announced politely, never as an alarm.
enum ReaderNotice: String, CaseIterable, Hashable, Sendable {
  /// The first edition is on its way.
  case loading

  /// The saved edition shows, because there is no connection.
  case offlineCached

  /// There is no connection and no saved edition.
  case offlineEmpty

  /// What arrived did not pass the checks.
  case verifyFailed

  /// The newest edition is a late one.
  case stale

  /// Today's edition has no stories.
  case noStories

  /// The newest edition on the device has no stories, and it may not be from
  /// today.
  case latestIsEmpty

  /// No story matches the chosen topics.
  case filterEmpty

  /// The reader asked for saved stories and has none.
  case nothingSaved

  /// At least one saved story was retracted by a later edition.
  case retractedSaved

  /// What the reader sees and hears.
  var text: String {
    switch self {
    case .loading: ChairsideCopy.loading
    case .offlineCached: ChairsideCopy.offlineCached
    case .offlineEmpty: ChairsideCopy.offlineEmpty
    case .verifyFailed: ChairsideCopy.verifyFailed
    case .stale: ChairsideCopy.staleOver36h
    case .noStories: ChairsideCopy.noStories
    case .latestIsEmpty: ChairsideCopy.latestIsEmpty
    case .filterEmpty: ChairsideCopy.filterEmpty
    case .nothingSaved: ChairsideCopy.visitEmpty
    case .retractedSaved: ChairsideCopy.retractedSavedNotice
    }
  }

  /// Whether asking for the edition again can help.
  var canRetry: Bool {
    self == .offlineCached || self == .offlineEmpty || self == .verifyFailed
  }

  /// What to say about the edition itself, above its stories.
  ///
  /// Nil means that nothing needs to be said. A refresh in the background stays
  /// quiet, so words never appear and vanish while somebody reads.
  static func about(
    _ edition: ChairsideEdition?, after request: EditionRequest, now: Date
  ) -> ReaderNotice? {
    switch (request, edition) {
    case (.running, nil): .loading
    case (.running, _): nil
    case (.offline, nil): .offlineEmpty
    case (.offline, _): .offlineCached
    case (.refused, _): .verifyFailed
    case (.accepted, let edition?):
      EditionTiming.isStale(publishedAt: edition.publishedAt, now: now) ? .stale : nil
    case (.accepted, nil): nil
    }
  }

  /// Why there is no story to show, or nil when there is one.
  ///
  /// Before the first edition arrives, `about(_:after:now:)` says all there is
  /// to say.
  static func aboutEmptyPages(
    of state: ReaderState, after request: EditionRequest, now: Date
  ) -> ReaderNotice? {
    if state.filter.savedOnly { return state.saved.isEmpty ? .nothingSaved : nil }
    guard let edition = state.edition else { return nil }
    if edition.stories.isEmpty {
      let isToday =
        (request == .accepted || request == .running)
        && !EditionTiming.isStale(publishedAt: edition.publishedAt, now: now)
      return isToday ? .noStories : .latestIsEmpty
    }
    return state.visibleStories.isEmpty ? .filterEmpty : nil
  }

  /// What to say when at least one saved story has been retracted, or nil.
  static func aboutRetractedSaved(in state: ReaderState) -> ReaderNotice? {
    state.saved.contains { $0.isRetracted } ? .retractedSaved : nil
  }
}
