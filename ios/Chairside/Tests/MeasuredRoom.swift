import UIKit

/// How large words can be in the room that they have.
///
/// Apple's audit warns that some words "may be clipped at larger sizes" and does
/// not look whether they are. This measures the room with the letters of the
/// system, which are about as wide as the letters of the app.
@MainActor
enum MeasuredRoom {
  /// How much larger the words that grow least are at the largest text size than
  /// at the standard one.
  static let growth = 1.75

  /// Letters of so many points are large enough for everybody. The words on
  /// buttons have room for them at the largest text size.
  static let large = 45.0

  /// The largest letters, in points, with which all `words` fit into `room`.
  static func points(for words: String, in room: CGSize) -> Double {
    var (fitting, tooLarge) = (1.0, 200.0)
    while tooLarge - fitting > 0.1 {
      let middle = (fitting + tooLarge) / 2
      let needed = (words as NSString).boundingRect(
        with: CGSize(width: room.width, height: .greatestFiniteMagnitude),
        options: .usesLineFragmentOrigin,
        attributes: [.font: UIFont.systemFont(ofSize: middle)], context: nil)
      if needed.height <= room.height { fitting = middle } else { tooLarge = middle }
    }
    return fitting
  }
}
