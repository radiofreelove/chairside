import Foundation

/// The page that a reader can share or print before a visit.
///
/// It is made on the device, when the reader asks for it, and goes only where
/// the reader sends it.
struct VisitPrep: Sendable {
  /// What the reader saved and wrote.
  let state: ReaderState

  /// The reader's own calendar day.
  let today: ChairsideDate

  /// Saved stories that have not been retracted.
  private var activeSaved: [SavedStory] { state.saved.filter { !$0.isRetracted } }

  /// Whether there is nothing to share yet.
  var isEmpty: Bool { activeSaved.isEmpty && state.visitNote.isEmpty }

  /// The page as plain text, for the share sheet.
  var plainText: String {
    let active = activeSaved
    var lines = [
      ChairsideCopy.visitTitle,
      ChairsideCopy.visitMade(date: today.longText),
      "",
    ]
    if active.isEmpty && state.visitNote.isEmpty { lines += [ChairsideCopy.visitEmpty, ""] }
    if !active.isEmpty { lines += [ChairsideCopy.visitStories, ""] }
    for (index, saved) in active.enumerated() {
      let source = saved.story.primarySource
      lines += [
        "\(index + 1). \(saved.story.headline)",
        saved.story.badge,
        "\(ChairsideCopy.sourceHeading): \(source.publisher), \(source.url)",
      ]
      if !saved.question.isEmpty {
        lines.append("\(ChairsideCopy.visitQuestion): \(saved.question)")
      }
      lines.append("")
    }
    if !state.visitNote.isEmpty { lines += [ChairsideCopy.visitNotes, "", state.visitNote, ""] }
    lines += [ChairsideCopy.aboutReminder, ""]
    return lines.joined(separator: "\n")
  }

  /// The page as one complete HTML document in large type, for printing.
  ///
  /// Every word that a reader typed or a source wrote is escaped.
  var printHTML: String {
    let active = activeSaved
    let title = Self.escape(ChairsideCopy.visitTitle)
    var body = [
      "<h1>\(title)</h1>",
      "<p>\(Self.escape(ChairsideCopy.visitMade(date: today.longText)))</p>",
    ]
    if active.isEmpty && state.visitNote.isEmpty {
      body.append("<p>\(Self.escape(ChairsideCopy.visitEmpty))</p>")
    }
    if !active.isEmpty {
      body.append("<h2>\(Self.escape(ChairsideCopy.visitStories))</h2>")
    }
    for (index, saved) in active.enumerated() {
      let source = saved.story.primarySource
      body.append("<h3>\(index + 1). \(Self.escape(saved.story.headline))</h3>")
      body.append("<p>\(Self.escape(saved.story.badge))</p>")
      if !saved.question.isEmpty {
        let label = Self.escape(ChairsideCopy.visitQuestion)
        body.append(
          "<p class=\"question\"><strong>\(label):</strong> \(Self.lines(saved.question))</p>")
      }
      body.append(
        "<p>\(Self.escape(ChairsideCopy.sourceHeading)): \(Self.escape(source.publisher)), "
          + "\(Self.escape(source.url))</p>")
    }
    if !state.visitNote.isEmpty {
      body.append("<h2>\(Self.escape(ChairsideCopy.visitNotes))</h2>")
      body.append("<p>\(Self.lines(state.visitNote))</p>")
    }
    body.append("<p>\(Self.escape(ChairsideCopy.aboutReminder))</p>")

    let head = [
      "<!doctype html>",
      "<html lang=\"en\">",
      "<head>",
      "<meta charset=\"utf-8\">",
      "<title>\(title)</title>",
      "<style>\(chairsideVisitPrepPrintStyle)</style>",
      "</head>",
      "<body>",
    ]
    return (head + body + ["</body>", "</html>", ""]).joined(separator: "\n")
  }

  private static func lines(_ text: String) -> String {
    escape(text).replacingOccurrences(of: "\n", with: "<br>")
  }

  /// Makes `text` safe inside HTML text and quoted attributes.
  static func escape(_ text: String) -> String {
    var escaped = String.UnicodeScalarView()
    for scalar in text.unicodeScalars {
      switch scalar {
      case "&": escaped += "&amp;".unicodeScalars
      case "<": escaped += "&lt;".unicodeScalars
      case ">": escaped += "&gt;".unicodeScalars
      case "\"": escaped += "&quot;".unicodeScalars
      case "'": escaped += "&#39;".unicodeScalars
      default: escaped.append(scalar)
      }
    }
    return String(escaped)
  }
}
