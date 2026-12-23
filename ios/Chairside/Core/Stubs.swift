import Foundation

// Every answer here is wrong on purpose. The tests come first and have to fail.

enum StrictBase64 {
  static func decode(_ text: String) -> Data? { Data() }
}

enum EditionVerifier {
  static func isSignature(_ signature: Data, for message: Data, by publicKey: Data) -> Bool {
    signature.isEmpty
  }

  static func edition(
    from file: Data, trustedKeys: [String: Data], now: Date
  ) throws(ChairsideEditionRejection) -> ChairsideEdition {
    throw .malformedEnvelope
  }
}

struct EditionWatermark: Codable, Equatable, Sendable {}

struct SavedStory: Codable, Equatable, Sendable {
  var story: ChairsideStory
  var isRetracted: Bool
}

struct ReaderState: Codable, Equatable, Sendable {
  var edition: ChairsideEdition?
  var watermark: EditionWatermark?
  var saved: [SavedStory] = []
  var nods: [String] = []
}

struct ReaderStateMachine: Sendable {
  let trustedKeys: [String: Data]
  var state = ReaderState()
  var visibleStories: [ChairsideStory] { [] }

  mutating func verifyAndIngest(_ file: Data, now: Date) throws(ChairsideEditionRejection) {
    state.edition = nil
  }
  mutating func toggleTopic(_ topic: CancerTag) {}
  mutating func showEverything() {}
  mutating func showSavedOnly() {}
  mutating func toggleSave(_ storyID: String, on day: ChairsideDate) {}
  mutating func updateQuestion(_ storyID: String, _ text: String) {}
  mutating func toggleNod(_ storyID: String) {}
  mutating func updateVisitNote(_ text: String) {}
  mutating func updateComfort(
    look: ChairsideReaderLook? = nil, textSize: ChairsideComfortSize? = nil,
    thumbSide: ChairsideThumbSide? = nil
  ) {}
}

enum ReaderText {
  static func clean(_ text: String, limit: Int) -> String { "" }
}

enum EditionRequest: String, CaseIterable, Sendable {
  case running, accepted, offline, refused
}

enum ReaderNotice: String, CaseIterable, Sendable {
  case stub

  static func about(
    _ edition: ChairsideEdition?, after request: EditionRequest, now: Date
  ) -> ReaderNotice? { .stub }

  static func aboutEmptyPages(of state: ReaderState) -> ReaderNotice? { .stub }
}

struct EditionDeck: Equatable, Sendable {
  let storyCount: Int
  var index = -1
  var isAtEnd: Bool { true }
  var canGoBack: Bool { true }
  func next() -> EditionDeck { self }
  func previous() -> EditionDeck { self }
  func toTop() -> EditionDeck { self }
  func withStoryCount(_ count: Int) -> EditionDeck { self }
}

enum EditionTiming {
  static func shouldRefetch(cachedAt: Date?, now: Date) -> Bool { cachedAt != nil }
  static func isStale(publishedAt: ChairsideTimestamp, now: Date) -> Bool { false }
}

struct VisitPrep {
  let state: ReaderState
  let today: ChairsideDate
  var plainText: String { "" }
  var printHTML: String { "" }
}

struct ComparedNumber: Equatable, Sendable {
  let value: String
  let caption: String
  let share: Double
}

struct NumberComparison: Equatable, Sendable {
  let first: ComparedNumber
  let second: ComparedNumber
  init?(in text: String) {
    let nothing = ComparedNumber(value: "", caption: "", share: 0)
    first = nothing
    second = nothing
  }
}

extension ChairsideCertainty {
  var text: String { "" }
}

extension ChairsideAuditStamp {
  var line: String { "" }
  static func modelName(_ id: String) -> String { "" }
}

extension ChairsideStory {
  func listenScript(withNotes: Bool) -> [String] { [] }
}

enum DockLayout: String, Sendable {
  case stacked, twoRows, oneRow, stub
  static func fitting(width: Double, scale: Double) -> DockLayout { .stub }
}

extension ChairsideLayoutTokens.TextScale {
  static func effective(device: Double, comfort: ChairsideComfortSize) -> Double { 0 }
  static func pointSize(_ size: Double, scale: Double) -> Double { 0 }
  static func fittedSize(_ size: Double, scale: Double, word: Double, room: Double) -> Double { 0 }
  static func stacksRows(scale: Double, width: Double) -> Bool { false }
}

extension ChairsideLayoutTokens.Page {
  static func gutter(for width: Double) -> Double { 0 }
}

typealias DrawingPoint = CGPoint

struct DrawingLine: Equatable, Sendable {
  let start: DrawingPoint
  let end: DrawingPoint
}

struct Pane: Equatable, Sendable {
  let corners: [DrawingPoint]
}

struct RailDrawing {
  static let wordShift: Double = 0
  let width: Double = 0
  let height: Double = 0
  let panes: [Pane] = []
  init(total: Int) {}
  func mark(under story: Int) -> DrawingLine { DrawingLine(start: .zero, end: .zero) }
}

enum StepsDrawing {
  static let width: Double = 0
  static let height: Double = 0
  static let panes: [Pane] = []
}

struct BarDrawing {
  let outline = Pane(corners: [])
  let fill = Pane(corners: [])
  let lines: [DrawingLine] = []
  init(length: Double, share: Double) {}
}
