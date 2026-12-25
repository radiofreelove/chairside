import UIKit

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

  /// Maps a spoken control label back to the visible text drawn inside it.
  static func visibleWords(forControlLabel label: String) -> String {
    if label == ChairsideCopy.dockVisitPrepRetracted {
      return ChairsideCopy.dockVisitPrep
    }
    let readPrefix = "\(ChairsideCopy.visitReadStory): "
    if label.hasPrefix(readPrefix) {
      return ChairsideCopy.visitReadStory
    }
    let removePrefix = ChairsideCopy.visitRemoveStory(headline: "")
    if label.hasPrefix(removePrefix) {
      return ChairsideCopy.visitRemove
    }
    let oneSuffix = ChairsideCopy.filterCountAccessibleOne(label: "")
    if label.hasSuffix(oneSuffix) {
      let topic = String(label.dropLast(oneSuffix.count))
      if !topic.isEmpty {
        return ChairsideCopy.filterCount(label: topic, count: 1)
      }
    }
    if let comma = label.range(of: ", ", options: .backwards) {
      let topic = String(label[..<comma.lowerBound])
      let rest = label[comma.upperBound...]
      if !topic.isEmpty,
        let space = rest.firstIndex(of: " "),
        let count = Int(rest[..<space]),
        label == ChairsideCopy.filterCountAccessibleMany(label: topic, count: count)
      {
        return ChairsideCopy.filterCount(label: topic, count: count)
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
    onAControl isOnControl: Bool
  ) -> String? {
    guard let standard, let largest else { return nil }
    let drawn = isOnControl ? visibleWords(forControlLabel: words) : words
    let grown = MeasuredRoom.points(for: drawn, in: standard) * MeasuredRoom.growth
    let needed = isOnControl ? MeasuredRoom.large : min(grown, MeasuredRoom.large)
    let room = MeasuredRoom.points(for: drawn, in: largest)
    guard room >= needed else { return nil }
    return "room for letters of \(Int(room)) points at the largest text size"
  }
}
