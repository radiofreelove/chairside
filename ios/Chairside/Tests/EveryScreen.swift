import UIKit
import XCTest

/// The way through the app that shows every screen.
extension AppUnderTest {
  /// Opens one screen after the other and calls `stop` on each, with its name.
  func visitEveryScreen(stop: (String) throws -> Void) throws {
    try stop("First story")
    try visitSheet("About", behind: ChairsideCopy.dockAbout, stop: stop)
    try visitSheet("Filter", behind: ChairsideCopy.dockFilter, stop: stop)
    try visitSheet("Comfort", behind: ChairsideCopy.dockComfort, stop: stop)

    press(ChairsideCopy.saveOff)
    expect(button(ChairsideCopy.saveOn))
    try stop("Saved story")
    try visitSheet("Visit prep", behind: ChairsideCopy.dockVisitPrep, stop: stop)

    press(ChairsideCopy.layerTwoToggle)
    try stop("Study notes")
    try visitSheet("Glossary", behind: "Median", stop: stop)
    reveal(text(ChairsideCopy.sourceHeading))
    try stop("Source")

    for story in 2...6 { turn(to: story) }
    try stop("Last story")
    press(ChairsideCopy.dockNext)
    expect(text(ChairsideCopy.railEnd))
    try stop("End")
  }

  private func visitSheet(
    _ name: String, behind label: String, stop: (String) throws -> Void
  ) throws {
    press(label)
    expect(button(ChairsideCopy.sheetClose))
    try stop(name)
    closeSheet()
  }

  /// How high all words on the screen are, or the buttons that hold them. Of two
  /// that say the same, the lower one counts.
  func heights() throws -> [String: Double] {
    var heights: [String: Double] = [:]
    func visit(_ node: any XCUIElementSnapshot) {
      if node.elementType == .staticText || Self.controls.contains(node.elementType) {
        let height = Double(node.frame.height)
        heights[node.label] = min(height, heights[node.label] ?? height)
      }
      for child in node.children { visit(child) }
    }
    visit(try app.snapshot())
    return heights
  }
}
