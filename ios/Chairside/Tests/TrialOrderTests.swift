import SwiftUI
import UIKit
import XCTest

@testable import Chairside

/// TRIAL: prints the order in which assistive technology meets a page, for the
/// app as it is and for other ways to build it. This file leaves again.
@MainActor
final class TrialOrderTests: XCTestCase {
  func testPrintTheOrder() async throws {
    print("ORDER VoiceOver runs: \(UIAccessibility.isVoiceOverRunning)")
    let device = try TestDevice(for: self)
    await device.server.serve(try SampleEditions().first())
    let model = await device.launch()
    try await show("The app", ReaderWindow(model: model))
    try await show("A today", Today())
    try await show("B words with priority", WordsWithPriority())
    try await show("C inset", Inset())
    try await show("D sticky", Sticky())
    try await show("E overlay", Overlaid())
    try await show("F two containers", TwoContainers())
  }

  private func show(_ name: String, _ view: some View) async throws {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let window = UIWindow(windowScene: try XCTUnwrap(scenes.first))
    window.rootViewController = UIHostingController(rootView: view)
    window.makeKeyAndVisible()
    try await Task.sleep(for: .seconds(2))
    print("ORDER ===== \(name)")
    print("ORDER --- for assistive technology")
    describe(window, depth: 0) { $0.accessibilityElements }
    print("ORDER --- for tests")
    describe(window, depth: 0) { $0.automationElements }
    window.isHidden = true
  }

  private func describe(
    _ object: NSObject, depth: Int, children: (NSObject) -> [Any]?
  ) {
    guard depth < 40 else { return }
    let inside = children(object)
    let count = inside.map { String($0.count) } ?? "none"
    let label = object.accessibilityLabel ?? ""
    let kind = String(describing: type(of: object)).prefix(36)
    let mark = object.isAccessibilityElement ? "ELEMENT" : "-"
    let indent = String(repeating: " ", count: depth)
    print("ORDER \(indent)\(mark) \"\(label)\" \(object.accessibilityFrame) holds \(count) \(kind)")
    if let inside {
      for case let child as NSObject in inside {
        describe(child, depth: depth + 1, children: children)
      }
    } else if let view = object as? UIView {
      for child in view.subviews { describe(child, depth: depth + 1, children: children) }
    }
  }
}

private struct Header: View {
  var body: some View {
    VStack {
      Text(verbatim: "Header 1")
      Text(verbatim: "Header 2")
    }
    .frame(maxWidth: .infinity)
    .background(.yellow)
  }
}

private struct Lines: View {
  var body: some View {
    ForEach(1..<30) { Text(verbatim: "Line \($0)").padding() }
  }
}

private struct Today: View {
  var body: some View {
    ZStack(alignment: .top) {
      Color.gray
      Group {
        Header().accessibilityElement(children: .contain).accessibilitySortPriority(1)
      }
      .zIndex(1)
      ScrollView {
        VStack {
          Color.clear.frame(height: 80)
          Lines()
        }
      }
    }
    .accessibilityElement(children: .contain)
  }
}

private struct WordsWithPriority: View {
  var body: some View {
    ZStack(alignment: .top) {
      ScrollView {
        VStack {
          Color.clear.frame(height: 80)
          Lines()
        }
      }
      VStack {
        Text(verbatim: "Header 1").accessibilitySortPriority(3)
        Text(verbatim: "Header 2").accessibilitySortPriority(2)
      }
      .background(.yellow)
    }
    .accessibilityElement(children: .contain)
  }
}

private struct Inset: View {
  var body: some View {
    ScrollView { VStack { Lines() } }
      .safeAreaInset(edge: .top) { Header() }
  }
}

private struct Sticky: View {
  var body: some View {
    ScrollView {
      VStack {
        Header()
          .visualEffect { content, proxy in
            content.offset(y: -proxy.frame(in: .scrollView).minY)
          }
          .zIndex(1)
        Lines()
      }
    }
  }
}

private struct Overlaid: View {
  var body: some View {
    ScrollView { VStack { Lines() } }
      .overlay(alignment: .top) { Header().accessibilitySortPriority(1) }
  }
}

private struct TwoContainers: View {
  var body: some View {
    ZStack(alignment: .top) {
      Header().accessibilityElement(children: .contain).accessibilitySortPriority(2).zIndex(1)
      ScrollView { VStack { Lines() } }
        .accessibilityElement(children: .contain).accessibilitySortPriority(1)
    }
    .accessibilityElement(children: .contain)
  }
}
