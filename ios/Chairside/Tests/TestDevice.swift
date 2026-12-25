import Foundation
import XCTest

@testable import Chairside

/// A web server that answers from memory and writes down what it was asked.
///
/// Tests in one class run one after another, so nothing is shared between two
/// of them at once.
final class StubServer: URLProtocol, @unchecked Sendable {
  /// What comes back.
  struct Answer: Sendable {
    var status = 200
    var body = Data()
    var chunkSize: Int?
    var headers: [String: String]?
    var error: URLError?
  }

  nonisolated(unsafe) static var answer = Answer()
  nonisolated(unsafe) static var requests: [URLRequest] = []
  nonisolated(unsafe) static var wasStopped = false

  private let lock = NSLock()
  private var stopped = false

  override class func canInit(with request: URLRequest) -> Bool { true }

  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    Self.requests.append(request)
    if let error = Self.answer.error {
      client?.urlProtocol(self, didFailWithError: error)
      return
    }
    guard let url = request.url,
      let response = HTTPURLResponse(
        url: url, statusCode: Self.answer.status, httpVersion: "HTTP/1.1",
        headerFields: Self.answer.headers)
    else { return }
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    if let chunkSize = Self.answer.chunkSize, chunkSize > 0 {
      var offset = 0
      let body = Self.answer.body
      while offset < body.count {
        if lock.withLock({ stopped }) { return }
        let end = min(offset + chunkSize, body.count)
        client?.urlProtocol(self, didLoad: body.subdata(in: offset..<end))
        offset = end
      }
      if !lock.withLock({ stopped }) {
        client?.urlProtocolDidFinishLoading(self)
      }
    } else {
      client?.urlProtocol(self, didLoad: Self.answer.body)
      client?.urlProtocolDidFinishLoading(self)
    }
  }

  override func stopLoading() {
    lock.withLock { stopped = true }
    Self.wasStopped = true
  }
}

/// A source of editions that counts how often it is asked.
actor FakeServer {
  private(set) var requests = 0
  private var file: Data?
  private var meanwhile: (@MainActor () async -> Void)?

  /// From now on, answers with `file`. Without one there is no connection.
  func serve(_ file: Data?) { self.file = file }

  /// Loses the connection of the next request, after `meanwhile` has happened.
  func loseTheNextRequest(after meanwhile: @escaping @MainActor () async -> Void) {
    self.meanwhile = meanwhile
  }

  /// Answers one request.
  func answer() async throws -> Data {
    requests += 1
    if let meanwhile {
      self.meanwhile = nil
      await meanwhile()
      throw URLError(.networkConnectionLost)
    }
    guard let file else { throw URLError(.notConnectedToInternet) }
    return file
  }
}

/// The signed sample editions in `test_vectors/`. The second one is newer. It
/// corrects one story and withdraws two.
struct SampleEditions {
  private func file() throws -> VectorObject { try VectorObject(file: "edition_retracted") }

  /// The time at which both are current.
  func now() throws -> Date { try file().moment("now") }

  /// The public key that signed them.
  func trustedKeys() throws -> [String: Data] { try file().trustedKeys() }

  /// The first edition, already read.
  func edition() throws -> ChairsideEdition {
    try JSONDecoder().decode(
      ChairsideEdition.self, from: VectorObject(file: "edition_valid_full").json("edition"))
  }

  /// The signed file of the first edition, with six stories.
  func first() throws -> Data { try file().object("envelopes").json("first") }

  /// The signed file of the second edition, with three of them.
  func second() throws -> Data { try file().object("envelopes").json("second") }

  /// The signed file of an edition of the same day without a single story.
  func empty() throws -> Data {
    try VectorObject(file: "reader_filter_visit_prep").object("empty_edition").json("envelope")
  }

  /// The signed file of the next calendar day's edition, with one story.
  func nextDay() throws -> Data {
    try VectorObject(file: "reader_filter_visit_prep").object("next_day_edition").json("envelope")
  }

  /// The first file with one letter of its payload changed.
  func changed() throws -> Data {
    var envelope = try file().object("envelopes").object("first").raw
    let payload = try XCTUnwrap(envelope["payload"] as? String)
    envelope["payload"] = payload.replacingOccurrences(
      of: "A", with: "B", range: payload.range(of: "A"))
    return try JSONSerialization.data(withJSONObject: envelope)
  }
}

extension XCTestCase {
  /// An empty cache in a folder of its own, which is gone after the test.
  func temporaryCache() throws -> EditionCache {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
    return EditionCache(url: folder.appending(path: "edition_cache_v1.json"))
  }

  /// Empty settings of their own, which are gone after the test.
  func temporaryDefaults() throws -> UserDefaults {
    let name = "chairside.test.\(UUID().uuidString)"
    addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: name) }
    return try XCTUnwrap(UserDefaults(suiteName: name))
  }
}

/// Reads aloud by writing down.
@MainActor
final class RecordingVoice: ReadingVoice {
  /// What is read now, or nil when it is quiet.
  private(set) var lines: [String]?

  /// Whether reading is currently paused.
  private(set) var isPaused = false

  /// How many times `pause()` was called.
  private(set) var pauses = 0

  /// How many times `resume()` was called.
  private(set) var resumes = 0

  /// How many times `stop()` was called.
  private(set) var stops = 0

  private var whenDone: (@MainActor () -> Void)?

  func read(_ lines: [String], whenDone: @escaping @MainActor () -> Void) {
    self.lines = lines
    self.isPaused = false
    self.whenDone = whenDone
  }

  func pause() {
    pauses += 1
    isPaused = true
  }

  func resume() {
    resumes += 1
    isPaused = false
  }

  func stop() {
    stops += 1
    lines = nil
    isPaused = false
  }

  /// Reads the last word.
  func finish() {
    lines = nil
    isPaused = false
    whenDone?()
  }
}

/// A reader's device, with a clock, a server, and a voice that a test controls.
@MainActor
final class TestDevice {
  var now: Date
  let server = FakeServer()
  let voice = RecordingVoice()
  let cache: EditionCache
  let store: LocalStore
  private let trustedKeys: [String: Data]

  init(for test: XCTestCase) throws {
    let samples = SampleEditions()
    now = try samples.now()
    trustedKeys = try samples.trustedKeys()
    cache = try test.temporaryCache()
    store = LocalStore(defaults: try test.temporaryDefaults())
  }

  /// A fresh model that has not opened yet.
  func makeModel() -> ReaderModel {
    ReaderModel(
      fetcher: EditionFetcher(
        trustedKeys: trustedKeys, cache: cache,
        download: { [server] in try await server.answer() }),
      store: store, voice: voice, now: { self.now })
  }

  /// The app before it has asked for anything.
  func coldStart() async -> ReaderModel {
    let model = makeModel()
    await model.open()
    return model
  }

  /// The app after it has asked once.
  func launch() async -> ReaderModel {
    let model = await coldStart()
    await model.refresh()
    return model
  }
}
