import SwiftUI
import UIKit
import XCTest

@testable import Chairside

/// TRIAL: tells what VoiceOver learns about the study notes. This file leaves
/// again.
@MainActor
final class TrialFoldTests: XCTestCase {
  private var window: UIWindow?

  override func setUp() async throws { try describeViews(true) }

  override func tearDown() async throws {
    window?.isHidden = true
    window = nil
    try describeViews(false)
  }

  func testWhatTheStudyNotesSay() async throws {
    for textSize in [UIContentSizeCategory.large, .accessibilityExtraExtraExtraLarge] {
      let device = try TestDevice(for: self)
      await device.server.serve(try SampleEditions().first())
      let model = await device.launch()
      if textSize != .large { model.updateComfort(textSize: .largest) }
      try show(ReaderWindow(model: model), textSize: textSize)
      try await Task.sleep(for: .seconds(4))
      try tell("folded, \(textSize.rawValue)")
      let notes = try XCTUnwrap(try fold())
      print("TRIAL fold pressed: \(notes.accessibilityActivate())")
      try await Task.sleep(for: .seconds(4))
      print("TRIAL fold is open in the model: \(model[hasOpenNotes: model.stories[0].id])")
      try tell("open, \(textSize.rawValue)")
      let again = try XCTUnwrap(try fold())
      print("TRIAL fold pressed again: \(again.accessibilityActivate())")
      try await Task.sleep(for: .seconds(4))
      try tell("folded again, \(textSize.rawValue)")
    }
  }

  private func fold() throws -> NSObject? {
    stops(in: try XCTUnwrap(window)).first {
      $0.accessibilityLabel == ChairsideCopy.layerTwoToggle
    }
  }

  private func tell(_ moment: String) throws {
    for stop in stops(in: try XCTUnwrap(window))
    where [ChairsideCopy.layerTwoToggle, ChairsideCopy.saveOff].contains(stop.accessibilityLabel) {
      var status = "needs iOS 18"
      if #available(iOS 18.0, *) { status = "\(stop.accessibilityExpandedStatus.rawValue)" }
      print(
        "TRIAL fold \(moment): \"\(stop.accessibilityLabel ?? "")\" "
          + "traits \(stop.accessibilityTraits.rawValue) status \(status) "
          + "value \(stop.accessibilityValue ?? "none") hint \(stop.accessibilityHint ?? "none") "
          + "actions \(stop.accessibilityCustomActions?.map(\.name) ?? []) "
          + "frame \(stop.accessibilityFrame)")
    }
  }

  private func show(_ view: some View, textSize: UIContentSizeCategory) throws {
    window?.isHidden = true
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let window = UIWindow(windowScene: try XCTUnwrap(scenes.first))
    window.traitOverrides.preferredContentSizeCategory = textSize
    window.rootViewController = UIHostingController(rootView: view)
    window.makeKeyAndVisible()
    self.window = window
  }

  private func stops(in object: NSObject) -> [NSObject] {
    if object.isAccessibilityElement { return [object] }
    var parts: [Any] = (object as? UIView)?.subviews ?? []
    if let elements = object.accessibilityElements { parts = elements }
    return parts.compactMap { $0 as? NSObject }.flatMap { stops(in: $0) }
  }

  private func describeViews(_ isOn: Bool) throws {
    let library = try XCTUnwrap(dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW))
    let change = try XCTUnwrap(dlsym(library, "_AXSSetAutomationEnabled"))
    unsafeBitCast(change, to: (@convention(c) (Int32) -> Void).self)(isOn ? 1 : 0)
  }
}
