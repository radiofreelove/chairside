import Foundation

/// The active notices shown by `EditionScreen` at one moment.
struct NoticeSnapshot: Equatable, Sendable {
  /// A warning that at least one saved story was retracted, or nil.
  let retractedSaved: ReaderNotice?

  /// The status of the edition itself, or nil when all is well.
  let edition: ReaderNotice?

  /// Why there is no story to show, or nil when at least one story is visible.
  let empty: ReaderNotice?

  /// A snapshot with no active notices.
  static let none = NoticeSnapshot()

  /// Creates a snapshot of the active notices in priority order.
  init(
    retractedSaved: ReaderNotice? = nil,
    edition: ReaderNotice? = nil,
    empty: ReaderNotice? = nil
  ) {
    self.retractedSaved = retractedSaved
    self.edition = edition
    self.empty = empty
  }
}

/// Plans calm, deduplicated VoiceOver announcements for active reader notices.
///
/// The planner lives above the keyed page subtree so unchanged notices stay
/// silent across page turns, simultaneous notices combine in priority order,
/// and notices that arrive during focus handoff or an open sheet wait until the
/// screen settles.
struct NoticeAnnouncementPlanner: Equatable, Sendable {
  private var lastSnapshot = NoticeSnapshot.none
  private var pendingRetractedSaved: ReaderNotice?
  private var pendingEdition: ReaderNotice?
  private var pendingEmpty: ReaderNotice?

  /// Creates a planner with no previously announced notices.
  init() {}

  /// Records `snapshot` and returns one coalesced announcement when `canAnnounce`
  /// is true and at least one notice newly appeared or changed value.
  mutating func update(_ snapshot: NoticeSnapshot, canAnnounce: Bool) -> String? {
    if snapshot.retractedSaved != lastSnapshot.retractedSaved {
      pendingRetractedSaved = snapshot.retractedSaved
    }
    if snapshot.edition != lastSnapshot.edition {
      pendingEdition = snapshot.edition
    }
    if snapshot.empty != lastSnapshot.empty {
      pendingEmpty = snapshot.empty
    }
    lastSnapshot = snapshot

    guard canAnnounce else { return nil }
    let notices = [pendingRetractedSaved, pendingEdition, pendingEmpty].compactMap { $0 }
    pendingRetractedSaved = nil
    pendingEdition = nil
    pendingEmpty = nil
    return Self.combine(notices)
  }

  /// Combines one or more notices into a single spoken string.
  private static func combine(_ notices: [ReaderNotice]) -> String? {
    guard !notices.isEmpty else { return nil }
    if notices.count == 1 { return notices[0].text }
    return notices.enumerated().map { index, notice in
      let text = notice.text
      let isLast = index == notices.count - 1
      if isLast || text.hasSuffix(".") || text.hasSuffix("?") {
        return text
      }
      return "\(text)."
    }.joined(separator: " ")
  }
}
