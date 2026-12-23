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
    let next = await StayingPut().urlSession(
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
    let edition = try XCTUnwrap(fetcher.cached(after: nil, now: try samples.now()))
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

  func testTheKeptFileIsCheckedAgain() throws {
    let cache = try temporaryCache()
    let fetcher = try makeFetcher(cache)
    let now = try samples.now()
    XCTAssertNil(fetcher.cached(after: nil, now: now))

    cache.keep(try samples.first())
    let first = try XCTUnwrap(fetcher.cached(after: nil, now: now))
    XCTAssertEqual(fetcher.cached(after: EditionWatermark(of: first), now: now), first)

    cache.keep(try samples.second())
    let second = try XCTUnwrap(fetcher.cached(after: nil, now: now))
    cache.keep(try samples.first())
    XCTAssertNil(fetcher.cached(after: EditionWatermark(of: second), now: now))

    cache.keep(try samples.changed())
    XCTAssertNil(fetcher.cached(after: nil, now: now))

    cache.keep(try samples.first())
    let nobody = EditionFetcher(
      trustedKeys: [:], cache: cache, download: { throw URLError(.notConnectedToInternet) })
    XCTAssertNil(nobody.cached(after: nil, now: now), "Without keys nothing can be trusted")
  }
}
