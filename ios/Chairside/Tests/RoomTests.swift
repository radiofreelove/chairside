import SwiftUI
import XCTest

@testable import Chairside

/// The room that a page or a sheet has, and when a keyboard takes a part of it.
///
/// The sizes of the page and of the sheet on an iPad were measured on simulators
/// with iOS 26.5.
@MainActor
final class RoomTests: XCTestCase {
  private let openPhone = CGSize(width: 402, height: 778)

  func testWithoutAKeyboardNobodyIsTyping() {
    let room = Room(
      size: openPhone, insets: insets(top: 62, bottom: 34), openSize: openPhone,
      hasKeyboard: false)
    XCTAssertFalse(room.isTyping)
    XCTAssertEqual(room.height, 874)
    XCTAssertEqual(room.bottom, 34)
  }

  func testAKeyboardTakesNothingFromTheSizeOfAPage() {
    let room = Room(
      size: CGSize(width: 402, height: 477), insets: insets(top: 62, bottom: 335),
      openSize: openPhone, hasKeyboard: true)
    XCTAssertTrue(room.isTyping)
    XCTAssertEqual(room.height, 874)
    XCTAssertEqual(room.bottom, 34)
  }

  /// SwiftUI says of a tall sheet on an iPad that something covers it, although
  /// nothing does. `Done` has to close it all the same.
  func testATallSheetOnAnIPadHasNoKeyboard() {
    let room = Room(
      size: CGSize(width: 580, height: 650), insets: EdgeInsets(),
      openSize: CGSize(width: 580, height: 668.5), hasKeyboard: false)
    XCTAssertFalse(room.isTyping)
    XCTAssertEqual(room.height, 650)
    XCTAssertEqual(room.bottom, 0)
  }

  func testWithoutAKeyboardTheStripForTheHomeGestureStaysFree() {
    let room = Room(
      size: CGSize(width: 402, height: 640), insets: insets(top: 0, bottom: 34),
      openSize: CGSize(width: 402, height: 658.5), hasKeyboard: false)
    XCTAssertEqual(room.bottom, 34)
  }

  func testAKeyboardThatCoversNothingIsNoReasonToMakeRoom() {
    let sheet = CGSize(width: 580, height: 650)
    let room = Room(size: sheet, insets: EdgeInsets(), openSize: sheet, hasKeyboard: true)
    XCTAssertFalse(room.isTyping)
  }

  /// The old size says nothing any more once the device was turned.
  func testTurningTheDeviceIsNotTyping() {
    let room = Room(
      size: CGSize(width: 750, height: 381), insets: insets(top: 0, bottom: 21),
      openSize: openPhone, hasKeyboard: true)
    XCTAssertFalse(room.isTyping)
    XCTAssertEqual(room.bottom, 21)
  }

  private func insets(top: Double, bottom: Double) -> EdgeInsets {
    EdgeInsets(top: top, leading: 0, bottom: bottom, trailing: 0)
  }
}
