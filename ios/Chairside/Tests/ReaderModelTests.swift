import Foundation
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
    let firstStore = LocalStore(defaults: defaults)
    let first = ReaderModel(
      fetcher: fetcher, store: firstStore, voice: voice, now: { now })
    await first.open()
    await first.refresh()
    await firstStore.waitForPendingWrite()
    XCTAssertEqual(first.stories.count, 6)
    XCTAssertEqual(defaults.writes(forKey: "chairside.state.v1"), 1)

    defaults.resetCounts()
    let nextStore = LocalStore(defaults: defaults)
    let next = ReaderModel(
      fetcher: fetcher, store: nextStore, voice: voice, now: { now })
    await next.open()
    await nextStore.waitForPendingWrite()
    XCTAssertEqual(next.stories.count, 6)
    XCTAssertEqual(
      defaults.writes(forKey: "chairside.state.v1"), 0,
      "Unchanged cold start must not rewrite UserDefaults")

    // Reader edits persist off the main actor without synchronous defaults writes.
    next.toggleNod(next.stories[0].id)
    XCTAssertEqual(
      defaults.writes(forKey: "chairside.state.v1"), 0,
      "Interactive edits must not write synchronously on the main actor")
    await nextStore.waitForPendingWrite()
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
      ("the reader stops it", { model.toggleListening(to: story) }),
      ("a page turns", { model.turnOn() }),
      ("the edition starts again", { model.turnToTop() }),
      ("the filter changes", { model.showSavedOnly() }),
      ("the filter opens", { model.showEverything() }),
      ("the app leaves the screen", { model.leave() }),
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
    let visitPrepChanges = LockedCounter()

    withObservationTracking {
      _ = model.comfort
      _ = model.stories
      _ = model.page
      _ = model.editionDate
      _ = model.editionNotice
      _ = model.emptyNotice
      _ = model.retractedSavedNotice
      _ = model.hasRetractedSaved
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

    withObservationTracking {
      _ = model.visitPrep
    } onChange: {
      visitPrepChanges.increment()
    }

    var typed = ""
    for step in 1...50 {
      typed.append(step.isMultiple(of: 10) ? " " : "q")
      model.updateQuestion(first.id, typed)
    }

    XCTAssertEqual(unrelatedChanges.value, 0)
    XCTAssertGreaterThan(questionChanges.value, 0)
    XCTAssertGreaterThan(visitPrepChanges.value, 0)
    XCTAssertEqual(model.question(for: first.id), typed)
    XCTAssertTrue(model.visitPrep.plainText.contains(typed))
  }

  func testLeavingAndTurningPagesFlushPendingNoteEditsSynchronously() async throws {
    let defaults = try temporaryDefaults()
    let cache = try temporaryCache()
    let server = FakeServer()
    await server.serve(try samples.first())
    let now = try samples.now()
    let store = LocalStore(defaults: defaults, writeDelay: .seconds(10))
    let model = ReaderModel(
      fetcher: EditionFetcher(
        trustedKeys: try samples.trustedKeys(), cache: cache,
        download: { [server] in try await server.answer() }),
      store: store,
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
    XCTAssertEqual(
      LocalStore(defaults: defaults).state.savedStory(story.id)?.question,
      "Ask at Tuesday's visit?",
      "Turning pages must not block the main actor with synchronous writes")
    await store.waitForPendingWrite()

    let afterTurn = LocalStore(defaults: defaults).state
    XCTAssertEqual(afterTurn.savedStory(story.id)?.question, "Updated before turning page.")

    // Turning back at the first story keeps openStoryID unchanged and flushes asynchronously.
    model.turnToTop()
    await store.waitForPendingWrite()
    model.updateQuestion(story.id, "Updated before no-op turn.")
    model.turnBack()
    XCTAssertEqual(
      LocalStore(defaults: defaults).state.savedStory(story.id)?.question,
      "Updated before turning page.",
      "flushAsync must not write synchronously on the main actor")
    await store.waitForPendingWrite()

    let afterFlushAsync = LocalStore(defaults: defaults).state
    XCTAssertEqual(afterFlushAsync.savedStory(story.id)?.question, "Updated before no-op turn.")
  }

  func testToggleNodUpdateComfortAndFilterSkipSavedStorySummaries() async throws {
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    let first = model.stories[0]
    let second = model.stories[1]
    model.toggleSave(first.id)
    model.updateQuestion(first.id, "Does this apply to stage II?")
    model.toggleSave(second.id)

    let savedSliceChanges = LockedCounter()
    let nodChanges = LockedCounter()
    let comfortChanges = LockedCounter()

    withObservationTracking {
      _ = model.savedStories
      _ = model.isSaved(first.id)
      _ = model.isRetracted(first.id)
      _ = model.question(for: first.id)
      _ = model.visitPrep
    } onChange: {
      savedSliceChanges.increment()
    }

    withObservationTracking {
      _ = model.hasNod(first.id)
    } onChange: {
      nodChanges.increment()
    }

    withObservationTracking {
      _ = model.comfort
    } onChange: {
      comfortChanges.increment()
    }

    model.toggleNod(first.id)
    model.updateComfort(look: .evening, textSize: .larger, thumbSide: .left)
    model.toggleTopic(second.cancerTag)
    model.showEverything()

    XCTAssertEqual(
      savedSliceChanges.value, 0,
      "Nod, comfort, and filter mutations must not invalidate saved-story slices")
    XCTAssertGreaterThan(nodChanges.value, 0)
    XCTAssertGreaterThan(comfortChanges.value, 0)
    XCTAssertTrue(model.hasNod(first.id))
    XCTAssertEqual(model.comfort.look, .evening)
    XCTAssertEqual(model.comfort.textSize, .larger)
    XCTAssertEqual(model.comfort.thumbSide, .left)
  }

  func testInteractiveMutationsWithManySavedStoriesStayOffMainActorAndSkipSavedSync() async throws {
    let name = "chairside.test.\(UUID().uuidString)"
    addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: name) }
    let defaults = try XCTUnwrap(CountingDefaults(suiteName: name))
    let cache = try temporaryCache()
    let server = FakeServer()
    let now = try samples.now()
    let fetcher = EditionFetcher(
      trustedKeys: try samples.trustedKeys(), cache: cache,
      download: { try await server.answer() })

    let template = try XCTUnwrap(samples.edition().stories.first)
    let templateData = try JSONEncoder().encode(template)
    let raw = try XCTUnwrap(try JSONSerialization.jsonObject(with: templateData) as? [String: Any])
    let day = try XCTUnwrap(ChairsideDate("2027-01-15"))
    var seeded = ReaderState()
    seeded.saved.reserveCapacity(500)
    for _ in 0..<500 {
      var copy = raw
      copy["id"] = UUID().uuidString.lowercased()
      let data = try JSONSerialization.data(withJSONObject: copy)
      let story = try JSONDecoder().decode(ChairsideStory.self, from: data)
      seeded.saved.append(SavedStory(story: story, savedOn: day))
    }

    let seedStore = LocalStore(defaults: defaults)
    seedStore.state = seeded

    await server.serve(try samples.first())
    let store = LocalStore(defaults: defaults)
    let model = ReaderModel(fetcher: fetcher, store: store, voice: RecordingVoice(), now: { now })
    await model.open()
    await model.refresh()
    await store.waitForPendingWrite()
    XCTAssertEqual(model.savedStories.count, 500)

    defaults.resetCounts()
    let savedChanges = LockedCounter()
    withObservationTracking {
      _ = model.savedStories
    } onChange: {
      savedChanges.increment()
    }

    let storyID = model.stories[0].id
    for step in 0..<25 {
      model.toggleNod(storyID)
      model.updateComfort(look: step.isMultiple(of: 2) ? .evening : .daylight)
      model.turnOn()
      model.turnBack()
    }

    XCTAssertEqual(
      defaults.writes(forKey: "chairside.state.v1"), 0,
      "Taps and page turns must not encode 500 saved stories synchronously on @MainActor")
    XCTAssertEqual(
      savedChanges.value, 0,
      "Taps and page turns must not invalidate savedStories")

    await store.waitForPendingWrite()
    let persisted = LocalStore(defaults: defaults).state
    XCTAssertEqual(persisted.saved.count, 500)
    XCTAssertEqual(persisted.comfort.look, .evening)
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

    await device.server.serve(try samples.second())
    await model.refresh()

    XCTAssertEqual(model.retractedSavedNotice, .retractedSaved)
    XCTAssertTrue(model.hasRetractedSaved)
    XCTAssertFalse(model.visitPrep.isEmpty)
    XCTAssertFalse(model.visitPrep.plainText.contains(first.headline))
    XCTAssertFalse(model.visitPrep.printHTML.contains(first.headline))
    XCTAssertTrue(model.visitPrep.plainText.contains("1. \(second.headline)"))
    XCTAssertTrue(model.visitPrep.printHTML.contains("<h3>1. \(second.headline)</h3>"))

    // Removing the only active story leaves only the retracted one, so export is empty.
    model.toggleSave(second.id)
    XCTAssertTrue(model.visitPrep.isEmpty)

    // Removing the retracted story clears the notice.
    model.toggleSave(first.id)
    XCTAssertNil(model.retractedSavedNotice)
    XCTAssertFalse(model.hasRetractedSaved)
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
