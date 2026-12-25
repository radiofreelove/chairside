import CryptoKit
import Foundation

/// Canonical standard base64, so that one signature has one written form.
enum StrictBase64 {
  /// Decodes `text`, or gives nil unless it is exactly what encoding the same
  /// bytes writes.
  static func decode(_ text: String) -> Data? {
    guard isCanonical(text) else { return nil }
    return Data(base64Encoded: text)
  }

  /// Whether `text` is non-empty canonical RFC 4648 standard base64 with
  /// padding and zeroed trailing bits.
  private static func isCanonical(_ text: String) -> Bool {
    var copy = text
    return copy.withUTF8 { bytes in
      let count = bytes.count
      guard count > 0, count % 4 == 0 else { return false }

      let padding: Int
      if bytes[count - 1] == 0x3D {
        padding = bytes[count - 2] == 0x3D ? 2 : 1
      } else {
        padding = 0
      }

      let dataCount = count - padding
      var lastSextet: UInt8 = 0
      for index in 0..<dataCount {
        guard let value = sextet(bytes[index]) else { return false }
        lastSextet = value
      }

      if padding == 1 { return lastSextet & 0x03 == 0 }
      if padding == 2 { return lastSextet & 0x0F == 0 }
      return true
    }
  }

  /// The 6-bit value of a standard base64 ASCII byte, or nil for anything else.
  private static func sextet(_ byte: UInt8) -> UInt8? {
    switch byte {
    case 0x41...0x5A: byte - 0x41
    case 0x61...0x7A: byte - 0x61 + 26
    case 0x30...0x39: byte - 0x30 + 52
    case 0x2B: 62
    case 0x2F: 63
    default: nil
    }
  }
}

/// Decides whether a downloaded file is an edition that Chairside signed.
///
/// Everything here is a pure function of its inputs, so it runs on any thread
/// and the shared test vectors can replay it. It keeps nothing and sends
/// nothing.
enum EditionVerifier {
  /// Checks a signed edition file and reads it.
  ///
  /// The order matters. The envelope is read, the key is looked up in
  /// `trustedKeys`, the base64 is decoded, and the Ed25519 signature is checked
  /// before a single byte of the payload is treated as JSON.
  static func edition(
    from file: Data, trustedKeys: [String: Data], now: Date
  ) throws(ChairsideEditionRejection) -> ChairsideEdition {
    guard file.count <= ChairsideLimits.maxEnvelopeBytes,
      let envelope = try? JSONDecoder().decode(ChairsideEditionEnvelope.self, from: file)
    else { throw .malformedEnvelope }

    guard let publicKey = trustedKeys[envelope.keyID] else { throw .unknownKey }

    // The base64 length of a payload of exactly the largest size.
    let mostCharacters = (ChairsideLimits.maxPayloadBytes + 2) / 3 * 4
    guard envelope.payload.utf16.count <= mostCharacters else { throw .payloadTooLarge }
    guard let payload = StrictBase64.decode(envelope.payload),
      let signature = StrictBase64.decode(envelope.signature)
    else { throw .badBase64 }
    guard payload.count <= ChairsideLimits.maxPayloadBytes else { throw .payloadTooLarge }

    guard isSignature(signature, for: payload, by: publicKey) else { throw .badSignature }

    guard let edition = try? JSONDecoder().decode(ChairsideEdition.self, from: payload) else {
      throw .malformedPayload
    }

    // A signed edition from far in the future would move the rollback watermark
    // past every real edition.
    let latest = now.timeIntervalSince1970 + TimeInterval(ChairsideLimits.maxClockSkewSeconds)
    guard TimeInterval(edition.publishedAt.secondsSince1970) <= latest,
      TimeInterval(edition.editionDate.dayNumber * 86_400) <= latest
    else { throw .futureDated }
    return edition
  }

  /// Checks an Ed25519 signature under the strict reading of RFC 8032.
  ///
  /// The answer is no for a wrong length, a public key or `R` value that is not
  /// in canonical form, an `S` value that is not below the group order, or a
  /// signature that does not match. Dart makes the same checks before it
  /// verifies, so both languages always agree.
  static func isSignature(_ signature: Data, for message: Data, by publicKey: Data) -> Bool {
    let point = [UInt8](publicKey)
    let halves = [UInt8](signature)
    guard point.count == 32, halves.count == 64,
      isCanonicalPoint(point),
      isCanonicalPoint(Array(halves[..<32])),
      isBelow(Array(halves[32...]), groupOrder),
      let key = try? Curve25519.Signing.PublicKey(rawRepresentation: publicKey)
    else { return false }
    return key.isValidSignature(signature, for: message)
  }

  /// Whether `encoded` is the one canonical way to write its curve point.
  ///
  /// The `y` coordinate must be below the field prime, 2^255 - 19, and a point
  /// whose `x` coordinate is zero must not set the sign bit. That happens
  /// exactly when `y` is 1 or -1.
  private static func isCanonicalPoint(_ encoded: [UInt8]) -> Bool {
    var y = encoded
    let hasSignBit = y[31] & 0x80 != 0
    y[31] &= 0x7F
    guard isBelow(y, fieldPrime) else { return false }
    return !hasSignBit || (y != one && y != fieldPrimeMinusOne)
  }

  /// Compares two numbers of 32 bytes that start with their smallest byte.
  private static func isBelow(_ number: [UInt8], _ limit: [UInt8]) -> Bool {
    for (a, b) in zip(number.reversed(), limit.reversed()) where a != b { return a < b }
    return false
  }

  private static let one: [UInt8] = [1] + Array(repeating: 0, count: 31)
  private static let fieldPrime: [UInt8] = [0xED] + Array(repeating: 0xFF, count: 30) + [0x7F]
  private static let fieldPrimeMinusOne: [UInt8] =
    [0xEC] + Array(repeating: 0xFF, count: 30) + [0x7F]
  private static let groupOrder: [UInt8] =
    [
      0xED, 0xD3, 0xF5, 0x5C, 0x1A, 0x63, 0x12, 0x58,
      0xD6, 0x9C, 0xF7, 0xA2, 0xDE, 0xF9, 0xDE, 0x14,
    ] + Array(repeating: 0, count: 15) + [0x10]
}

/// The newest edition that a device has accepted.
struct EditionWatermark: Codable, Comparable, Hashable, Sendable {
  /// The edition's day.
  let editionDate: ChairsideDate

  /// When the edition was signed.
  let publishedAt: ChairsideTimestamp

  private enum CodingKeys: String, CodingKey {
    case editionDate = "edition_date"
    case publishedAt = "published_at"
  }

  /// The watermark of `edition`.
  init(of edition: ChairsideEdition) {
    editionDate = edition.editionDate
    publishedAt = edition.publishedAt
  }

  init(from decoder: any Decoder) throws {
    let fields = try decoder.container(keyedBy: CodingKeys.self)
    editionDate = try fields.date(.editionDate)
    publishedAt = try fields.timestamp(.publishedAt)
  }

  func encode(to encoder: any Encoder) throws {
    var fields = encoder.container(keyedBy: CodingKeys.self)
    try fields.encode(editionDate.text, forKey: .editionDate)
    try fields.encode(publishedAt.text, forKey: .publishedAt)
  }

  static func < (left: EditionWatermark, right: EditionWatermark) -> Bool {
    (left.editionDate, left.publishedAt) < (right.editionDate, right.publishedAt)
  }
}

/// Stops an attacker from replaying an old edition with a valid signature.
enum WatermarkGuard {
  /// Whether `incoming` is the same as or newer than `last`.
  static func accepts(_ incoming: EditionWatermark, after last: EditionWatermark?) -> Bool {
    guard let last else { return true }
    return incoming >= last
  }
}

/// Brings the edition file, and nothing else.
///
/// This is the only request the app makes. It goes to one fixed address with no
/// parameter, no header of its own, no cookie, and no account, and it leaves no
/// trace on the device. Any task can use it, because it never changes.
struct EditionDownload: Sendable {
  /// Settings for a session that stores nothing and never waits for a signal.
  static var configuration: URLSessionConfiguration {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.waitsForConnectivity = false
    configuration.timeoutIntervalForRequest = 15
    // A connection that only trickles has to end as well.
    configuration.timeoutIntervalForResource = 60
    configuration.httpShouldSetCookies = false
    configuration.httpCookieAcceptPolicy = .never
    configuration.httpCookieStorage = nil
    configuration.urlCache = nil
    configuration.urlCredentialStorage = nil
    return configuration
  }

  private let session: URLSession

  /// Creates a download that uses `configuration`.
  init(configuration: URLSessionConfiguration = EditionDownload.configuration) {
    session = URLSession(configuration: configuration)
  }

  /// The bytes of the newest edition file.
  ///
  /// Throws a `URLError` without a working connection, and `NoEdition` when the
  /// answer cannot be an edition.
  func file() async throws -> Data {
    guard let address = URL(string: ChairsideLinks.editionURL) else { throw NoEdition() }
    let delegate = ChunkedDownloadDelegate()
    let task = session.dataTask(with: address)
    task.delegate = delegate
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        delegate.attach(continuation)
        task.resume()
      }
    } onCancel: {
      task.cancel()
      delegate.finish(with: .failure(CancellationError()))
    }
  }
}

/// Streams one edition response in chunks, enforcing status, redirects, and size.
private final class ChunkedDownloadDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
  private let limit: Int
  private let lock = NSLock()
  private var buffer = Data()
  private var continuation: CheckedContinuation<Data, any Error>?
  private var finished = false
  private var pendingResult: Result<Data, any Error>?

  init(limit: Int = ChairsideLimits.maxEnvelopeBytes) {
    self.limit = limit
  }

  func attach(_ continuation: CheckedContinuation<Data, any Error>) {
    let earlyResult: Result<Data, any Error>? = lock.withLock {
      if let result = pendingResult {
        pendingResult = nil
        return result
      }
      self.continuation = continuation
      return nil
    }
    if let earlyResult {
      continuation.resume(with: earlyResult)
    }
  }

  func finish(with result: Result<Data, any Error>) {
    let continuation: CheckedContinuation<Data, any Error>? = lock.withLock {
      guard !finished else { return nil }
      finished = true
      buffer = Data()
      if let continuation = self.continuation {
        self.continuation = nil
        return continuation
      }
      pendingResult = result
      return nil
    }
    continuation?.resume(with: result)
  }

  private func finishSuccessfully() {
    let pending: (CheckedContinuation<Data, any Error>, Data)? = lock.withLock {
      guard !finished else { return nil }
      finished = true
      let data = buffer
      buffer = Data()
      if let continuation = self.continuation {
        self.continuation = nil
        return (continuation, data)
      }
      pendingResult = .success(data)
      return nil
    }
    if let (continuation, data) = pending {
      continuation.resume(returning: data)
    }
  }

  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest
  ) async -> URLRequest? {
    nil
  }

  func urlSession(
    _ session: URLSession, dataTask: URLSessionDataTask,
    didReceive response: URLResponse
  ) async -> URLSession.ResponseDisposition {
    guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
      finish(with: .failure(NoEdition()))
      return .cancel
    }
    let expected = response.expectedContentLength
    if expected > Int64(limit) {
      finish(with: .failure(NoEdition()))
      return .cancel
    }
    if expected > 0 {
      reserveCapacity(min(Int(expected), limit))
    }
    return .allow
  }

  private func reserveCapacity(_ capacity: Int) {
    lock.withLock {
      guard !finished else { return }
      buffer.reserveCapacity(capacity)
    }
  }

  func urlSession(
    _ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data
  ) {
    let exceeded: Bool = lock.withLock {
      guard !finished else { return false }
      guard data.count <= limit - buffer.count else { return true }
      buffer.append(data)
      return false
    }
    if exceeded {
      finish(with: .failure(NoEdition()))
      dataTask.cancel()
    }
  }

  func urlSession(
    _ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?
  ) {
    if let error {
      finish(with: .failure(error))
    } else {
      finishSuccessfully()
    }
  }
}

/// The server answered with something other than an edition.
struct NoEdition: Error {}

/// Follows no redirect, so that one request goes to one address.
final class StayingPut: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest
  ) async -> URLRequest? { nil }
}

/// The last good edition file, so that reading works without a connection.
///
/// iOS may delete it whenever it needs the room, and backups leave it out.
/// Nothing trusts it: it passes the same checks as a fresh download each time
/// the app starts.
struct EditionCache: Sendable {
  /// The file that the app uses.
  static let standard = EditionCache(
    url: URL.cachesDirectory.appending(path: "edition_cache_v1.json"))

  /// Where the file is.
  let url: URL

  /// The file as it was downloaded, or nil.
  func file() -> Data? { try? Data(contentsOf: url) }

  /// Keeps `file` in place of the one before it.
  ///
  /// That happens in one step, which needs room for both. On a full device the
  /// older file makes way first, because the app has seen a newer edition and
  /// would refuse the older one from now on.
  func keep(_ file: Data) {
    if (try? file.write(to: url, options: .atomic)) == nil {
      try? FileManager.default.removeItem(at: url)
      guard (try? file.write(to: url, options: .atomic)) != nil else { return }
    }
    var place = url
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try? place.setResourceValues(values)
  }
}

/// What came of asking for the newest edition.
enum EditionAnswer: Equatable, Sendable {
  /// An edition that passed every check. It is in the cache already.
  case accepted(ChairsideEdition)

  /// There was no working connection.
  case offline

  /// Something arrived, and it was not an edition to trust.
  case refused
}

/// Asks for the newest edition and lets nothing through that fails a check.
///
/// The work happens away from the main actor, so a page never stutters while a
/// signature is checked.
struct EditionFetcher: Sendable {
  /// The public keys that may sign an edition, by key id.
  let trustedKeys: [String: Data]

  /// Where the last good file is kept.
  let cache: EditionCache

  /// Brings the newest file.
  let download: @Sendable () async throws -> Data

  /// The last good edition, checked again, unless it is older than `last`.
  nonisolated func cached(after last: EditionWatermark?, now: Date) async -> ChairsideEdition? {
    cache.file().flatMap { edition(in: $0, after: last, now: now) }
  }

  /// Asks for the newest edition once.
  ///
  /// A good one is in the cache before anybody hears of it. The app remembers
  /// its watermark only afterward, so an app that is closed in between never
  /// expects an edition that it no longer has.
  func newest(after last: EditionWatermark?, now: Date) async -> EditionAnswer {
    let file: Data
    do {
      file = try await download()
    } catch is URLError {
      return .offline
    } catch {
      return .refused
    }
    guard let edition = edition(in: file, after: last, now: now) else { return .refused }
    cache.keep(file)
    return .accepted(edition)
  }

  private func edition(
    in file: Data, after last: EditionWatermark?, now: Date
  ) -> ChairsideEdition? {
    guard
      let edition = try? EditionVerifier.edition(from: file, trustedKeys: trustedKeys, now: now),
      WatermarkGuard.accepts(EditionWatermark(of: edition), after: last)
    else { return nil }
    return edition
  }
}
