import UIKit

/// How well words stand out from what is behind them on a picture.
///
/// Apple's audit guesses the colors of a text and also complains about small
/// words that are dark enough. This looks at the pixels themselves, so that a
/// complaint counts when the picture proves it and not otherwise.
enum MeasuredContrast {
  /// The side of the squares that are looked at, in points. They overlap by
  /// half, so every letter is whole in one of them.
  static let side = 24.0

  /// The lowest and the highest contrast that any square of `part` has on
  /// `picture`, both in points.
  ///
  /// It is nil when no words are there.
  static func range(in part: CGRect, of picture: UIImage) -> ClosedRange<Double>? {
    let onScreen = part.intersection(CGRect(origin: .zero, size: picture.size))
    guard !onScreen.isNull, !onScreen.isEmpty else { return nil }
    let scale = picture.scale
    let area = CGRect(
      x: (onScreen.minX * scale).rounded(), y: (onScreen.minY * scale).rounded(),
      width: (onScreen.width * scale).rounded(), height: (onScreen.height * scale).rounded())
    guard let cut = picture.cgImage?.cropping(to: area) else { return nil }
    let cells = Cells(of: cut, side: max(4, Int(side * scale / 2)))
    var found: [Double] = []
    for row in 0..<max(1, cells.rows - 1) {
      for column in 0..<max(1, cells.columns - 1) {
        if let one = contrast(in: cells.square(row: row, column: column)) { found.append(one) }
      }
    }
    guard let lowest = found.min(), let highest = found.max() else { return nil }
    return lowest...highest
  }

  /// The contrast between the most common color and the core of the letters.
  ///
  /// The soft edges of small letters have many colors, so the core is whatever
  /// stands out most and fills a two-hundredth of the square. The result is nil
  /// when less than a twentieth stands out at all, because the edge of a letter
  /// that is cut off says nothing about its color.
  private static func contrast(in square: Cells.Square) -> Double? {
    guard let paper = square.values.max(by: { $0.count < $1.count })?.color else { return nil }
    let total = square.values.reduce(0) { $0 + $1.count }
    let shades = square.values.map { shade in
      (contrast: paper.contrast(with: shade.color), count: shade.count)
    }
    .sorted { $0.contrast > $1.contrast }
    let standingOut = shades.prefix { $0.contrast >= 1.3 }.reduce(0) { $0 + $1.count }
    guard standingOut * 20 >= total else { return nil }
    var count = 0
    return shades.first { shade in
      count += shade.count
      return count * 200 >= total
    }?.contrast
  }

  /// Pixels of nearly the same color.
  private struct Shade {
    private(set) var count = 0
    private var sums = SIMD3<Int>.zero

    /// The color that they have on average.
    var color: WcagColor {
      let middle = (sums &+ count / 2) / count
      return WcagColor(UInt32(middle.x << 16 | middle.y << 8 | middle.z))
    }

    mutating func add(red: UInt8, green: UInt8, blue: UInt8) {
      count += 1
      sums &+= SIMD3(Int(red), Int(green), Int(blue))
    }

    static func + (one: Shade, other: Shade) -> Shade {
      var sum = one
      sum.count += other.count
      sum.sums &+= other.sums
      return sum
    }
  }

  /// The colors in small cells. Four neighbors make one square.
  private struct Cells {
    /// Every shade in a part of the picture. A key has 32 steps for each channel,
    /// so that close colors count as one.
    typealias Square = [UInt16: Shade]

    let rows: Int
    let columns: Int
    private var colors: [Square]

    init(of image: CGImage, side: Int) {
      let (width, height) = (image.width, image.height)
      rows = (height + side - 1) / side
      columns = (width + side - 1) / side
      colors = Array(repeating: [:], count: rows * columns)
      var bytes = [UInt8](repeating: 0, count: width * height * 4)
      bytes.withUnsafeMutableBytes { memory in
        let context = CGContext(
          data: memory.baseAddress, width: width, height: height, bitsPerComponent: 8,
          bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
      }
      for y in 0..<height {
        for x in 0..<width {
          let at = (y * width + x) * 4
          let (red, green, blue) = (bytes[at], bytes[at + 1], bytes[at + 2])
          let key = UInt16(red >> 3) << 10 | UInt16(green >> 3) << 5 | UInt16(blue >> 3)
          colors[y / side * columns + x / side][key, default: Shade()]
            .add(red: red, green: green, blue: blue)
        }
      }
    }

    func square(row: Int, column: Int) -> Square {
      var sum: Square = [:]
      for y in row...min(row + 1, rows - 1) {
        for x in column...min(column + 1, columns - 1) {
          sum.merge(colors[y * columns + x], uniquingKeysWith: +)
        }
      }
      return sum
    }
  }
}
