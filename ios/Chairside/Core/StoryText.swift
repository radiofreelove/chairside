import Foundation

extension ChairsideCertainty {
  /// The label and its step, such as `Strong evidence, step 3 of 4`.
  ///
  /// The words are always on screen beside the drawing, so nobody has to read
  /// a color or a shape.
  var text: String {
    ChairsideCopy.evidenceStep(label: label, step: steps, steps: Self.maxSteps)
  }
}

extension ChairsideAuditStamp {
  /// Who drafted a story and what checked it, in one sentence.
  var line: String {
    let auditors = auditorModels.map(Self.modelName)
    let names =
      auditors.count < 2
      ? "and \(auditors.joined())"
      : "\(auditors.dropLast().joined(separator: ", ")), and \(auditors[auditors.count - 1])"
    return ChairsideCopy.auditStamp(
      drafter: Self.modelName(drafterModel), rules: rulesPassed, auditors: names)
  }

  /// The name of the model with `id`, such as `Llama 4 Scout`.
  ///
  /// An app in somebody's hands can meet a model that is newer than itself. It
  /// then shows the last part of the identifier.
  static func modelName(_ id: String) -> String {
    if let name = chairsideModelNames[id] { return name }
    return id.split(separator: "/", omittingEmptySubsequences: false).last.map(String.init) ?? id
  }
}

extension ChairsideSourceIdentifiers {
  /// Non-empty clinical identifiers in display order (`NCT`, `PMID`, `DOI`).
  var formattedValues: [String] {
    var values: [String] = []
    if let nct = nct?.trimmingCharacters(in: .whitespacesAndNewlines), !nct.isEmpty {
      values.append(nct)
    }
    if let pmid = pmid?.trimmingCharacters(in: .whitespacesAndNewlines), !pmid.isEmpty {
      values.append("PMID \(pmid)")
    }
    if let doi = doi?.trimmingCharacters(in: .whitespacesAndNewlines), !doi.isEmpty {
      values.append("DOI \(doi)")
    }
    return values
  }
}

extension ChairsidePrimarySource {
  /// Compact citation line with publisher, publication date, and identifiers.
  ///
  /// With `nonBreakingDots`, each separator uses a non-breaking space before
  /// the middle dot so no wrapped line starts with a dot.
  func citationLine(nonBreakingDots: Bool = false) -> String {
    let separator = nonBreakingDots ? "\u{A0}· " : " · "
    let parts =
      [publisher, ChairsideCopy.published(date: publishedOn.longText)]
      + identifiers.formattedValues
    return parts.joined(separator: separator)
  }
}

extension ChairsideStory {
  /// The badge as it stands on a screen, where no line starts with its dot.
  var badgeLine: String { badge.replacingOccurrences(of: " ·", with: "\u{A0}·") }

  /// The badge as a voice reads it, with commas instead of middle dots.
  var spokenBadge: String {
    badge
      .split(separator: "·", omittingEmptySubsequences: false)
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .joined(separator: ", ")
  }

  /// What the read-aloud button says, one entry per breath.
  ///
  /// The warning about a retracted story comes first, as it does on the page.
  /// The study badge, headline, and evidence certainty come next, followed by
  /// any correction note, the summary, and the takeaways. The study notes are
  /// read only when the reader has opened them.
  func listenScript(withNotes: Bool, isRetracted: Bool) -> [String] {
    let certainty = ChairsideCertainty.of(evidenceStage, approvalPathway)
    var script = isRetracted ? [ChairsideCopy.retractedSaved] : []
    script.append(spokenBadge)
    script.append(headline)
    script.append(certainty.text)
    if let correctionNote {
      script.append("\(ChairsideCopy.correctionLabel). \(correctionNote)")
    }
    script.append("\(ChairsideCopy.whyItMatters). \(whyItMatters)")
    script += keyTakeaways.map { "\($0.label). \($0.text)" }
    if withNotes {
      script.append("\(ChairsideCopy.howItWorks). \(howItWorks)")
      script.append("\(ChairsideCopy.whatsMissing). \(whatsMissing)")
    }
    return script
  }
}

/// One side of a comparison, in the story's own words.
struct ComparedNumber: Hashable, Sendable {
  /// The number as the story writes it, such as `80.3%`.
  let value: String

  /// Who or what it describes, cut from the same sentence.
  let caption: String

  /// How much of the bar to fill, from 0 to 1.
  let share: Double
}

/// Two numbers that one sentence sets side by side.
///
/// Every word comes from the story, so the bars can never say something that
/// the story does not. The paragraph itself says it all, and assistive
/// technology skips the drawing.
struct NumberComparison: Hashable, Sendable {
  private static let comparedQuantity = try? NSRegularExpression(
    pattern: ChairsidePattern.comparedQuantity, options: .caseInsensitive)
  private static let comparisonConnector = try? NSRegularExpression(
    pattern: ChairsidePattern.comparisonConnector)
  private static let sentenceEnd = try? NSRegularExpression(
    pattern: ChairsidePattern.sentenceEnd)

  /// The number before the connecting words.
  let first: ComparedNumber

  /// The number after them.
  let second: ComparedNumber

  /// Finds two numbers of the same kind that `text` compares, or gives nil.
  ///
  /// Percentages and counts fill their share of the whole. Times fill their
  /// share of the longer time.
  init?(in text: String) {
    guard
      let quantity = Self.comparedQuantity,
      let connector = Self.comparisonConnector,
      let sentenceEnd = Self.sentenceEnd
    else { return nil }

    let words = text as NSString
    let everything = NSRange(location: 0, length: words.length)
    let sentenceEnds = sentenceEnd.matches(in: text, range: everything).map(\.range)

    for link in connector.matches(in: text, range: everything).map(\.range) {
      let after = NSRange(location: link.upperBound, length: words.length - link.upperBound)
      guard
        let match = quantity.firstMatch(
          in: text, options: [.anchored, .withTransparentBounds], range: after)
      else { continue }
      let second = Quantity(match, in: words)

      let start = sentenceEnds.last { $0.location < link.location }?.upperBound ?? 0
      let before =
        words.substring(with: NSRange(location: start, length: link.location - start)) as NSString
      let candidates = quantity.matches(
        in: before as String, range: NSRange(location: 0, length: before.length))
      guard
        let first = candidates.map({ Quantity($0, in: before) }).last(where: {
          $0.kind == second.kind
        }),
        let shares = Quantity.shares(first, second)
      else { continue }

      let end = sentenceEnds.first { $0.location >= second.range.upperBound }?.location
      let captions = (
        Self.caption(around: first.range, in: before),
        Self.trimmed(
          words.substring(
            with: NSRange(
              location: second.range.upperBound,
              length: (end ?? words.length) - second.range.upperBound)))
      )
      if captions.0.isEmpty || captions.1.isEmpty { continue }
      self.first = ComparedNumber(value: first.text, caption: captions.0, share: shares.0)
      self.second = ComparedNumber(value: second.text, caption: captions.1, share: shares.1)
      return
    }
    return nil
  }

  /// The words after the first number, or before it when there are none after.
  private static func caption(around number: NSRange, in clause: NSString) -> String {
    let after = trimmed(clause.substring(from: number.upperBound))
    if !after.isEmpty { return after }
    let before = trimmed(clause.substring(to: number.location))
    let start = before.range(of: ", ", options: .backwards)?.upperBound ?? before.startIndex
    return before[start...].trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static func trimmed(_ words: String) -> String {
    words.trimmingCharacters(in: CharacterSet(charactersIn: " ,"))
  }
}

/// A number with its unit, as a story writes it.
private struct Quantity {
  /// The whole match, with any hedge in front of the number.
  let text: String

  /// Where it stands, in UTF-16 units.
  let range: NSRange

  /// What is counted: `percent`, `count`, or a unit of time.
  let kind: String

  private let number: Double

  /// The whole for counts such as `48 of 95`.
  private let whole: Double?

  init(_ match: NSTextCheckingResult, in words: NSString) {
    func group(_ index: Int) -> String? {
      let range = match.range(at: index)
      return range.location == NSNotFound ? nil : words.substring(with: range)
    }
    func value(_ digits: String?) -> Double? {
      digits.flatMap { Double($0.replacingOccurrences(of: ",", with: "")) }
    }
    range = match.range
    text = words.substring(with: match.range)
    number = value(group(2)) ?? 0
    whole = value(group(5))
    if group(3) != nil {
      kind = "percent"
    } else if let unit = group(4)?.lowercased() {
      kind = unit.hasSuffix("s") ? String(unit.dropLast()) : unit
    } else {
      kind = "count"
    }
  }

  /// How much of its bar each of two numbers of the same kind fills, or nil
  /// when the numbers make no sense as shares.
  static func shares(_ first: Quantity, _ second: Quantity) -> (Double, Double)? {
    switch first.kind {
    case "percent":
      guard first.number <= 100, second.number <= 100 else { return nil }
      return (first.number / 100, second.number / 100)
    case "count":
      guard let firstWhole = first.whole, let secondWhole = second.whole,
        firstWhole > 0, secondWhole > 0,
        first.number <= firstWhole, second.number <= secondWhole
      else { return nil }
      return (first.number / firstWhole, second.number / secondWhole)
    default:
      let longer = max(first.number, second.number)
      return longer == 0 ? nil : (first.number / longer, second.number / longer)
    }
  }
}
