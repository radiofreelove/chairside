import UIKit
import XCTest

/// Decides which complaints of Apple's audit count.
///
/// The audit guesses in some cases. A complaint does not count when something here
/// has measured that it is wrong, and the log names each one that was let pass.
/// Whatever nothing here speaks against counts.
extension AccessibilityAuditTests {
  /// A complaint about words that do not grow or are cut off when they grow.
  struct Doubt {
    let type: XCUIAccessibilityAuditType
    let problem: String
    let label: String
    let frame: CGRect
    let screen: AuditedScreen
  }

  /// Notes what the audit said about one place on `screen`, or why it is wrong.
  func judge(_ issue: XCUIAccessibilityAuditIssue, on screen: AuditedScreen) {
    // Every question to the app takes time, so one look at the element has to do.
    let element = try? issue.element?.snapshot()
    let place = element.map { "\($0.elementType.rawValue) \"\($0.label)\" \($0.frame)" }
    let problem = [
      "\(screen.name): \(issue.compactDescription)", issue.detailedDescription,
      place ?? "no element",
    ].joined(separator: " | ")
    let type = issue.auditType
    if let element, type == .dynamicType || type == .textClipped {
      doubts.append(
        Doubt(
          type: type, problem: problem, label: element.label, frame: element.frame,
          screen: screen))
    } else if let element, type == .contrast {
      // The audit guesses the colors, and the picture shows them.
      let excuse = screen.excuse(forPaleWords: element.label, in: element.frame)
      settle(problem, with: excuse, about: element.frame, on: screen)
    } else if type == .elementDetection, issue.element == nil {
      if screen.page.hasSheet {
        letPass(problem, because: "the page behind a sheet is out of reach until it is closed")
      } else {
        unnamed.append(problem)
      }
    } else {
      complain(problem, about: element?.frame, on: screen.picture)
    }
  }

  private func settle(
    _ problem: String, with excuse: String?, about frame: CGRect, on screen: AuditedScreen
  ) {
    if let excuse {
      letPass(problem, because: excuse)
    } else {
      complain(problem, about: frame, on: screen.picture)
    }
  }

  // MARK: Other text sizes

  /// Decides about the words that do not grow, or are cut off when they grow, in
  /// the opinion of the audit.
  ///
  /// It is wrong about many of them on a slow machine, about headlines, which stop
  /// at 56 points, and about words that fill a sheet. So the same words are
  /// measured twice: in an app that starts at the standard text size, and in one
  /// that starts at the largest.
  func settleDoubts() throws {
    guard !doubts.isEmpty else { return }
    let standard = try Self.sizes(at: .large)
    let largest = try Self.sizes(at: .accessibilityExtraExtraExtraLarge)
    for doubt in doubts {
      let (screen, label) = (doubt.screen, doubt.label)
      let before = Self.room(of: label, on: screen.name, in: standard)
      let after = Self.room(of: label, on: screen.name, in: largest)
      let excuse =
        doubt.type == .dynamicType
        ? AuditedScreen.excuse(forWordsGrowingFrom: before, to: after)
        : AuditedScreen.excuse(
          forWordsCutOff: label, from: before, to: after,
          onAControl: screen.page.isControl(doubt.frame), copy: Self.controlCopy)
      settle(doubt.problem, with: excuse, about: doubt.frame, on: screen)
    }
  }

  private static var controlCopy: AuditedScreen.ControlCopy {
    AuditedScreen.ControlCopy(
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

  /// How much room some `words` have on `screen`.
  ///
  /// The lines of the header leave when the page has moved, and that is not always
  /// equally far. Then the screen counts on which they have the least room.
  private static func room(
    of words: String, on screen: String, in sizes: [String: [String: CGSize]]
  ) -> CGSize? {
    if let there = sizes[screen]?[words] { return there }
    let elsewhere = sizes.values.compactMap { $0[words] }
    return elsewhere.min(by: { $0.width * $0.height < $1.width * $1.height })
  }

  /// How much room all words have, by text size and by screen. All tests share it.
  private static var sizes: [UIContentSizeCategory: [String: [String: CGSize]]] = [:]

  private static func sizes(
    at size: UIContentSizeCategory
  ) throws -> [String: [String: CGSize]] {
    if let known = sizes[size] { return known }
    let reader = try AppUnderTest(textSize: size)
    var found: [String: [String: CGSize]] = [:]
    try reader.visitEveryScreen { screen in
      reader.waitForRest()
      found[screen] = try reader.words().mapValues { $0.size }
    }
    sizes[size] = found
    return found
  }

  // MARK: Another place

  /// Asks again about words that the audit read on the picture and did not find in
  /// the app.
  ///
  /// It often reads one half of a line that the edge of the dock cuts in two. Words
  /// that the app really hides from assistive technology are on the picture
  /// wherever the page stands. So the page moves a little up and a little down, and
  /// the complaint counts unless the audit is content on both sides.
  func askAgain(on screen: AuditedScreen, in reader: AppUnderTest) throws {
    guard !unnamed.isEmpty else { return }
    let start = try reader.words()
    let answers = try [-1.0, 1].compactMap { side in
      try isContent(on: side, of: screen, from: start, in: reader)
    }
    let isGone = !answers.isEmpty && !answers.contains(false)
    for problem in unnamed {
      settle(
        problem, with: isGone ? "gone when the page stands a little higher or lower" : nil,
        about: screen.page.window, on: screen)
    }
    unnamed = []
  }

  /// Whether the audit finds nothing nameless at one of three places on one `side`
  /// of the `start`, or nil when the page has reached its end there.
  private func isContent(
    on side: Double, of screen: AuditedScreen, from start: [String: CGRect],
    in reader: AppUnderTest
  ) throws -> Bool? {
    var answer: Bool?
    for goal in [48.0, 104, 152] {
      var passed = try reader.distance(from: start)
      // A drag can be lost, and it always loses a few points.
      for attempt in 1...3 where passed * side < goal - 40 {
        reader.movePage(by: side * goal - passed, attempt: attempt)
        reader.waitForRest()
        passed = try reader.distance(from: start)
      }
      guard passed * side > 8 else { break }
      let there = try reader.look(at: screen.name)
      let found = try issues(
        about: .elementDetection, on: there, in: reader, step: side * 60)
      for issue in found.issues where issue.element != nil { judge(issue, on: found.screen) }
      answer = found.issues.allSatisfy { $0.element != nil }
      if answer == true { break }
    }
    return answer
  }
}
