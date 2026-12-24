import SwiftUI
import XCTest

@testable import Chairside

/// The room that a page or a sheet has, and when a keyboard takes a part of it.
///
/// The sizes of the page, of the sheet on an iPad, and of the buttons of a window
/// were measured on simulators with iOS 26.5.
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

  /// iPadOS 26 draws the buttons of a small window over its upper left corner,
  /// 21 to 43 points below its edge.
  func testWordsStartBelowTheButtonsOfAWindow() {
    for width in [375.0, 516, 768] {
      let room = Room(
        size: CGSize(width: width, height: 955), insets: insets(top: 10, bottom: 10),
        windowButtons: windowButtons, openSize: nil, hasKeyboard: false)
      XCTAssertEqual(room.top, 53, "\(width)")
      XCTAssertEqual(room.height, 975, "\(width)")
    }
  }

  /// Under the clock the same buttons sit lower, 43 to 65 points below the edge.
  func testAWindowAtTheTopOfTheScreenHasItsButtonsFurtherDown() {
    let room = Room(
      size: CGSize(width: 375, height: 457), insets: insets(top: 32, bottom: 10),
      windowButtons: windowButtons, openSize: nil, hasKeyboard: false)
    XCTAssertEqual(room.top, 75)
    XCTAssertEqual(room.height, 499)
  }

  func testWordsBesideTheButtonsOfAWindowStayWhereTheyAre() {
    let room = Room(
      size: CGSize(width: 882, height: 1259), insets: insets(top: 32, bottom: 10),
      windowButtons: windowButtons, openSize: nil, hasKeyboard: false)
    XCTAssertEqual(room.top, 32)
  }

  private let windowButtons = CGSize(width: 66, height: 43)

  private func insets(top: Double, bottom: Double) -> EdgeInsets {
    EdgeInsets(top: top, leading: 0, bottom: bottom, trailing: 0)
  }
}
