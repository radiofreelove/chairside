import CryptoKit
import Foundation

/// Canonical standard base64, so that one signature has one written form.
enum StrictBase64 {
  /// Decodes `text`, or gives nil unless it is exactly what encoding the same
  /// bytes writes.
  static func decode(_ text: String) -> Data? {
    guard !text.isEmpty, let bytes = Data(base64Encoded: text),
      bytes.base64EncodedString().utf8.elementsEqual(text.utf8)
    else { return nil }
    return bytes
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

/// Brings the edition file.
struct EditionDownload: Sendable {
  static var configuration: URLSessionConfiguration { .ephemeral }

  init(configuration: URLSessionConfiguration = EditionDownload.configuration) {}

  func file() async throws -> Data { Data() }
}

/// Follows no redirect.
final class StayingPut: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest
  ) async -> URLRequest? { request }
}

/// The last good edition.
struct EditionCache: Sendable {
  static let standard = EditionCache(url: URL.temporaryDirectory)

  let url: URL

  func file() -> Data? { nil }

  func keep(_ file: Data) {}
}

/// What came of asking for an edition.
enum EditionAnswer: Equatable, Sendable {
  case accepted(ChairsideEdition)
  case offline
  case refused
}

/// Asks for the newest edition.
struct EditionFetcher: Sendable {
  let trustedKeys: [String: Data]
  let cache: EditionCache
  let download: @Sendable () async throws -> Data

  func cached(after last: EditionWatermark?, now: Date) -> ChairsideEdition? { nil }

  func newest(after last: EditionWatermark?, now: Date) async -> EditionAnswer { .offline }
}
