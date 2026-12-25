import Foundation
import UIKit
import XCTest

@testable import Chairside

/// Verifies coalesced, deduplicated, and deferred VoiceOver notice announcements.
@MainActor
final class NoticeAnnouncementPlannerTests: XCTestCase {
  private func requireSendable<T: Sendable>(_: T.Type) {}

  func testPlannerTypesAreSendable() {
    requireSendable(NoticeSnapshot.self)
    requireSendable(NoticeAnnouncementPlanner.self)
  }

  func testUnchangedNoticeDoesNotReannounceAcrossPageTurns() {
    var planner = NoticeAnnouncementPlanner()
    let snapshot = NoticeSnapshot(edition: .offlineCached)

    XCTAssertEqual(
      planner.update(snapshot, canAnnounce: true),
      ReaderNotice.offlineCached.text
    )

    // Turning pages keeps the same active notice snapshot while FocusHandoff runs.
    XCTAssertNil(planner.update(snapshot, canAnnounce: false))
    XCTAssertNil(planner.update(snapshot, canAnnounce: true))
    XCTAssertNil(planner.update(snapshot, canAnnounce: false))
    XCTAssertNil(planner.update(snapshot, canAnnounce: true))
  }

  func testSimultaneousNoticesCoalesceInPriorityOrder() {
    var planner = NoticeAnnouncementPlanner()
    let snapshot = NoticeSnapshot(
      retractedSaved: .retractedSaved,
      edition: .offlineCached,
      empty: .latestIsEmpty
    )

    XCTAssertEqual(
      planner.update(snapshot, canAnnounce: true),
      "\(ReaderNotice.retractedSaved.text) \(ReaderNotice.offlineCached.text) \(ReaderNotice.latestIsEmpty.text)"
    )
  }

  func testOnlyNewlyChangedNoticeAnnouncesWhenAnotherNoticeRemainsActive() {
    var planner = NoticeAnnouncementPlanner()

    XCTAssertEqual(
      planner.update(NoticeSnapshot(retractedSaved: .retractedSaved), canAnnounce: true),
      ReaderNotice.retractedSaved.text
    )
    XCTAssertEqual(
      planner.update(
        NoticeSnapshot(retractedSaved: .retractedSaved, edition: .offlineCached),
        canAnnounce: true
      ),
      ReaderNotice.offlineCached.text
    )
  }

  func testClearedNoticeAnnouncesAgainWhenItReappears() {
    var planner = NoticeAnnouncementPlanner()

    XCTAssertEqual(
      planner.update(NoticeSnapshot(edition: .offlineCached), canAnnounce: true),
      ReaderNotice.offlineCached.text
    )
    XCTAssertNil(planner.update(.none, canAnnounce: true))
    XCTAssertEqual(
      planner.update(NoticeSnapshot(edition: .offlineCached), canAnnounce: true),
      ReaderNotice.offlineCached.text
    )
  }

  func testManualRetryAnnouncesCheckingAndResultingStatusChange() {
    var planner = NoticeAnnouncementPlanner()

    XCTAssertEqual(
      planner.update(NoticeSnapshot(edition: .offlineCached), canAnnounce: true),
      ReaderNotice.offlineCached.text
    )
    XCTAssertEqual(
      planner.update(NoticeSnapshot(edition: .checking), canAnnounce: true),
      ReaderNotice.checking.text
    )
    XCTAssertEqual(
      planner.update(NoticeSnapshot(edition: .offlineCached), canAnnounce: true),
      ReaderNotice.offlineCached.text
    )
  }

  func testDeferredNoticesBufferCoalesceAndFlushWhenFocusAndSheetsSettle() {
    var planner = NoticeAnnouncementPlanner()

    // Notices arriving while a sheet is open or focus handoff is running wait.
    XCTAssertNil(
      planner.update(NoticeSnapshot(edition: .checking), canAnnounce: false)
    )
    XCTAssertNil(
      planner.update(
        NoticeSnapshot(retractedSaved: .retractedSaved, edition: .offlineCached),
        canAnnounce: false
      )
    )

    // Flushing emits one combined announcement in priority order and clears the queue.
    XCTAssertEqual(
      planner.update(
        NoticeSnapshot(retractedSaved: .retractedSaved, edition: .offlineCached),
        canAnnounce: true
      ),
      "\(ReaderNotice.retractedSaved.text) \(ReaderNotice.offlineCached.text)"
    )
    XCTAssertNil(
      planner.update(
        NoticeSnapshot(retractedSaved: .retractedSaved, edition: .offlineCached),
        canAnnounce: true
      )
    )
  }

  func testDeferredNoticeThatClearsBeforeFlushDoesNotAnnounce() {
    var planner = NoticeAnnouncementPlanner()

    XCTAssertNil(
      planner.update(NoticeSnapshot(empty: .filterEmpty), canAnnounce: false)
    )
    XCTAssertNil(planner.update(.none, canAnnounce: false))
    XCTAssertNil(planner.update(.none, canAnnounce: true))
  }

  func testLoadingNoticeGetsPeriodWhenCombinedWithLaterNotice() {
    var planner = NoticeAnnouncementPlanner()
    let snapshot = NoticeSnapshot(edition: .loading, empty: .nothingSaved)

    XCTAssertEqual(
      planner.update(snapshot, canAnnounce: true),
      "\(ReaderNotice.loading.text). \(ReaderNotice.nothingSaved.text)"
    )
  }

  func testQueuedAnnouncementSetsAccessibilitySpeechQueueAttribute() {
    let attributed = EditionScreen.queuedAnnouncement(ReaderNotice.offlineCached.text)
    XCTAssertEqual(attributed.string, ReaderNotice.offlineCached.text)
    let queued = attributed.attribute(
      .accessibilitySpeechQueueAnnouncement,
      at: 0,
      effectiveRange: nil
    ) as? Bool
    XCTAssertEqual(queued, true)
  }

  func testReaderModelPageTurnsDoNotReannounceActiveEditionNotice() async throws {
    let samples = SampleEditions()
    let device = try TestDevice(for: self)
    await device.server.serve(try samples.first())
    let model = await device.launch()
    await device.server.serve(nil)
    await model.refresh()
    XCTAssertEqual(model.editionNotice, .offlineCached)

    var planner = NoticeAnnouncementPlanner()
    let initial = NoticeSnapshot(
      retractedSaved: model.retractedSavedNotice,
      edition: model.editionNotice,
      empty: model.emptyNotice
    )
    XCTAssertEqual(
      planner.update(initial, canAnnounce: true),
      ReaderNotice.offlineCached.text
    )

    // Turn through every story page to the resting page and back to the top.
    while !model.deck.isAtEnd {
      model.turnOn()
      let snapshot = NoticeSnapshot(
        retractedSaved: model.retractedSavedNotice,
        edition: model.editionNotice,
        empty: model.emptyNotice
      )
      XCTAssertNil(planner.update(snapshot, canAnnounce: false))
      XCTAssertNil(planner.update(snapshot, canAnnounce: true))
    }
    XCTAssertEqual(model.page, .end)

    model.turnToTop()
    let topSnapshot = NoticeSnapshot(
      retractedSaved: model.retractedSavedNotice,
      edition: model.editionNotice,
      empty: model.emptyNotice
    )
    XCTAssertNil(planner.update(topSnapshot, canAnnounce: false))
    XCTAssertNil(planner.update(topSnapshot, canAnnounce: true))
  }
}
