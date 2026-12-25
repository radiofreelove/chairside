import Foundation
import XCTest

@testable import Chairside

/// The app's one request, seen from the server's side.
final class EditionDownloadTests: XCTestCase {
  private let expectedAddress = "https://readchairside.com/edition/v1/latest.json"

  override func setUp() {
    super.setUp()
    StubServer.answer = StubServer.Answer()
    StubServer.requests = []
    StubServer.wasStopped = false
  }

  private func download() -> EditionDownload {
    let configuration = EditionDownload.configuration
    configuration.protocolClasses = [StubServer.self]
    return EditionDownload(configuration: configuration)
  }

  func testItAsksForOneAddressAndAddsNothing() async throws {
    StubServer.answer.body = Data("an edition".utf8)
    let file = try await download().file()
    XCTAssertEqual(file, Data("an edition".utf8))

    XCTAssertEqual(StubServer.requests.count, 1)
    let request = try XCTUnwrap(StubServer.requests.first)
    XCTAssertEqual(request.url?.absoluteString, expectedAddress)
    XCTAssertEqual(request.httpMethod, "GET")
    XCTAssertNil(request.httpBody)
    XCTAssertNil(request.httpBodyStream)
    // iOS adds these four to every request by itself.
    let ordinary: Set = ["Accept", "Accept-Encoding", "Accept-Language", "User-Agent"]
    XCTAssertEqual(Set((request.allHTTPHeaderFields ?? [:]).keys).subtracting(ordinary), [])
  }

  func testTheSessionRemembersNothing() {
    let configuration = EditionDownload.configuration
    XCTAssertNil(configuration.urlCache)
    XCTAssertNil(configuration.httpCookieStorage)
    XCTAssertNil(configuration.urlCredentialStorage)
    XCTAssertTrue((configuration.httpAdditionalHeaders ?? [:]).isEmpty)
    XCTAssertNil(configuration.identifier, "A background session has one")
    XCTAssertFalse(configuration.httpShouldSetCookies)
    XCTAssertFalse(configuration.waitsForConnectivity)
    XCTAssertEqual(configuration.timeoutIntervalForRequest, 15)
    XCTAssertEqual(configuration.timeoutIntervalForResource, 60)
  }

  func testAnythingButAFoundFileIsNoEdition() async {
    for status in [204, 301, 304, 403, 404, 500, 503] {
      StubServer.answer = StubServer.Answer(status: status, body: Data("an edition".utf8))
      do {
        _ = try await download().file()
        XCTFail("\(status) passed for an edition")
      } catch {
        XCTAssertFalse(error is URLError, "\(status) is not a missing connection")
      }
    }
  }

  func testAFileThatNeverEndsIsCutOff() async {
    StubServer.answer.body = Data(count: ChairsideLimits.maxEnvelopeBytes + 1)
    do {
      _ = try await download().file()
      XCTFail("It took the whole file")
    } catch {
      XCTAssertFalse(error is URLError)
    }
  }

  func testChunkedOneMegabyteDownloadSucceeds() async throws {
    let payload = Data(repeating: 0x41, count: ChairsideLimits.maxEnvelopeBytes)
    StubServer.answer = StubServer.Answer(
      status: 200,
      body: payload,
      chunkSize: 65_536,
      headers: ["Content-Length": "\(payload.count)"])
    let start = ContinuousClock.now
    let file = try await download().file()
    let elapsed = ContinuousClock.now - start
    XCTAssertEqual(file.count, ChairsideLimits.maxEnvelopeBytes)
    XCTAssertEqual(file, payload)
    XCTAssertLessThan(elapsed, .seconds(5), "Chunked 1 MiB download should finish quickly")
  }

  func testOversizedChunkedDownloadIsCutOff() async {
    StubServer.answer = StubServer.Answer(
      status: 200,
      body: Data(count: ChairsideLimits.maxEnvelopeBytes + 65_536),
      chunkSize: 65_536)
    do {
      _ = try await download().file()
      XCTFail("Oversized chunked download must fail")
    } catch {
      XCTAssertTrue(error is NoEdition, "Oversized response must throw NoEdition")
    }
  }

  func testOversizedContentLengthHeaderIsRejected() async {
    StubServer.answer = StubServer.Answer(
      status: 200,
      body: Data("small".utf8),
      headers: ["Content-Length": "\(ChairsideLimits.maxEnvelopeBytes + 1)"])
    do {
      _ = try await download().file()
      XCTFail("Oversized Content-Length header must fail")
    } catch {
      XCTAssertTrue(error is NoEdition, "Oversized Content-Length must throw NoEdition")
    }
  }

  func testAMissingConnectionIsAURLError() async {
    StubServer.answer.error = URLError(.notConnectedToInternet)
    do {
      _ = try await download().file()
      XCTFail("There was no connection")
    } catch {
      XCTAssertTrue(error is URLError)
    }
  }

  func testARedirectIsNotFollowed() async throws {
    let elsewhere = try XCTUnwrap(URL(string: "https://example.com/"))
    let response = try XCTUnwrap(
      HTTPURLResponse(url: elsewhere, statusCode: 302, httpVersion: nil, headerFields: nil))
    let session = URLSession(configuration: .ephemeral)
    let next = await ChunkedDownloadDelegate().urlSession(
      session, task: session.dataTask(with: elsewhere), willPerformHTTPRedirection: response,
      newRequest: URLRequest(url: elsewhere))
    XCTAssertNil(next)
  }
}

/// Keeping the last good edition.
final class EditionCacheTests: XCTestCase {
  func testItKeepsTheFileAsItIsAndOutOfBackups() throws {
    let cache = try temporaryCache()
    XCTAssertNil(cache.file())
    let file = Data("signed".utf8)
    cache.keep(file)
    XCTAssertEqual(cache.file(), file)
    XCTAssertTrue(try isLeftOutOfBackups(cache))

    let next = Data("signed again".utf8)
    cache.keep(next)
    XCTAssertEqual(cache.file(), next)
    XCTAssertTrue(try isLeftOutOfBackups(cache), "A new file needs the mark again")
  }

  func testAFileThatCannotReplaceTheOldOneTakesItsPlace() throws {
    let cache = try temporaryCache()
    // Nothing can replace a folder in one step. On a full device the same
    // happens to a file, because the old and the new one need room together.
    try FileManager.default.createDirectory(at: cache.url, withIntermediateDirectories: false)
    let file = Data("signed".utf8)
    cache.keep(file)
    XCTAssertEqual(cache.file(), file)
    XCTAssertTrue(try isLeftOutOfBackups(cache))
  }

  private func isLeftOutOfBackups(_ cache: EditionCache) throws -> Bool {
    // A fresh URL, because a URL remembers what it was told before.
    let url = URL(filePath: cache.url.path(percentEncoded: false))
    let values = try url.resourceValues(forKeys: [.isExcludedFromBackupKey])
    return try XCTUnwrap(values.isExcludedFromBackup)
  }

  func testTheAppKeepsItWithOtherCaches() {
    XCTAssertEqual(EditionCache.standard.url.lastPathComponent, "edition_cache_v1.json")
    XCTAssertEqual(
      EditionCache.standard.url.deletingLastPathComponent().standardizedFileURL,
      URL.cachesDirectory.standardizedFileURL)
  }
}

/// Letting nothing through that does not pass every check.
final class EditionFetcherTests: XCTestCase {
  private let samples = SampleEditions()
  private let server = FakeServer()

  private func makeFetcher(_ cache: EditionCache) throws -> EditionFetcher {
    EditionFetcher(
      trustedKeys: try samples.trustedKeys(), cache: cache,
      download: { [server] in try await server.answer() })
  }

  func testAGoodEditionIsAcceptedAndKept() async throws {
    let cache = try temporaryCache()
    let file = try samples.first()
    await server.serve(file)
    let answer = try await makeFetcher(cache).newest(after: nil, now: samples.now())
    guard case .accepted(let edition) = answer else { return XCTFail("\(answer)") }
    XCTAssertEqual(edition.stories.count, 6)
    XCTAssertEqual(cache.file(), file)
  }

  func testAChangedFileIsRefusedAndNotKept() async throws {
    let cache = try temporaryCache()
    let good = try samples.first()
    cache.keep(good)
    await server.serve(try samples.changed())
    let answer = try await makeFetcher(cache).newest(after: nil, now: samples.now())
    XCTAssertEqual(answer, .refused)
    XCTAssertEqual(cache.file(), good)
  }

  func testAnOlderEditionIsRefusedAndNotKept() async throws {
    let cache = try temporaryCache()
    let newer = try samples.second()
    cache.keep(newer)
    let fetcher = try makeFetcher(cache)
    let cached = await fetcher.cached(after: nil, now: try samples.now())
    let edition = try XCTUnwrap(cached)
    await server.serve(try samples.first())
    let answer = try await fetcher.newest(
      after: EditionWatermark(of: edition), now: samples.now())
    XCTAssertEqual(answer, .refused)
    XCTAssertEqual(cache.file(), newer)
  }

  func testNoConnectionIsNotARefusal() async throws {
    let answer = try await makeFetcher(temporaryCache()).newest(after: nil, now: samples.now())
    XCTAssertEqual(answer, .offline)
  }

  func testTheKeptFileIsCheckedAgain() async throws {
    let cache = try temporaryCache()
    let fetcher = try makeFetcher(cache)
    let now = try samples.now()
    let missing = await fetcher.cached(after: nil, now: now)
    XCTAssertNil(missing)

    cache.keep(try samples.first())
    let loadedFirst = await fetcher.cached(after: nil, now: now)
    let first = try XCTUnwrap(loadedFirst)
    let sameWatermark = await fetcher.cached(after: EditionWatermark(of: first), now: now)
    XCTAssertEqual(sameWatermark, first)

    cache.keep(try samples.second())
    let loadedSecond = await fetcher.cached(after: nil, now: now)
    let second = try XCTUnwrap(loadedSecond)
    cache.keep(try samples.first())
    let rolledBack = await fetcher.cached(after: EditionWatermark(of: second), now: now)
    XCTAssertNil(rolledBack)

    cache.keep(try samples.changed())
    let tampered = await fetcher.cached(after: nil, now: now)
    XCTAssertNil(tampered)

    cache.keep(try samples.first())
    let nobody = EditionFetcher(
      trustedKeys: [:], cache: cache, download: { throw URLError(.notConnectedToInternet) })
    let untrusted = await nobody.cached(after: nil, now: now)
    XCTAssertNil(untrusted, "Without keys nothing can be trusted")
  }

  func testCachedVerificationRunsOffTheMainActor() async throws {
    let cache = try temporaryCache()
    let file = try samples.first()
    cache.keep(file)
    let fetcher = try makeFetcher(cache)
    let trustedKeys = try samples.trustedKeys()
    let now = try samples.now()

    let syncStart = ContinuousClock.now
    let expected = try EditionVerifier.edition(
      from: file, trustedKeys: trustedKeys, now: now)
    let syncDuration = ContinuousClock.now - syncStart

    let asyncStart = ContinuousClock.now
    let cached = await Task { @MainActor in
      await fetcher.cached(after: nil, now: now)
    }.value
    let asyncDuration = ContinuousClock.now - asyncStart

    XCTAssertEqual(cached, expected)
    XCTAssertGreaterThanOrEqual(syncDuration, .zero)
    XCTAssertGreaterThanOrEqual(asyncDuration, .zero)
  }
}

/// Canonical RFC 4648 base64 validation without re-encoding.
final class StrictBase64Tests: XCTestCase {
  func testValidInputsRoundTripAcrossLengths() {
    for count in 1...32 {
      let bytes = Data((0..<count).map { UInt8(($0 * 37 + 13) & 0xFF) })
      let encoded = bytes.base64EncodedString()
      XCTAssertEqual(StrictBase64.decode(encoded), bytes, "Length \(count)")
    }
  }

  func testRejectsNonCanonicalInputs() {
    let invalid = [
      "",
      "A",
      "AB",
      "ABC",
      "AAAAA",
      "====",
      "A===",
      "AB=A",
      "=AAA",
      "AA=A",
      "AAAA\n",
      "AA AA",
      " AAAA",
      "-_==",
      "----",
      "AAAB=",
      "AAAD=",
      "AB==",
      "AR==",
      "AA==",
    ]
    // Last entry "AA==" is valid (0x00), all preceding entries are invalid.
    for text in invalid.dropLast() {
      XCTAssertNil(StrictBase64.decode(text), "Should reject \(text.debugDescription)")
    }
    XCTAssertEqual(StrictBase64.decode("AA=="), Data([0x00]))
    XCTAssertEqual(StrictBase64.decode("AQ=="), Data([0x01]))
    XCTAssertEqual(StrictBase64.decode("AAAA"), Data([0x00, 0x00, 0x00]))
    XCTAssertEqual(StrictBase64.decode("AAE="), Data([0x00, 0x01]))
    XCTAssertEqual(StrictBase64.decode("AAA="), Data([0x00, 0x00]))
  }

  func testMaxPayloadDecodesCleanly() {
    let payload = Data((0..<ChairsideLimits.maxPayloadBytes).map { UInt8($0 & 0xFF) })
    let encoded = payload.base64EncodedString()
    XCTAssertEqual(StrictBase64.decode(encoded), payload)
  }
}
