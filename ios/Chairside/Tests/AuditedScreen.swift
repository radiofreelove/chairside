import UIKit

#if !CHAIRSIDE_UI_TESTS
  @testable import Chairside
#endif

/// A picture of one screen, and where everything is on it.
///
/// It decides whether a complaint about some words is true.
struct AuditedScreen {
  /// The least contrast of words that WCAG 2.2 accepts at any size.
  static let floor = 4.5

  /// What the screen is called in the log.
  let name: String

  /// The screen as a reader sees it.
  let picture: UIImage

  /// Where everything is.
  let page: CoveredPage

  /// Why a complaint about the words in `frame` does not count, or nil when the
  /// picture proves it.
  func excuse(forPaleWords label: String, in frame: CGRect) -> String? {
    let open = page.partInTheOpen(of: frame, label: label)
    let isCut = open.width < frame.width - 0.5 || open.height < frame.height - 0.5
    if isCut, open.height < MeasuredContrast.side { return "hardly in sight" }
    let words = page.isControl(frame) ? open.intersection(Self.inside(frame)) : open
    guard let lowest = MeasuredContrast.range(in: words, of: picture)?.lowerBound else {
      // Words that are all in the open have to be there.
      return isCut ? "none of its words are in sight" : nil
    }
    return lowest >= Self.floor ? "measured \((lowest * 10).rounded() / 10) to 1" : nil
  }

  /// The part of a `control` that holds only its words.
  ///
  /// Its border may be paler than they are, and its round ends show the page
  /// beside it.
  private static func inside(_ control: CGRect) -> CGRect {
    control.insetBy(dx: min(control.height / 2, control.width / 4), dy: 4)
  }

  /// Why it does not count that the audit saw some words not grow, or nil when
  /// they do not.
  ///
  /// `standard` and `largest` are the sizes of their frame at these two text
  /// sizes, or nil when they are not there. The height of a button grows less than
  /// its words, because it has some room to spare.
  static func excuse(forWordsGrowingFrom standard: CGSize?, to largest: CGSize?) -> String? {
    guard let standard, let largest, largest.height >= standard.height * 1.25 else { return nil }
    let heights = [standard, largest].map { ($0.height * 10).rounded() / 10 }
    return "\(heights[0]) points high at the standard text size, \(heights[1]) at the largest"
  }

  /// The spoken and drawn labels of controls whose accessible name adds context.
  struct ControlCopy: Sendable {
    /// One exact or prefix replacement from a spoken control label to its drawn words.
    struct Rule: Sendable {
      /// The spoken label or prefix exposed to assistive technology.
      let spoken: String

      /// The text drawn inside the control.
      let drawn: String

      /// Whether `spoken` matches a prefix rather than the whole label.
      let isPrefix: Bool
    }

    /// Exact and prefix replacements checked in order.
    let rules: [Rule]

    /// The suffix of a spoken filter chip with one story.
    let oneStorySuffix: String

    /// The suffix appended to `Visit ({count})` when multiple stories are retracted.
    let retractedManySuffix: String

    /// Formats the drawn filter chip label for a topic and count.
    let drawnFilterCount: @Sendable (String, Int) -> String

    /// Formats the spoken filter chip label for a topic and count other than 1.
    let spokenFilterMany: @Sendable (String, Int) -> String

    /// The spoken-to-drawn label rules for Chairside's controls.
    static let chairside = ControlCopy(
      rules: [
        .init(
          spoken: ChairsideCopy.dockVisitPrepRetractedOne,
          drawn: ChairsideCopy.dockVisitPrepCount(count: 1),
          isPrefix: false),
        .init(
          spoken: ChairsideCopy.visitConfirmRemove,
          drawn: ChairsideCopy.visitConfirmRemove,
          isPrefix: false),
        .init(
          spoken: ChairsideCopy.visitReadStoryLabel(headline: ""),
          drawn: ChairsideCopy.visitReadStory,
          isPrefix: true),
        .init(
          spoken: ChairsideCopy.visitSourceLinkLabel(headline: ""),
          drawn: ChairsideCopy.sourceLink,
          isPrefix: true),
        .init(
          spoken: ChairsideCopy.visitRemoveStory(headline: ""),
          drawn: ChairsideCopy.visitRemove,
          isPrefix: true),
      ],
      oneStorySuffix: ChairsideCopy.filterCountAccessibleOne(label: ""),
      retractedManySuffix: String(
        ChairsideCopy.dockVisitPrepRetractedMany(count: 2).dropFirst(
          ChairsideCopy.dockVisitPrepCount(count: 2).count)),
      drawnFilterCount: { ChairsideCopy.filterCount(label: $0, count: $1) },
      spokenFilterMany: { ChairsideCopy.filterCountAccessibleMany(label: $0, count: $1) })
  }

  /// Maps a spoken control label back to the visible text drawn inside it.
  static func visibleWords(forControlLabel label: String, copy: ControlCopy) -> String {
    for rule in copy.rules {
      if rule.isPrefix ? label.hasPrefix(rule.spoken) : label == rule.spoken {
        return rule.drawn
      }
    }
    if !copy.retractedManySuffix.isEmpty, label.hasSuffix(copy.retractedManySuffix) {
      let visible = String(label.dropLast(copy.retractedManySuffix.count))
      if !visible.isEmpty {
        return visible
      }
    }
    if label.hasSuffix(copy.oneStorySuffix) {
      let topic = String(label.dropLast(copy.oneStorySuffix.count))
      if !topic.isEmpty {
        return copy.drawnFilterCount(topic, 1)
      }
    }
    if let comma = label.range(of: ", ", options: .backwards) {
      let topic = String(label[..<comma.lowerBound])
      let rest = label[comma.upperBound...]
      if !topic.isEmpty,
        let space = rest.firstIndex(of: " "),
        let count = Int(rest[..<space]),
        label == copy.spokenFilterMany(topic, count)
      {
        return copy.drawnFilterCount(topic, count)
      }
    }
    return label
  }

  /// Why it does not count that the audit expects `words` to be cut off, or nil
  /// when they have too little room.
  ///
  /// `standard` and `largest` are the sizes of their frame at these two text
  /// sizes, or nil when they are not there. A control has room to spare at the
  /// standard size, so its words are held to a fixed size and not to growth.
  @MainActor
  static func excuse(
    forWordsCutOff words: String, from standard: CGSize?, to largest: CGSize?,
    onAControl isOnControl: Bool, copy: ControlCopy? = nil
  ) -> String? {
    guard let standard, let largest else { return nil }
    let drawn =
      (isOnControl ? copy.map { visibleWords(forControlLabel: words, copy: $0) } : nil) ?? words
    let grown = MeasuredRoom.points(for: drawn, in: standard) * MeasuredRoom.growth
    let needed = isOnControl ? MeasuredRoom.large : min(grown, MeasuredRoom.large)
    let room = MeasuredRoom.points(for: drawn, in: largest)
    guard room >= needed else { return nil }
    return "room for letters of \(Int(room)) points at the largest text size"
  }
}
