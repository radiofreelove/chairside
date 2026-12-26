import Foundation
import UIKit
import XCTest

@testable import Chairside

/// The app without its screen.
@MainActor
final class ReaderModelTests: XCTestCase {
  private let samples = SampleEditions()

  // MARK: Editions

  func testTheFirstLaunchSaysThatItIsLoading() async throws {
    let model = try await TestDevice(for: self).coldStart()
    XCTAssertEqual(model.editionNotice, .loading)
    XCTAssertNil(model.emptyNotice)
    XCTAssertTrue(model.stories.isEmpty)
  }

  func testAnEditionOpensAtItsFirstStory() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    XCTAssertEqual(model.stories.count, 6)
    XCTAssertEqual(model.deck, EditionDeck(storyCount: 6))
    XCTAssertNil(model.editionNotice)
  }

  func testASecondTryBringsTheEdition() async throws {
    let device = try TestDevice(for: self)
    let model = await device.launch()
    XCTAssertEqual(model.editionNotice, .offlineEmpty)
    await device.server.serve(try samples.first())
    await model.refresh()
    XCTAssertNil(model.editionNotice)
    XCTAssertEqual(model.deck.storyCount, 6)
  }

  func testAColdStartShowsTheLastEditionAtOnce() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    _ = await device.launch()

    await device.server.serve(nil)
    let model = await device.coldStart()
    XCTAssertEqual(model.stories.count, 6)
    XCTAssertNil(model.editionNotice, "Nothing is said while the request runs")
    await model.refresh()
    XCTAssertEqual(model.editionNotice, .offlineCached)
    XCTAssertEqual(model.stories.count, 6)
  }

  func testAColdStartDoesNotTrustAChangedCache() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    _ = await device.launch()
    device.cache.keep(try samples.changed())
    let model = await device.coldStart()
    XCTAssertTrue(model.stories.isEmpty)
  }

  func testAChangedFileIsRefusedAndTheLastGoodEditionStays() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    await device.server.serve(try samples.changed())
    await model.refresh()
    XCTAssertEqual(model.editionNotice, .verifyFailed)
    XCTAssertEqual(model.stories.count, 6)
  }

  func testAnOldEditionNeverReplacesANewerOne() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.second())
    _ = await device.launch()

    await device.server.serve(try samples.first())
    let model = await device.launch()
    XCTAssertEqual(model.editionNotice, .verifyFailed)
    XCTAssertEqual(model.stories.count, 3)
  }

  func testALateEditionIsCalledLate() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    device.now.addTimeInterval(2 * 86_400)
    let model = await device.launch()
    XCTAssertEqual(model.editionNotice, .stale)
    XCTAssertTrue(ReaderNotice.stale.canRetry)
  }

  func testManualRefreshShowsCheckingNoticeWhileAutomaticStaysQuiet() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    device.now.addTimeInterval(2 * 86_400)
    let model = await device.launch()
    XCTAssertEqual(model.editionNotice, .stale)

    var noticeDuringManual: ReaderNotice?
    await device.server.loseTheNextRequest {
      noticeDuringManual = model.editionNotice
    }
    await model.refresh(manual: true)
    XCTAssertEqual(noticeDuringManual, .checking)
    XCTAssertEqual(model.editionNotice, .offlineCached)

    var noticeDuringAutomatic: ReaderNotice?
    await device.server.loseTheNextRequest {
      noticeDuringAutomatic = model.editionNotice
    }
    await model.refresh()
    XCTAssertNil(noticeDuringAutomatic)
  }

  func testReadingPositionSurvivesColdStartAndResetsOnANewEdition() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let first = await device.launch()
    first.turnOn()
    first.turnOn()
    let storyThreeID = first.stories[2].id
    XCTAssertEqual(first.deck.index, 2)
    XCTAssertEqual(first.state.openStoryID, storyThreeID)

    // Cold start on the same edition restores Story 3.
    let restored = await device.coldStart()
    XCTAssertEqual(restored.deck.index, 2)
    XCTAssertEqual(restored.openStory?.id, storyThreeID)

    // Moving to the resting card also survives cold start.
    for _ in 0..<4 { restored.turnOn() }
    XCTAssertTrue(restored.deck.isAtEnd)
    XCTAssertEqual(restored.state.openStoryID, EditionDeck.endOfEditionMarker)

    let restoredEnd = await device.coldStart()
    XCTAssertTrue(restoredEnd.deck.isAtEnd)

    // A same-day update that only withdraws stories keeps the reader at the end.
    await device.server.serve(try samples.second())
    await restoredEnd.refresh()
    XCTAssertTrue(restoredEnd.deck.isAtEnd)

    // A new day's edition resets to Story 1.
    await device.server.serve(try samples.nextDay())
    await restoredEnd.refresh()
    XCTAssertEqual(restoredEnd.deck.index, 0)
    XCTAssertEqual(restoredEnd.openStory?.id, restoredEnd.stories[0].id)
  }

  func testComingBackAsksAgainOnlyAfterThreeHours() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    device.now.addTimeInterval(3 * 3_600)
    await model.comeBack()
    var requests = await device.server.requests
    XCTAssertEqual(requests, 1)
    device.now.addTimeInterval(1)
    await model.comeBack()
    requests = await device.server.requests
    XCTAssertEqual(requests, 2)
    await model.comeBack()
    requests = await device.server.requests
    XCTAssertEqual(requests, 2)
  }

  func testComingBackWithoutAnEditionAsksAgain() async throws {
    let device = try TestDevice(for: self)
    let model = await device.launch()
    await model.comeBack()
    let requests = await device.server.requests
    XCTAssertEqual(requests, 2)
  }

  func testComingBackSoonEndsAnOldWordAboutTheConnection() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    _ = await device.launch()
    await device.server.serve(nil)
    let model = await device.launch()
    XCTAssertEqual(model.editionNotice, .offlineCached)

    device.now.addTimeInterval(600)
    await model.comeBack()
    XCTAssertNil(model.editionNotice, "The edition is minutes old, and nobody knows of a problem")
    let requests = await device.server.requests
    XCTAssertEqual(requests, 2, "Within 3 hours nothing is asked again")
  }

  func testComingBackSoonKeepsTheWordAboutAFileThatWasRefused() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    await device.server.serve(try samples.changed())
    await model.refresh()
    await model.comeBack()
    XCTAssertEqual(model.editionNotice, .verifyFailed)
  }

  func testComingBackWhileARequestRunsAsksOnceMoreIfItFails() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.coldStart()
    await device.server.loseTheNextRequest {
      model.leave()
      await model.comeBack()
    }
    await model.refresh()
    XCTAssertNil(model.editionNotice)
    XCTAssertEqual(model.stories.count, 6)
    let requests = await device.server.requests
    XCTAssertEqual(requests, 2)
  }

  func testComingBackSoonWhileARequestRunsAsksNothingMore() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    _ = await device.launch()
    let model = await device.coldStart()
    await device.server.loseTheNextRequest {
      model.leave()
      await model.comeBack()
    }
    await model.refresh()
    XCTAssertNil(model.editionNotice)
    let requests = await device.server.requests
    XCTAssertEqual(requests, 2, "The edition is minutes old")
  }

  func testTheFirstLaunchAsksOnceEvenWithoutAConnection() async throws {
    let device = try TestDevice(for: self)
    let model = await device.coldStart()
    // The window becomes active while the first request runs. Nobody left.
    await device.server.loseTheNextRequest { await model.comeBack() }
    await model.refresh()
    XCTAssertEqual(model.editionNotice, .offlineEmpty)
    let requests = await device.server.requests
    XCTAssertEqual(requests, 1)
  }

  func testADayWithoutStoriesIsOverAtOnceUnlessItIsOld() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.empty())
    let model = await device.launch()
    XCTAssertEqual(model.emptyNotice, .noStories)
    XCTAssertNil(model.editionNotice)
    XCTAssertEqual(model.page, .end)

    await device.server.serve(nil)
    await model.refresh()
    XCTAssertEqual(model.editionNotice, .offlineCached)
    XCTAssertEqual(model.emptyNotice, .latestIsEmpty)
    XCTAssertEqual(model.page, .notice)

    await device.server.serve(try samples.empty())
    device.now.addTimeInterval(2 * 86_400)
    await model.refresh()
    XCTAssertEqual(model.editionNotice, .stale)
    XCTAssertEqual(model.emptyNotice, .latestIsEmpty)
    XCTAssertEqual(model.page, .notice)
  }

  func testTwoRequestsNeverRunAtOnce() async throws {
    let device = try TestDevice(for: self)
    let model = await device.coldStart()
    async let first: Void = model.refresh()
    async let second: Void = model.refresh()
    _ = await (first, second)
    let requests = await device.server.requests
    XCTAssertEqual(requests, 1)
  }

  func testColdStartWithUnchangedCacheDoesNotRewriteSettings() async throws {
    let name = "chairside.test.\(UUID().uuidString)"
    addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: name) }
    let defaults = try XCTUnwrap(CountingDefaults(suiteName: name))
    let cache = try temporaryCache()
    let server = FakeServer()
    let voice = RecordingVoice()
    let now = try samples.now()
    let fetcher = EditionFetcher(
      trustedKeys: try samples.trustedKeys(), cache: cache,
      download: { try await server.answer() })

    await server.serve(try samples.first())
    let first = ReaderModel(
      fetcher: fetcher, store: LocalStore(defaults: defaults), voice: voice, now: { now })
    await first.open()
    await first.refresh()
    XCTAssertEqual(first.stories.count, 6)
    XCTAssertEqual(defaults.writes(forKey: "chairside.state.v1"), 1)

    defaults.resetCounts()
    let next = ReaderModel(
      fetcher: fetcher, store: LocalStore(defaults: defaults), voice: voice, now: { now })
    await next.open()
    XCTAssertEqual(next.stories.count, 6)
    XCTAssertEqual(
      defaults.writes(forKey: "chairside.state.v1"), 0,
      "Unchanged cold start must not rewrite UserDefaults")

    // Reader edits still write through immediately.
    next.toggleNod(next.stories[0].id)
    XCTAssertEqual(defaults.writes(forKey: "chairside.state.v1"), 1)
  }

  func testRefreshAndComeBackWaitForInFlightOpen() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.second())
    _ = await device.launch()
    let baselineRequests = await device.server.requests
    XCTAssertEqual(baselineRequests, 1)

    // Start open() and comeBack() concurrently while edition is fresh (< 3 hours).
    let freshModel = device.makeModel()
    async let openingFresh: Void = freshModel.open()
    async let returningFresh: Void = freshModel.comeBack()
    _ = await (openingFresh, returningFresh)
    XCTAssertEqual(freshModel.stories.count, 3)
    let requestsAfterComeBack = await device.server.requests
    XCTAssertEqual(
      requestsAfterComeBack, baselineRequests,
      "comeBack() must wait for open() to load the cached edition before checking freshness")

    // Start open() and refresh() concurrently with an older edition on the server.
    await device.server.serve(try samples.first())
    let rollbackModel = device.makeModel()
    async let openingRollback: Void = rollbackModel.open()
    async let refreshingRollback: Void = rollbackModel.refresh()
    _ = await (openingRollback, refreshingRollback)
    XCTAssertEqual(rollbackModel.editionNotice, .verifyFailed)
    XCTAssertEqual(
      rollbackModel.stories.count, 3,
      "refresh() must wait for open() to load the watermark before accepting an older edition")
  }

  // MARK: Pages

  func testPagesTurnAndStayWithTheirStory() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    model.turnBack()
    XCTAssertEqual(model.deck.index, 0)
    model.turnOn()
    model.turnOn()
    let open = model.stories[model.deck.index].id

    await device.server.serve(try samples.second())
    await model.refresh()
    XCTAssertEqual(model.stories.count, 3)
    XCTAssertEqual(model.stories[model.deck.index].id, open)

    model.turnOn()
    model.turnOn()
    XCTAssertTrue(model.deck.isAtEnd)
    model.turnBack()
    XCTAssertEqual(model.deck.index, 2)
    model.turnToTop()
    XCTAssertEqual(model.deck.index, 0)
  }

  func testJumpToStoryKeepsCurrentFilterWhenVisibleAndSwitchesToSavedWhenAbsent() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    let target = model.stories[3]
    model.toggleSave(target.id)
    model.toggleListening(to: model.stories[0])

    // Present in the current visible deck: keeps current filter and jumps directly.
    model.jumpToStory(target.id)
    XCTAssertTrue(model.filter.isEverything)
    XCTAssertEqual(model.openStory?.id, target.id)
    XCTAssertEqual(model.deck.index, 3)
    XCTAssertNil(device.voice.lines)

    // Hidden by an active topic filter: switches to Saved and lands on that story.
    let otherTopic = model.stories[1].cancerTag
    XCTAssertNotEqual(otherTopic, target.cancerTag)
    model.toggleTopic(otherTopic)
    XCTAssertFalse(model.stories.contains { $0.id == target.id })
    model.jumpToStory(target.id)
    XCTAssertTrue(model.filter.savedOnly)
    XCTAssertEqual(model.openStory?.id, target.id)
    XCTAssertEqual(model.deck.index, 0)

    // Saved story from an earlier edition no longer in today's edition: switches to Saved.
    let earlierID = model.state.edition!.stories[0].id
    model.showEverything()
    model.toggleSave(earlierID)
    await device.server.serve(try samples.second())
    await model.refresh()
    XCTAssertFalse(model.stories.contains { $0.id == earlierID })
    model.jumpToStory(earlierID)
    XCTAssertTrue(model.filter.savedOnly)
    XCTAssertEqual(model.openStory?.id, earlierID)

    // Unknown story leaves deck unchanged.
    let before = model.deck
    model.jumpToStory("00000000-0000-4000-8000-999999999999")
    XCTAssertEqual(model.deck, before)
  }

  func testAFilterStartsAtItsFirstStory() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    model.turnOn()
    let topic = model.stories[1].cancerTag
    model.toggleTopic(topic)
    XCTAssertEqual(model.deck.index, 0)
    XCTAssertEqual(model.deck.storyCount, model.stories.count)
    XCTAssertTrue(model.stories.allSatisfy { $0.cancerTag == topic || $0.isSupportiveCare })

    model.showSavedOnly()
    XCTAssertEqual(model.emptyNotice, .nothingSaved)
    XCTAssertEqual(model.deck.storyCount, 0)
    model.showEverything()
    XCTAssertEqual(model.deck, EditionDeck(storyCount: 6))
  }

  func testTheSwitchesOfTheFilterTellAndChangeWhatIsShown() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    XCTAssertTrue(model[shows: .everything])

    let topic = model.stories[1].cancerTag
    model[shows: .topic(topic)] = true
    XCTAssertTrue(model[shows: .topic(topic)])
    XCTAssertFalse(model[shows: .everything])
    XCTAssertEqual(model.stories.count, 1)
    model[shows: .topic(topic)] = false
    XCTAssertTrue(model[shows: .everything], "No topic means every topic")

    model[shows: .saved] = true
    XCTAssertTrue(model[shows: .saved])
    XCTAssertEqual(model.emptyNotice, .nothingSaved)
    model[shows: .saved] = false
    XCTAssertTrue(model[shows: .everything])

    model[shows: .everything] = false
    XCTAssertTrue(model[shows: .everything], "There is always something to show")
  }

  func testFilterCountsReflectEditionSavedAndSupportiveCareOverlap() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    let counts = model.filterCounts
    XCTAssertEqual(counts.all, 6)
    XCTAssertEqual(counts.saved, 0)
    XCTAssertEqual(counts.count(for: .breast), 1)
    XCTAssertEqual(counts.count(for: .supportiveCare), 3)
    XCTAssertEqual(counts.count(for: .sarcoma), 0)

    model.toggleSave(model.stories[0].id)
    XCTAssertEqual(model.filterCounts.saved, 1)

    // Breast (1, supportive care) + Supportive Care (3) deduplicates to 3 visible stories.
    model.toggleTopic(.breast)
    model.toggleTopic(.supportiveCare)
    XCTAssertEqual(model.stories.count, 3)
    XCTAssertEqual(ChairsideCopy.filterDone(count: model.stories.count), "Show 3 stories")
  }

  func testAWiderChoiceOfTopicsStartsAtItsFirstStory() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    model.toggleTopic(model.stories[5].cancerTag)
    XCTAssertLessThan(model.stories.count, 6)
    model.showEverything()
    XCTAssertEqual(model.deck, EditionDeck(storyCount: 6))
  }

  func testTheOpenStoryStaysOpenWhenAnEarlierOneIsRemoved() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    for id in model.stories.prefix(3).map(\.id) { model.toggleSave(id) }
    model.showSavedOnly()
    model.turnOn()
    let open = model.stories[1]
    model.toggleListening(to: open)
    model.toggleSave(model.stories[0].id)
    XCTAssertEqual(model.stories.count, 2)
    XCTAssertEqual(model.stories[model.deck.index].id, open.id)
    XCTAssertNotNil(device.voice.lines, "Nobody turned the page")
  }

  func testRemovingTheLastSavedStoryKeepsThePageInRange() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    let ids = model.stories.prefix(2).map(\.id)
    for id in ids { model.toggleSave(id) }
    model.showSavedOnly()
    model.turnOn()
    for id in ids { model.toggleSave(id) }
    XCTAssertEqual(model.deck, EditionDeck(storyCount: 0))
  }

  // MARK: What the reader leaves

  func testSavedThingsSurviveAColdStart() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    let story = model.stories[0]
    model.toggleSave(story.id)
    model.updateQuestion(story.id, "Would a program like this suit me?")
    model.toggleNod(story.id)
    model.updateVisitNote("Ask about sleep.")
    model.updateComfort(look: .evening, thumbSide: .left)

    let next = await device.coldStart()
    XCTAssertEqual(next.state, model.state)
    let saved = try XCTUnwrap(next.state.savedStory(story.id))
    XCTAssertEqual(saved.question, "Would a program like this suit me?")
    XCTAssertTrue(next.hasNod(story.id))
    XCTAssertEqual(next.state.comfort.look, .evening)
    XCTAssertEqual(next.state.comfort.thumbSide, .left)
  }

  func testVisitPrepUsesTheReadersOwnDay() async throws {
    let moment = Date(timeIntervalSince1970: 1_800_000_000)  // 2027-01-15T08:00:00Z
    func day(in zone: String) throws -> String {
      ChairsideDate(of: moment, in: try XCTUnwrap(TimeZone(identifier: zone))).text
    }
    XCTAssertEqual(try day(in: "UTC"), "2027-01-15")
    XCTAssertEqual(try day(in: "Pacific/Honolulu"), "2027-01-14")
    XCTAssertEqual(try day(in: "Pacific/Kiritimati"), "2027-01-15")

    let device = try TestDevice(for: self)
    let model = await device.coldStart()
    XCTAssertEqual(model.visitPrep.today, ChairsideDate(of: device.now, in: .current))
  }

  // MARK: Reading aloud

  func testReadingAloudStopsWhenThePageChanges() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    let story = model.stories[0]
    let changes: [(String, @MainActor () async -> Void)] = [
      ("the reader stops it", { model.stopReading() }),
      ("the reader toggles it off", { model.toggleListening(to: story) }),
      ("a page turns", { model.turnOn() }),
      ("the edition starts again", { model.turnToTop() }),
      ("the filter changes", { model.showSavedOnly() }),
      ("the filter opens", { model.showEverything() }),
    ]
    for (reason, change) in changes {
      model.toggleListening(to: story)
      XCTAssertTrue(model.isReadingAloud(story.id), reason)
      XCTAssertNotNil(device.voice.lines, reason)
      await change()
      XCTAssertNil(device.voice.lines, reason)
      XCTAssertFalse(model.isReadingAloud(story.id), reason)
    }
  }

  func testReadingAloudEndsByItself() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    let story = model.stories[0]
    model.toggleListening(to: story)
    XCTAssertEqual(
      device.voice.lines, story.listenScript(withNotes: false, isRetracted: false))
    device.voice.finish()
    XCTAssertFalse(model.isReadingAloud(story.id))

    model[hasOpenNotes: story.id] = true
    model.toggleListening(to: story)
    XCTAssertEqual(
      device.voice.lines, story.listenScript(withNotes: true, isRetracted: false))
  }

  func testARetractedStoryWarnsBeforeItIsReadAloud() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    for story in model.stories { model.toggleSave(story.id) }
    await device.server.serve(try samples.second())
    await model.refresh()
    model.showSavedOnly()

    let retracted = try XCTUnwrap(model.state.saved.first { $0.isRetracted }).story
    model.toggleListening(to: retracted)
    XCTAssertEqual(
      Array(device.voice.lines?.prefix(3) ?? []),
      [ChairsideCopy.retractedSaved, retracted.spokenBadge, retracted.headline])
    model.toggleListening(to: retracted)

    let sound = try XCTUnwrap(model.state.saved.first { !$0.isRetracted }).story
    model.toggleListening(to: sound)
    XCTAssertEqual(
      Array(device.voice.lines?.prefix(2) ?? []),
      [sound.spokenBadge, sound.headline])
  }

  func testReadingAloudStopsWhenItsStoryIsWithdrawn() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    model.toggleListening(to: model.stories[0])
    await device.server.serve(try samples.second())
    await model.refresh()
    XCTAssertNil(device.voice.lines)

    // The open story is still there, so nothing interrupts it.
    model.toggleListening(to: model.stories[0])
    await model.refresh()
    XCTAssertNotNil(device.voice.lines)
  }

  func testReadingAloudStopsWhenItsSavedStoryIsRemoved() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    let story = model.stories[0]
    model.toggleSave(story.id)
    model.toggleListening(to: story)
    model.toggleSave(story.id)
    XCTAssertNotNil(device.voice.lines, "The story is still on the page")

    model.toggleSave(story.id)
    model.showSavedOnly()
    model.toggleListening(to: story)
    model.toggleSave(story.id)
    XCTAssertNil(device.voice.lines)
  }

  func testReadingAloudCanPauseResumeAndStop() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    let story = model.stories[0]

    XCTAssertEqual(model.readingState, .idle)
    model.toggleListening(to: story)
    XCTAssertEqual(model.readingState, .speaking(story.id))
    XCTAssertTrue(model.isReadingAloud(story.id))
    XCTAssertFalse(model.isPausedReading(story.id))

    model.pauseListening()
    XCTAssertEqual(model.readingState, .paused(story.id))
    XCTAssertFalse(model.isReadingAloud(story.id))
    XCTAssertTrue(model.isPausedReading(story.id))
    XCTAssertEqual(device.voice.pauses, 1)
    XCTAssertNotNil(device.voice.lines)

    model.resumeListening()
    XCTAssertEqual(model.readingState, .speaking(story.id))
    XCTAssertTrue(model.isReadingAloud(story.id))
    XCTAssertFalse(model.isPausedReading(story.id))
    XCTAssertEqual(device.voice.resumes, 1)

    model.stopReading()
    XCTAssertEqual(model.readingState, .idle)
    XCTAssertNil(device.voice.lines)
  }

  func testLeavingPausesActiveSpeechWithoutAutoResumingOnReturn() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    let story = model.stories[0]

    model.toggleListening(to: story)
    model.leave()
    XCTAssertEqual(model.readingState, .paused(story.id))
    XCTAssertTrue(device.voice.isPaused)
    XCTAssertNotNil(device.voice.lines)
    XCTAssertEqual(device.voice.pauses, 1)
    XCTAssertEqual(device.voice.stops, 0)

    await model.comeBack()
    XCTAssertEqual(model.readingState, .paused(story.id), "Returning must not auto-play")
    XCTAssertEqual(device.voice.resumes, 0)

    model.resumeListening()
    XCTAssertEqual(model.readingState, .speaking(story.id))
    XCTAssertEqual(device.voice.resumes, 1)
  }

  func testPausedReadingStopsOnNavigationFilterWithdrawalOrSystemCancel() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    let story = model.stories[0]

    // Page turn while paused stops speech.
    model.toggleListening(to: story)
    model.pauseListening()
    model.turnOn()
    XCTAssertEqual(model.readingState, .idle)
    XCTAssertNil(device.voice.lines)

    // Filter change while paused stops speech.
    model.turnToTop()
    model.toggleListening(to: story)
    model.pauseListening()
    model.showSavedOnly()
    XCTAssertEqual(model.readingState, .idle)
    XCTAssertNil(device.voice.lines)

    // System cancellation while paused returns cleanly to idle.
    model.showEverything()
    model.toggleListening(to: story)
    model.pauseListening()
    device.voice.finish()
    XCTAssertEqual(model.readingState, .idle)
    XCTAssertNil(device.voice.lines)
  }

  func testPresentingAnySheetPausesActiveSpeechWithoutResumingOnDismiss() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    let story = model.stories[0]
    let term = try XCTUnwrap(story.glossary.first)
    let sheets: [OpenSheet] = [.word(term), .visitPrep, .filter, .comfort, .about]

    model.toggleListening(to: story)
    XCTAssertEqual(model.readingState, .speaking(story.id))

    for (index, sheet) in sheets.enumerated() {
      EditionScreen.handleSheetPresentation(sheet, model: model)
      XCTAssertEqual(model.readingState, .paused(story.id))
      XCTAssertTrue(device.voice.isPaused)
      XCTAssertEqual(device.voice.pauses, index + 1)
      XCTAssertEqual(device.voice.resumes, index)

      EditionScreen.handleSheetPresentation(nil, model: model)
      XCTAssertEqual(model.readingState, .paused(story.id), "Closing a sheet must not auto-play")
      XCTAssertEqual(device.voice.resumes, index)

      model.resumeListening()
      XCTAssertEqual(model.readingState, .speaking(story.id))
      XCTAssertEqual(device.voice.resumes, index + 1)
    }
  }

  func testTogglingStudyNotesStopsSpeakingOrPausedStoryWithoutInterruptingOthers() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    let story = model.stories[0]
    let otherStory = model.stories[1]

    // Opening study notes while speaking stops speech so the next Listen includes notes.
    model.toggleListening(to: story)
    XCTAssertEqual(
      device.voice.lines, story.listenScript(withNotes: false, isRetracted: false))
    model[hasOpenNotes: story.id] = true
    XCTAssertEqual(model.readingState, .idle)
    XCTAssertNil(device.voice.lines)
    XCTAssertEqual(device.voice.stops, 1)

    // Starting Listen again uses the open study notes.
    model.toggleListening(to: story)
    XCTAssertEqual(
      device.voice.lines, story.listenScript(withNotes: true, isRetracted: false))

    // Idempotent writes and toggling another story's notes do not interrupt playback.
    model[hasOpenNotes: story.id] = true
    model[hasOpenNotes: otherStory.id] = true
    XCTAssertEqual(model.readingState, .speaking(story.id))
    XCTAssertEqual(device.voice.stops, 1)

    // Closing study notes while paused stops speech and resets to idle.
    model.pauseListening()
    XCTAssertEqual(model.readingState, .paused(story.id))
    model[hasOpenNotes: story.id] = false
    XCTAssertEqual(model.readingState, .idle)
    XCTAssertNil(device.voice.lines)
    XCTAssertEqual(device.voice.stops, 2)

    // Starting Listen again omits study notes.
    model.toggleListening(to: story)
    XCTAssertEqual(
      device.voice.lines, story.listenScript(withNotes: false, isRetracted: false))
  }

  // MARK: Asking for a review

  func testRestIsCountedOnceADay() async throws {
    let device = try TestDevice(for: self)
    let model = await device.coldStart()
    var asked = 0
    for _ in 0..<5 {
      if model.rest() { asked += 1 }
      if model.rest() { asked += 1 }
      device.now.addTimeInterval(86_400)
    }
    XCTAssertEqual(asked, 1)
  }

  // MARK: Isolated notes and flushing

  func testTypingQuestionIsolatesObservationSlices() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    let first = model.stories[0]
    let second = model.stories[1]
    model.toggleSave(first.id)
    model.toggleSave(second.id)

    let unrelatedChanges = LockedCounter()
    let questionChanges = LockedCounter()

    withObservationTracking {
      _ = model.comfort
      _ = model.stories
      _ = model.page
      _ = model.editionDate
      _ = model.editionNotice
      _ = model.emptyNotice
      _ = model.retractedSavedNotice
      _ = model.hasRetractedSaved
      _ = model.hasVisitPrepExport
      _ = model.isSaved(first.id)
      _ = model.isRetracted(first.id)
      _ = model.hasNod(first.id)
      _ = model.savedStories
      _ = model.question(for: second.id)
      _ = model.visitNote
    } onChange: {
      unrelatedChanges.increment()
    }

    withObservationTracking {
      _ = model.question(for: first.id)
    } onChange: {
      questionChanges.increment()
    }

    var typed = ""
    for step in 1...50 {
      typed.append(step.isMultiple(of: 10) ? " " : "q")
      model.updateQuestion(first.id, typed)
    }

    XCTAssertEqual(unrelatedChanges.value, 0)
    XCTAssertGreaterThan(questionChanges.value, 0)
    XCTAssertEqual(model.question(for: first.id), typed)
    XCTAssertTrue(model.visitPrep.plainText.contains(typed))
  }

  func testHasVisitPrepExportTransitionsAcrossNotesSavedStoriesAndRetractions() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    let first = model.stories[0]
    let second = model.stories[1]

    XCTAssertFalse(model.hasVisitPrepExport)

    // Typing the first character into visitNote flips hasVisitPrepExport immediately.
    let firstCharFlip = LockedCounter()
    withObservationTracking {
      _ = model.hasVisitPrepExport
    } onChange: {
      firstCharFlip.increment()
    }
    model.updateVisitNote("A")
    XCTAssertTrue(model.hasVisitPrepExport)
    XCTAssertEqual(firstCharFlip.value, 1)

    // Subsequent non-empty keystrokes do not invalidate hasVisitPrepExport.
    let typingChanges = LockedCounter()
    withObservationTracking {
      _ = model.hasVisitPrepExport
    } onChange: {
      typingChanges.increment()
    }
    model.updateVisitNote("Ask about side effects.")
    model.updateVisitNote("Ask about side effects and labs.")
    XCTAssertEqual(typingChanges.value, 0)
    XCTAssertTrue(model.hasVisitPrepExport)
    XCTAssertTrue(model.visitPrep.plainText.contains("Ask about side effects and labs."))

    // Clearing the last character flips hasVisitPrepExport back to false immediately.
    let clearFlip = LockedCounter()
    withObservationTracking {
      _ = model.hasVisitPrepExport
    } onChange: {
      clearFlip.increment()
    }
    model.updateVisitNote("")
    XCTAssertFalse(model.hasVisitPrepExport)
    XCTAssertEqual(clearFlip.value, 1)

    // Saving a story enables export; editing or clearing visitNote does not flip it.
    model.toggleSave(first.id)
    XCTAssertTrue(model.hasVisitPrepExport)
    let noteWithSavedChanges = LockedCounter()
    withObservationTracking {
      _ = model.hasVisitPrepExport
    } onChange: {
      noteWithSavedChanges.increment()
    }
    model.updateVisitNote("Bring medication list.")
    model.updateVisitNote("")
    XCTAssertEqual(noteWithSavedChanges.value, 0)
    XCTAssertTrue(model.hasVisitPrepExport)

    // Retracting the only saved story disables export while visitNote is empty.
    await device.server.serve(try samples.second())
    await model.refresh()
    XCTAssertTrue(model.hasRetractedSaved)
    XCTAssertFalse(model.hasVisitPrepExport)

    // Typing into visitNote re-enables export even when all saved stories are retracted.
    model.updateVisitNote("Ask about follow-up.")
    XCTAssertTrue(model.hasVisitPrepExport)
    XCTAssertTrue(model.visitPrep.plainText.contains("Ask about follow-up."))
    XCTAssertFalse(model.visitPrep.plainText.contains(first.headline))
    model.updateVisitNote("")
    XCTAssertFalse(model.hasVisitPrepExport)

    // Saving an active story enables export; removing disables it; undo restores it.
    model.toggleSave(second.id)
    XCTAssertTrue(model.hasVisitPrepExport)
    model.toggleSave(second.id)
    XCTAssertFalse(model.hasVisitPrepExport)
    model.undoRemove()
    XCTAssertTrue(model.hasVisitPrepExport)
  }

  func testSinglePassUpdateQuestionReturnsCleanedTextOnlyWhenChanged() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    let story = model.stories[0]
    let savedOn = try XCTUnwrap(ChairsideDate("2026-12-23"))

    var machine = ReaderStateMachine(trustedKeys: [:], state: model.state)
    // Unsaved story returns nil and makes no changes.
    XCTAssertNil(machine.updateQuestion(story.id, "Ignored while unsaved"))

    machine.toggleSave(story.id, on: savedOn)
    let cleaned = machine.updateQuestion(story.id, "Line one\r\nLine two\u{0007}")
    XCTAssertEqual(cleaned, "Line one\nLine two")
    XCTAssertEqual(machine.state.savedStory(story.id)?.question, "Line one\nLine two")

    // Repeating identical cleaned text returns nil.
    XCTAssertNil(machine.updateQuestion(story.id, "Line one\nLine two"))

    // Text over the 280-character limit truncates once and returns nil on further overflow.
    let atLimit = String(repeating: "a", count: ChairsideLimits.maxQuestionLength)
    XCTAssertEqual(machine.updateQuestion(story.id, atLimit + "extra"), atLimit)
    XCTAssertNil(machine.updateQuestion(story.id, atLimit + "more"))

    // On-demand share text reflects both the updated question and visit note.
    model.toggleSave(story.id)
    model.updateQuestion(story.id, "Could this trial apply to me?")
    model.updateVisitNote("Bring biopsy report.")
    let shareText = model.visitPrep.plainText
    XCTAssertTrue(shareText.contains(story.headline))
    XCTAssertTrue(shareText.contains("Could this trial apply to me?"))
    XCTAssertTrue(shareText.contains("Bring biopsy report."))
  }

  func testLeavingAndTurningPagesFlushPendingNoteEditsSynchronously() async throws {
    let defaults = try temporaryDefaults()
    let cache = try temporaryCache()
    let server = FakeServer()
    await server.serve(try samples.first())
    let now = try samples.now()
    let model = ReaderModel(
      fetcher: EditionFetcher(
        trustedKeys: try samples.trustedKeys(), cache: cache,
        download: { [server] in try await server.answer() }),
      store: LocalStore(defaults: defaults, writeDelay: .seconds(10)),
      voice: RecordingVoice(),
      now: { now })
    await model.open()
    await model.refresh()

    let story = model.stories[0]
    model.toggleSave(story.id)
    model.updateQuestion(story.id, "Ask at Tuesday's visit?")
    model.updateVisitNote("Bring lab summary.")
    model.leave()

    let afterLeave = LocalStore(defaults: defaults).state
    XCTAssertEqual(afterLeave.savedStory(story.id)?.question, "Ask at Tuesday's visit?")
    XCTAssertEqual(afterLeave.visitNote, "Bring lab summary.")

    model.updateQuestion(story.id, "Updated before turning page.")
    model.turnOn()

    let afterTurn = LocalStore(defaults: defaults).state
    XCTAssertEqual(afterTurn.savedStory(story.id)?.question, "Updated before turning page.")
  }

  func testRetractedSavedStorySurfacesNoticeAndIsExcludedFromVisitPrepExport() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    let first = model.stories[0]
    let second = model.stories[1]
    model.toggleSave(first.id)
    model.updateQuestion(first.id, "Keep this private question.")
    model.toggleSave(second.id)
    XCTAssertNil(model.retractedSavedNotice)
    XCTAssertFalse(model.hasRetractedSaved)
    XCTAssertEqual(model.retractedSavedCount, 0)

    await device.server.serve(try samples.second())
    await model.refresh()

    XCTAssertEqual(model.retractedSavedNotice, .retractedSaved)
    XCTAssertTrue(model.hasRetractedSaved)
    XCTAssertEqual(model.retractedSavedCount, 1)
    XCTAssertFalse(model.visitPrep.isEmpty)
    XCTAssertFalse(model.visitPrep.plainText.contains(first.headline))
    XCTAssertFalse(model.visitPrep.printHTML.contains(first.headline))
    XCTAssertTrue(model.visitPrep.plainText.contains("1. \(second.headline)"))
    XCTAssertTrue(model.visitPrep.printHTML.contains("<h3>1. \(second.headline)</h3>"))

    // Removing the only active story leaves only the retracted one, so export is empty
    // while hasRetractedSaved and removal confirmation for the saved question stay true.
    model.toggleSave(second.id)
    XCTAssertTrue(model.visitPrep.isEmpty)
    XCTAssertTrue(model.hasRetractedSaved)
    XCTAssertTrue(model.needsRemovalConfirmation(first.id))
    XCTAssertEqual(model.question(for: first.id), "Keep this private question.")

    // Adding a general visit note enables export while keeping retracted content excluded.
    model.updateVisitNote("Ask about blood work timing.")
    XCTAssertFalse(model.visitPrep.isEmpty)
    XCTAssertTrue(model.hasRetractedSaved)
    XCTAssertTrue(model.visitPrep.plainText.contains("Ask about blood work timing."))
    XCTAssertFalse(model.visitPrep.plainText.contains(first.headline))
    XCTAssertFalse(model.visitPrep.plainText.contains("Keep this private question."))
    XCTAssertFalse(model.visitPrep.printHTML.contains("Keep this private question."))

    // Removing the retracted story clears the notice.
    model.toggleSave(first.id)
    XCTAssertNil(model.retractedSavedNotice)
    XCTAssertFalse(model.hasRetractedSaved)
    XCTAssertEqual(model.retractedSavedCount, 0)
  }

  func testRemovalConfirmationAndUndoPreserveQuestionAndPosition() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    let first = model.stories[0]
    let second = model.stories[1]

    model.toggleSave(first.id)
    model.toggleSave(second.id)
    XCTAssertFalse(model.needsRemovalConfirmation(first.id))

    model.updateQuestion(first.id, "Does our center offer this?")
    XCTAssertTrue(model.needsRemovalConfirmation(first.id))

    model.toggleSave(first.id)
    XCTAssertEqual(model.savedStories.map(\.id), [second.id])
    XCTAssertEqual(model.lastRemoved?.saved.id, first.id)
    XCTAssertEqual(model.lastRemoved?.index, 1)

    model.undoRemove()
    XCTAssertNil(model.lastRemoved)
    XCTAssertEqual(model.savedStories.map(\.id), [second.id, first.id])
    XCTAssertEqual(model.question(for: first.id), "Does our center offer this?")

    model.toggleSave(second.id)
    XCTAssertNotNil(model.lastRemoved)
    model.turnOn()
    XCTAssertNil(model.lastRemoved)
  }

  // MARK: Indexed ingest and deck follow

  func testSavedStoryIndexedRefreshRetractionPrecedenceAndTimestamps() throws {
    let template = try templateStoryObject()
    let savedOn = try XCTUnwrap(ChairsideDate("2026-12-23"))
    let storyID = syntheticUUID(1)
    let baseStory = try makeStory(
      from: template, id: storyID, headline: "Original headline.",
      updatedAt: "2026-12-23T12:00:00Z")
    let newerStory = try makeStory(
      from: template, id: storyID, headline: "Corrected headline.",
      updatedAt: "2026-12-24T12:00:00Z", correctionNote: "Clarified trial arm.")
    let olderStory = try makeStory(
      from: template, id: storyID, headline: "Older headline.",
      updatedAt: "2026-12-22T12:00:00Z")

    let saved = SavedStory(story: baseStory, savedOn: savedOn)

    // Retraction takes precedence even when a newer story with the same id is present.
    let retracted = saved.refreshed(
      retractedIDs: [storyID], storiesByID: [storyID: newerStory])
    XCTAssertTrue(retracted.isRetracted)
    XCTAssertEqual(retracted.story.headline, "Original headline.")

    // A newer updatedAt replaces the saved story when not retracted.
    let updated = saved.refreshed(retractedIDs: [], storiesByID: [storyID: newerStory])
    XCTAssertFalse(updated.isRetracted)
    XCTAssertEqual(updated.story.headline, "Corrected headline.")
    XCTAssertEqual(updated.story.correctionNote, "Clarified trial arm.")

    // Equal or older updatedAt leaves the saved story untouched.
    let sameTime = saved.refreshed(retractedIDs: [], storiesByID: [storyID: baseStory])
    XCTAssertEqual(sameTime, saved)
    let older = saved.refreshed(retractedIDs: [], storiesByID: [storyID: olderStory])
    XCTAssertEqual(older, saved)
  }

  func testIngestRefreshesSavedStoriesPreservingOrderAndHandlesEmptySaved() throws {
    let template = try templateStoryObject()
    let savedOn = try XCTUnwrap(ChairsideDate("2026-12-23"))
    let id1 = syntheticUUID(1)
    let id2 = syntheticUUID(2)
    let id3 = syntheticUUID(3)
    let id4 = syntheticUUID(4)

    let initialSaved = [
      SavedStory(
        story: try makeStory(
          from: template, id: id1, headline: "Story 1.", updatedAt: "2026-12-23T10:00:00Z"),
        savedOn: savedOn),
      SavedStory(
        story: try makeStory(
          from: template, id: id2, headline: "Story 2.", updatedAt: "2026-12-23T10:00:00Z"),
        savedOn: savedOn),
      SavedStory(
        story: try makeStory(
          from: template, id: id3, headline: "Story 3.", updatedAt: "2026-12-23T10:00:00Z"),
        savedOn: savedOn),
      SavedStory(
        story: try makeStory(
          from: template, id: id4, headline: "Story 4.", updatedAt: "2026-12-23T10:00:00Z"),
        savedOn: savedOn),
    ]

    let edition = try makeEdition(
      stories: [
        storyObject(
          from: template, id: id2, headline: "Story 2 corrected.",
          updatedAt: "2026-12-24T10:00:00Z", correctionNote: "Corrected wording."),
        storyObject(
          from: template, id: id3, headline: "Story 3 older.",
          updatedAt: "2026-12-22T10:00:00Z"),
      ],
      retractedIDs: [id1])

    var state = ReaderState()
    state.saved = initialSaved
    var machine = ReaderStateMachine(trustedKeys: [:], state: state)
    try machine.ingest(edition)

    XCTAssertEqual(machine.state.saved.map(\.id), [id1, id2, id3, id4])
    XCTAssertTrue(machine.state.saved[0].isRetracted)
    XCTAssertFalse(machine.state.saved[1].isRetracted)
    XCTAssertEqual(machine.state.saved[1].story.headline, "Story 2 corrected.")
    XCTAssertEqual(machine.state.saved[1].story.correctionNote, "Corrected wording.")
    XCTAssertEqual(machine.state.saved[2].story.headline, "Story 3.")
    XCTAssertEqual(machine.state.saved[3], initialSaved[3])
    XCTAssertEqual(machine.state.saved, initialSaved.map { $0.refreshed(by: edition) })

    // Removing a saved story and then ingesting refreshes lastRemoved whether saved is empty or not.
    var undoOnlyState = ReaderState()
    undoOnlyState.saved = [initialSaved[0]]
    var undoOnlyMachine = ReaderStateMachine(trustedKeys: [:], state: undoOnlyState)
    undoOnlyMachine.toggleSave(id1, on: savedOn)
    XCTAssertTrue(undoOnlyMachine.state.saved.isEmpty)
    try undoOnlyMachine.ingest(edition)
    XCTAssertEqual(undoOnlyMachine.lastRemoved?.saved.isRetracted, true)

    var undoWithSavedState = ReaderState()
    undoWithSavedState.saved = [initialSaved[0], initialSaved[1]]
    var undoWithSavedMachine = ReaderStateMachine(trustedKeys: [:], state: undoWithSavedState)
    undoWithSavedMachine.toggleSave(id2, on: savedOn)
    try undoWithSavedMachine.ingest(edition)
    XCTAssertEqual(undoWithSavedMachine.lastRemoved?.saved.story.headline, "Story 2 corrected.")

    // Empty saved list skips refresh cleanly while updating edition and watermark.
    var emptyMachine = ReaderStateMachine(trustedKeys: [:])
    try emptyMachine.ingest(edition)
    XCTAssertEqual(emptyMachine.state.edition, edition)
    XCTAssertEqual(emptyMachine.state.watermark, EditionWatermark(of: edition))
    XCTAssertTrue(emptyMachine.state.saved.isEmpty)
  }

  func testDeckFollowFallbackBehaviorInSavedOnlyMode() {
    let saved = ["a", "b", "c"]

    // Removing the open story keeps the page index in place when after is a subset of before.
    XCTAssertEqual(
      EditionDeck(storyCount: 3, index: 1).follow(from: saved, to: ["a", "c"]),
      EditionDeck(storyCount: 2, index: 1))

    // Removing the last story while it is open clamps to the resting card.
    XCTAssertEqual(
      EditionDeck(storyCount: 3, index: 2).follow(from: saved, to: ["a", "b"]),
      EditionDeck(storyCount: 2, index: 2))

    // Resting card stays at the resting card when stories are only removed.
    XCTAssertEqual(
      EditionDeck(storyCount: 3, index: 3).follow(from: saved, to: ["a"]),
      EditionDeck(storyCount: 1, index: 1))

    // Resting card resets to the first story when a new story appears.
    XCTAssertEqual(
      EditionDeck(storyCount: 3, index: 3).follow(from: saved, to: ["a", "b", "c", "d"]),
      EditionDeck(storyCount: 4, index: 0))

    // Open story removed and a new story added resets to the first story.
    XCTAssertEqual(
      EditionDeck(storyCount: 3, index: 1).follow(from: saved, to: ["a", "d"]),
      EditionDeck(storyCount: 2, index: 0))

    // Empty before and after edge cases.
    XCTAssertEqual(
      EditionDeck(storyCount: 0, index: 0).follow(from: [], to: []),
      EditionDeck(storyCount: 0, index: 0))
    XCTAssertEqual(
      EditionDeck(storyCount: 0, index: 0).follow(from: [], to: ["a"]),
      EditionDeck(storyCount: 1, index: 0))
    XCTAssertEqual(
      EditionDeck(storyCount: 2, index: 1).follow(from: ["a", "b"], to: []),
      EditionDeck(storyCount: 0, index: 0))
  }

  func testIngestAndDeckFollowScaleLinearlyWithLargeSavedAndRetractionLists() throws {
    let template = try templateStoryObject()
    let savedOn = try XCTUnwrap(ChairsideDate("2026-12-23"))
    let savedCount = 600
    let retractionCount = 6_000

    let savedObjects = (0..<savedCount).map { index in
      storyObject(
        from: template, id: syntheticUUID(index + 1),
        headline: "Saved story \(index).", updatedAt: "2026-12-23T10:00:00Z")
    }
    let savedStoriesData = try JSONSerialization.data(withJSONObject: savedObjects)
    let initialSaved = try JSONDecoder()
      .decode([ChairsideStory].self, from: savedStoriesData)
      .map { SavedStory(story: $0, savedOn: savedOn) }

    // Retract 5,900 unrelated stories plus the last 100 saved stories.
    var retractedIDs = (10_000..<(10_000 + retractionCount - 100)).map(syntheticUUID)
    retractedIDs.append(contentsOf: ((savedCount - 99)...savedCount).map(syntheticUUID))

    // Include 6 live stories, updating the first 3 saved stories.
    let liveObjects = (0..<6).map { index in
      let id = index < 3 ? syntheticUUID(index + 1) : syntheticUUID(50_000 + index)
      return storyObject(
        from: template, id: id, headline: "Updated story \(index).",
        updatedAt: "2026-12-24T10:00:00Z")
    }
    let edition = try makeEdition(stories: liveObjects, retractedIDs: retractedIDs)

    var state = ReaderState()
    state.saved = initialSaved
    var machine = ReaderStateMachine(trustedKeys: [:], state: state)

    let clock = ContinuousClock()
    let indexedIngestDuration = try clock.measure {
      try machine.ingest(edition)
    }
    var legacySaved: [SavedStory] = []
    let legacyIngestDuration = clock.measure {
      legacySaved = initialSaved.map { $0.refreshed(by: edition) }
    }

    XCTAssertEqual(machine.state.saved, legacySaved)
    XCTAssertLessThan(
      indexedIngestDuration, legacyIngestDuration,
      "Indexed ingest (\(indexedIngestDuration)) should beat linear scan (\(legacyIngestDuration))")

    let before = (0..<2_000).map(syntheticUUID)
    let after = Array(before.dropFirst())
    let deck = EditionDeck(storyCount: before.count, index: 0)

    var followed = deck
    let indexedFollowDuration = clock.measure {
      followed = deck.follow(from: before, to: after)
    }
    var legacySubset = false
    let legacyFollowDuration = clock.measure {
      legacySubset = after.allSatisfy(before.contains)
    }

    XCTAssertEqual(followed, EditionDeck(storyCount: after.count, index: 0))
    XCTAssertTrue(legacySubset)
    XCTAssertLessThan(
      indexedFollowDuration, legacyFollowDuration,
      "Indexed deck follow (\(indexedFollowDuration)) should beat quadratic scan (\(legacyFollowDuration))")
  }

  private func syntheticUUID(_ number: Int) -> String {
    "00000000-0000-4000-8000-" + String(format: "%012d", number)
  }

  private func templateStoryObject() throws -> [String: Any] {
    let story = try XCTUnwrap(samples.edition().stories.first)
    let data = try JSONEncoder().encode(story)
    return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
  }

  private func storyObject(
    from template: [String: Any],
    id: String,
    headline: String? = nil,
    updatedAt: String? = nil,
    correctionNote: String? = nil
  ) -> [String: Any] {
    var object = template
    object["id"] = id
    if let headline { object["headline"] = headline }
    if let updatedAt { object["updated_at"] = updatedAt }
    if let correctionNote { object["correction_note"] = correctionNote }
    return object
  }

  private func makeStory(
    from template: [String: Any],
    id: String,
    headline: String? = nil,
    updatedAt: String? = nil,
    correctionNote: String? = nil
  ) throws -> ChairsideStory {
    let object = storyObject(
      from: template, id: id, headline: headline, updatedAt: updatedAt,
      correctionNote: correctionNote)
    let data = try JSONSerialization.data(withJSONObject: object)
    return try JSONDecoder().decode(ChairsideStory.self, from: data)
  }

  func testUndoRemoveInSavedModeRestoresOnlyStoryFromNoticePageAndLastStoryFromRestingPage()
    async throws
  {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    let first = model.stories[0]
    let second = model.stories[1]

    // Removing the only saved story in Saved mode transitions to NoticePage and keeps lastRemoved.
    model.toggleSave(first.id)
    model.updateQuestion(first.id, "Could this apply to my stage?")
    model.showSavedOnly()
    XCTAssertEqual(model.page, .story(first.id))

    model.toggleSave(first.id)
    XCTAssertEqual(model.page, .notice)
    XCTAssertEqual(model.emptyNotice, .nothingSaved)
    XCTAssertEqual(model.lastRemoved?.saved.id, first.id)

    model.undoRemove()
    XCTAssertNil(model.lastRemoved)
    XCTAssertEqual(model.page, .story(first.id))
    XCTAssertEqual(model.deck.index, 0)
    XCTAssertEqual(model.question(for: first.id), "Could this apply to my stage?")

    // Removing the last saved story in a two-story Saved list transitions to RestingPage,
    // and undoRemove returns directly to that second story rather than index 0.
    // Saving `second` prepends it before `first`, so `first` is now at index 1.
    model.showEverything()
    model.toggleSave(second.id)
    model.showSavedOnly()
    model.turnOn()
    XCTAssertEqual(model.page, .story(first.id))
    XCTAssertEqual(model.deck.index, 1)

    model.toggleSave(first.id)
    XCTAssertEqual(model.page, .end)
    XCTAssertTrue(model.deck.isAtEnd)
    XCTAssertEqual(model.lastRemoved?.saved.id, first.id)

    model.undoRemove()
    XCTAssertNil(model.lastRemoved)
    XCTAssertEqual(model.page, .story(first.id))
    XCTAssertEqual(model.deck.index, 1)
    XCTAssertEqual(model.question(for: first.id), "Could this apply to my stage?")
  }

  func testClearLastRemovedRespectsRemovalOrigin() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    let first = model.stories[0]
    let second = model.stories[1]

    // Story-page removal survives closing Visit prep.
    model.toggleSave(first.id, origin: .story)
    model.toggleSave(first.id, origin: .story)
    XCTAssertEqual(model.lastRemoved?.origin, .story)
    model.clearLastRemoved(origin: .visitPrep)
    XCTAssertEqual(model.lastRemoved?.saved.id, first.id)
    XCTAssertEqual(model.lastRemoved?.origin, .story)

    // Visit-prep removal is cleared when Visit prep closes.
    model.toggleSave(second.id, origin: .visitPrep)
    model.toggleSave(second.id, origin: .visitPrep)
    XCTAssertEqual(model.lastRemoved?.origin, .visitPrep)
    model.clearLastRemoved(origin: .visitPrep)
    XCTAssertNil(model.lastRemoved)

    // Unscoped clearLastRemoved clears any origin.
    model.toggleSave(first.id, origin: .story)
    model.toggleSave(first.id, origin: .story)
    XCTAssertEqual(model.lastRemoved?.origin, .story)
    model.clearLastRemoved()
    XCTAssertNil(model.lastRemoved)
  }

  func testRemovalConfirmationFocusTransitionsAndCopy() {
    XCTAssertEqual(
      VisitPrepFocus.onRequestConfirmation(for: "story-1"),
      .keepSaved("story-1"))
    XCTAssertEqual(
      VisitPrepFocus.onCancelConfirmation(for: "story-1"),
      .remove("story-1"))
    XCTAssertEqual(
      VisitPrepFocus.afterRemoval(of: "story-1", at: 0, from: ["story-1", "story-2"]),
      .story("story-2"))
    XCTAssertEqual(
      VisitPrepFocus.afterRemoval(of: "story-1", at: 0, from: ["story-1"]),
      .empty)

    XCTAssertEqual(StoryActionFocus.onRequestConfirmation(), .keepSaved)
    XCTAssertEqual(StoryActionFocus.onCancelConfirmation(), .save)

    let headline = "Targeted therapy extends survival"
    XCTAssertEqual(
      UndoRemovalBar.noticeText(for: headline),
      ChairsideCopy.visitRemoved(headline: headline))

    let announcement = StoryView.removalAnnouncement(headline: headline)
    XCTAssertEqual(announcement.string, ChairsideCopy.visitRemoved(headline: headline))
    let queued =
      announcement.attribute(.accessibilitySpeechQueueAnnouncement, at: 0, effectiveRange: nil)
      as? Bool
    XCTAssertEqual(queued, true)
  }

  private func makeEdition(
    editionDate: String = "2026-12-24",
    publishedAt: String = "2026-12-24T12:00:00Z",
    stories: [[String: Any]],
    retractedIDs: [String] = []
  ) throws -> ChairsideEdition {
    let object: [String: Any] = [
      "format": "chairside.edition",
      "version": 1,
      "edition_date": editionDate,
      "published_at": publishedAt,
      "stories": stories,
      "retracted_ids": retractedIDs,
    ]
    let data = try JSONSerialization.data(withJSONObject: object)
    return try JSONDecoder().decode(ChairsideEdition.self, from: data)
  }
}

/// A `UserDefaults` subclass that counts writes per key.
private final class CountingDefaults: UserDefaults, @unchecked Sendable {
  private let lock = NSLock()
  private var counts: [String: Int] = [:]

  override func set(_ value: Any?, forKey defaultName: String) {
    lock.withLock {
      counts[defaultName, default: 0] += 1
    }
    super.set(value, forKey: defaultName)
  }

  func writes(forKey key: String) -> Int {
    lock.withLock { counts[key, default: 0] }
  }

  func resetCounts() {
    lock.withLock { counts.removeAll() }
  }
}

/// Thread-safe counter for `withObservationTracking` callbacks in tests.
private final class LockedCounter: @unchecked Sendable {
  private let lock = NSLock()
  private var count = 0

  var value: Int {
    lock.lock()
    defer { lock.unlock() }
    return count
  }

  func increment() {
    lock.lock()
    count += 1
    lock.unlock()
  }
}
