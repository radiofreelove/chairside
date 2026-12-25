import Foundation
import XCTest

@testable import Chairside

/// What stays on the device between two visits.
@MainActor
final class LocalStoreTests: XCTestCase {
  func testAFreshDeviceRemembersNothing() throws {
    let store = LocalStore(defaults: try temporaryDefaults())
    XCTAssertEqual(store.state, ReaderState())
    XCTAssertNil(store.editionArrivedAt)
    XCTAssertEqual(store.reviewTiming, ReviewTiming())
  }

  func testWhatIsKeptComesBack() throws {
    let defaults = try temporaryDefaults()
    let story = try XCTUnwrap(SampleEditions().edition().stories.first)
    let day = try XCTUnwrap(ChairsideDate("2027-01-15"))
    var state = ReaderState()
    state.filter = StoryFilter(topics: [.lung, .breast])
    state.saved = [SavedStory(story: story, savedOn: day)]
    state.saved[0].question = "Would a program like this suit me?"
    state.nods = [story.id]
    state.visitNote = "Ask about sleep."
    state.comfort.look = .evening
    var timing = ReviewTiming()
    _ = timing.rest(on: day)
    let arrival = Date(timeIntervalSince1970: 1_800_000_000)

    let store = LocalStore(defaults: defaults)
    store.state = state
    store.editionArrivedAt = arrival
    store.reviewTiming = timing

    let nextVisit = LocalStore(defaults: defaults)
    XCTAssertEqual(nextVisit.state, state)
    XCTAssertEqual(nextVisit.editionArrivedAt, arrival)
    XCTAssertEqual(nextVisit.reviewTiming, timing)
  }

  func testDamagedDataNeverStopsTheApp() throws {
    let defaults = try temporaryDefaults()
    let store = LocalStore(defaults: defaults)
    store.state.visitNote = "Ask about sleep."
    for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("chairside.") {
      defaults.set(Data("not a state".utf8), forKey: key)
    }
    XCTAssertEqual(store.state, ReaderState())
    XCTAssertNil(store.editionArrivedAt)
    XCTAssertEqual(store.reviewTiming, ReviewTiming())
  }

  func testScheduledStateWritesCoalesceIntoOneDefaultsWrite() async throws {
    let defaults = try temporaryDefaults()
    let store = LocalStore(defaults: defaults, writeDelay: .milliseconds(50))
    var state = ReaderState()
    var note = ""
    for step in 1...50 {
      note.append(step.isMultiple(of: 10) ? " " : "a")
      state.visitNote = note
      store.scheduleStateWrite(state)
    }
    XCTAssertNil(
      defaults.data(forKey: "chairside.state.v1"),
      "Rapid edits must not write synchronously on the main actor")
    XCTAssertEqual(store.state.visitNote, note)

    try await Task.sleep(for: .milliseconds(200))
    let persisted = LocalStore(defaults: defaults).state
    XCTAssertEqual(persisted.visitNote, note)
  }

  func testFlushWritesPendingStateSynchronously() throws {
    let defaults = try temporaryDefaults()
    let store = LocalStore(defaults: defaults, writeDelay: .seconds(10))
    var state = ReaderState()
    state.visitNote = "Ask about fatigue."
    store.scheduleStateWrite(state)
    XCTAssertNil(defaults.data(forKey: "chairside.state.v1"))

    store.flush()
    let persisted = LocalStore(defaults: defaults).state
    XCTAssertEqual(persisted.visitNote, "Ask about fatigue.")
  }

  func testZeroDelayWritePersistsOffMainActorInGenerationOrder() async throws {
    let defaults = try temporaryDefaults()
    let store = LocalStore(defaults: defaults, writeDelay: .seconds(10))
    var state = ReaderState()
    for step in 1...20 {
      state.visitNote = "Note \(step)"
      store.scheduleStateWrite(state, delay: .zero)
    }
    XCTAssertNil(
      defaults.data(forKey: "chairside.state.v1"),
      "Zero-delay writes must still encode off the main actor")
    XCTAssertEqual(store.state.visitNote, "Note 20")

    await store.waitForPendingWrite()
    let persisted = LocalStore(defaults: defaults).state
    XCTAssertEqual(persisted.visitNote, "Note 20")
  }

  func testFlushAsyncPersistsPendingStateOffMainActorAndRespectsSynchronousFlush() async throws {
    let defaults = try temporaryDefaults()
    let store = LocalStore(defaults: defaults, writeDelay: .seconds(10))

    store.flushAsync()
    XCTAssertNil(defaults.data(forKey: "chairside.state.v1"))

    var state = ReaderState()
    state.visitNote = "Pending note"
    store.scheduleStateWrite(state)
    XCTAssertNil(defaults.data(forKey: "chairside.state.v1"))

    store.flushAsync()
    XCTAssertNil(
      defaults.data(forKey: "chairside.state.v1"),
      "flushAsync must not block the main actor")
    await store.waitForPendingWrite()
    XCTAssertEqual(LocalStore(defaults: defaults).state.visitNote, "Pending note")

    // A synchronous flush supersedes an in-flight async flush without stale overwrites.
    state.visitNote = "Older async"
    store.scheduleStateWrite(state)
    store.flushAsync()
    state.visitNote = "Newer sync"
    store.scheduleStateWrite(state)
    store.flush()
    XCTAssertEqual(LocalStore(defaults: defaults).state.visitNote, "Newer sync")

    await store.waitForPendingWrite()
    try await Task.sleep(for: .milliseconds(50))
    XCTAssertEqual(LocalStore(defaults: defaults).state.visitNote, "Newer sync")
  }
}

/// When it is fair to ask for a review.
final class ReviewTimingTests: XCTestCase {
  private func day(_ number: Int) -> ChairsideDate { ChairsideDate(dayNumber: 20_800 + number) }

  func testItAsksOnTheFifthDayThatEndsWithRest() {
    var timing = ReviewTiming()
    for number in [0, 1, 5, 9] {
      XCTAssertFalse(timing.rest(on: day(number)))
      XCTAssertFalse(timing.rest(on: day(number)), "One day counts once")
    }
    XCTAssertTrue(timing.rest(on: day(10)))
    XCTAssertFalse(timing.rest(on: day(10)), "It asks once")
  }

  func testItWaitsAYearAndForFiveMoreDays() {
    var timing = ReviewTiming()
    for number in 0..<4 { _ = timing.rest(on: day(number)) }
    XCTAssertTrue(timing.rest(on: day(4)))
    for number in 5..<369 {
      XCTAssertFalse(timing.rest(on: day(number)), "Day \(number) is within a year")
    }
    XCTAssertTrue(timing.rest(on: day(369)))
    XCTAssertFalse(timing.rest(on: day(369 + 365)), "One quiet day is not five")
  }

  func testAClockThatMovedBackDoesNotAskAgain() {
    var timing = ReviewTiming()
    for number in 0..<4 { _ = timing.rest(on: day(number)) }
    XCTAssertTrue(timing.rest(on: day(4)))
    for number in -900 ..< -880 { XCTAssertFalse(timing.rest(on: day(number))) }
  }
}
