import UIKit
import XCTest

/// The way through the app that shows every screen.
extension AppUnderTest {
  /// Opens one screen after the other and calls `stop` on each, with its name.
  func visitEveryScreen(stop: (String) throws -> Void) throws {
    try stop("First story")
    try visitSheet(behind: ChairsideCopy.dockAbout) { try stop("About") }
    try visitSheet(behind: ChairsideCopy.dockFilter) { try stop("Filter") }
    try visitSheet(behind: ChairsideCopy.dockComfort) { try stop("Comfort") }

    insist(on: ChairsideCopy.saveOff) { button(ChairsideCopy.saveOn).exists }
    try stop("Saved story")
    try visitSheet(behind: ChairsideCopy.dockVisitPrep) { try stop("Visit prep") }

    insist(on: ChairsideCopy.layerTwoToggle) { text(ChairsideCopy.howItWorks).exists }
    try stop("Study notes")
    try visitSheet(behind: "Median") { try stop("Glossary") }
    reveal(text(ChairsideCopy.sourceHeading))
    try stop("Source")

    for story in 2...6 {
      let place = text(ChairsideCopy.storyPosition(current: story, total: 6))
      insist(on: ChairsideCopy.dockNext) { place.exists }
    }
    try stop("Last story")
    insist(on: ChairsideCopy.dockNext) { text(ChairsideCopy.railEnd).exists }
    try stop("End")
  }

  /// Where all words on the screen are, or the buttons that hold them. Of two that
  /// say the same, the smaller one counts.
  func words() throws -> [String: CGRect] {
    var words: [String: CGRect] = [:]
    func visit(_ node: any XCUIElementSnapshot) {
      if node.elementType == .staticText || Self.controls.contains(node.elementType) {
        let frame = node.frame
        let known = words[node.label]
        if known.map({ $0.width * $0.height > frame.width * frame.height }) ?? true {
          words[node.label] = frame
        }
      }
      for child in node.children { visit(child) }
    }
    visit(try app.snapshot())
    return words
  }

  /// How far the page stands from where it was when its words were at `places`.
  /// Below zero is further up.
  func distance(from places: [String: CGRect]) throws -> Double {
    let now = try words()
    let moves = places.compactMap { label, place in now[label].map { $0.minY - place.minY } }
    // Words on the dock stay. The few on the header move by less than the others.
    let moved = moves.filter { abs($0) > 1 }.sorted()
    return moved.isEmpty ? 0 : Double(moved[moved.count / 2])
  }
}
