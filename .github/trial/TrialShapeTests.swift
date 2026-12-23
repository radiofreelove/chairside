import SwiftUI
import UIKit
import XCTest

@testable import Chairside

/// TRIAL: finds the way to describe a switch and a fold that gives VoiceOver an
/// element as large as the button itself. This file leaves again.
@MainActor
final class TrialShapeTests: XCTestCase {
  func testShapes() async throws {
    try describeViews(true)
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let window = UIWindow(windowScene: try XCTUnwrap(scenes.first))
    window.rootViewController = UIHostingController(rootView: Shapes())
    window.makeKeyAndVisible()
    try await Task.sleep(for: .seconds(2))
    for stop in stops(in: window) {
      let frame = stop.accessibilityFrame
      print(
        "TRIAL shape \(stop.accessibilityLabel ?? "-") | \(frame) "
          + "| traits \(stop.accessibilityTraits.rawValue) | value \(stop.accessibilityValue ?? "-") "
          + "| hint \(stop.accessibilityHint ?? "-") | point \(stop.accessibilityActivationPoint)")
    }
    window.isHidden = true
    try describeViews(false)
  }

  private func stops(in object: NSObject) -> [NSObject] {
    if object.isAccessibilityElement { return [object] }
    var parts: [Any] = (object as? UIView)?.subviews ?? []
    if let elements = object.accessibilityElements { parts = elements }
    return parts.compactMap { $0 as? NSObject }.flatMap { stops(in: $0) }
  }

  private func describeViews(_ describes: Bool) throws {
    let library = try XCTUnwrap(dlopen("/usr/lib/libAccessibility.dylib", RTLD_NOW))
    let symbol = try XCTUnwrap(dlsym(library, "_AXSSetAutomationEnabled"))
    typealias Switch = @convention(c) (Int32) -> Void
    unsafeBitCast(symbol, to: Switch.self)(describes ? 1 : 0)
  }
}

private struct Shapes: View {
  @State private var isOn = true

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        // Folds.
        face("fold 1 as it is").accessibilityRepresentation { fold(Text("fold 1 as it is")) }
        face("fold 2 tall label").accessibilityRepresentation {
          fold(
            Text("fold 2 tall label")
              .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading))
        }
        face("fold 3 tall label with a shape").accessibilityRepresentation {
          fold(
            Text("fold 3 tall label with a shape")
              .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
              .contentShape(.accessibility, Rectangle()))
        }
        face("fold 4 shape around the representation").accessibilityRepresentation {
          fold(Text("fold 4 shape around the representation"))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.accessibility, Rectangle())
        }
        face("fold 5 shape outside")
          .accessibilityRepresentation { fold(Text("fold 5 shape outside")) }
          .contentShape(.accessibility, Rectangle())
        face("fold 6 combined").accessibilityRepresentation {
          fold(
            Color.clear.frame(maxWidth: .infinity, minHeight: 52)
              .overlay { Text("fold 6 combined") })
        }
        // Switches.
        face("switch 1 as it is").accessibilityRepresentation { toggle(Text("switch 1 as it is")) }
        face("switch 2 tall label").accessibilityRepresentation {
          toggle(
            Text("switch 2 tall label")
              .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading))
        }
        face("switch 3 shape around the representation").accessibilityRepresentation {
          toggle(Text("switch 3 shape around the representation"))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.accessibility, Rectangle())
        }
        face("switch 4 shape outside")
          .accessibilityRepresentation { toggle(Text("switch 4 shape outside")) }
          .contentShape(.accessibility, Rectangle())
        face("switch 5 traits").accessibilityAddTraits(.isToggle)
          .accessibilityValue(isOn ? "1" : "0")
        face("switch 6 button style").accessibilityRepresentation {
          Toggle(isOn: $isOn) {
            Text("switch 6 button style").frame(maxWidth: .infinity, minHeight: 52)
          }
          .toggleStyle(.button)
        }
        // A narrow one, as in a row of actions.
        HStack(spacing: 8) {
          narrow("Save").accessibilityRepresentation { toggle(Text("Save")) }
          narrow("Nod").accessibilityRepresentation {
            toggle(Text("Nod").frame(maxWidth: .infinity, minHeight: 52, alignment: .leading))
          }
        }
      }
      .padding(20)
    }
  }

  private func face(_ label: String) -> some View {
    Button {
      isOn.toggle()
    } label: {
      Text(label).frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).border(.gray)
    }
    .buttonStyle(.plain)
  }

  private func narrow(_ label: String) -> some View {
    Button {
      isOn.toggle()
    } label: {
      Text(label).padding(.horizontal, 20).frame(minHeight: 52).border(.gray)
    }
    .buttonStyle(.plain)
  }

  private func fold(_ label: some View) -> some View {
    DisclosureGroup(isExpanded: $isOn) {
      EmptyView()
    } label: {
      label
    }
    .disclosureGroupStyle(.automatic)
  }

  private func toggle(_ label: some View) -> some View {
    Toggle(isOn: $isOn) { label }
  }
}
