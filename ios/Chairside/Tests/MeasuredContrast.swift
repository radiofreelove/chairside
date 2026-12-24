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
    guard let whole = picture.cgImage, let cut = whole.cropping(to: area) else { return nil }
    let cells = Cells(of: cut, side: max(4, Int(side * scale / 2)))
    // Looking for them takes a while, and most words do not need it.
    var papers: PaperTones?
    var found: [Double] = []
    for row in 0..<max(1, cells.rows - 1) {
      for column in 0..<max(1, cells.columns - 1) {
        let square = cells.square(row: row, column: column)
        var one = contrast(in: square)
        if let low = one, low < AuditedScreen.floor {
          let tones = papers ?? PaperTones(of: whole, scale: scale)
          papers = tones
          one = contrast(in: square, on: tones)
        }
        if let one { found.append(one) }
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
  ///
  /// Window light puts two tones of paper into one square, and the second would
  /// look like pale letters. So whatever stands out no more than another one of
  /// `papers` is paper, or the soft edge between the two.
  private static func contrast(in square: Square, on papers: PaperTones? = nil) -> Double? {
    guard let paper = square.max(by: { $0.value.count < $1.value.count }) else { return nil }
    let background = paper.value.color
    let total = square.values.reduce(0) { $0 + $1.count }
    let shades = square.map { tone, shade in
      (contrast: background.contrast(with: shade.color), count: shade.count, tone: tone)
    }
    .sorted { $0.contrast > $1.contrast }
    let second = shades.first { shade in
      shade.tone != paper.key && shade.count * 200 >= total
        && papers?.tones.contains(shade.tone) == true
    }
    let letters = shades.prefix { $0.contrast >= 1.3 && $0.contrast > second?.contrast ?? 0 }
    guard letters.reduce(0, { $0 + $1.count }) * 20 >= total else { return nil }
    var count = 0
    return letters.first { shade in
      count += shade.count
      return count * 200 >= total
    }?.contrast
  }

  /// A color with 32 steps for each channel, so that close colors count as one.
  private typealias Tone = UInt16

  /// Every shade in a part of the picture.
  private typealias Square = [Tone: Shade]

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
    let rows: Int
    let columns: Int
    private var colors: [Square]

    init(of image: CGImage, side: Int) {
      let dots = Dots(of: image, width: image.width, height: image.height)
      rows = (dots.height + side - 1) / side
      columns = (dots.width + side - 1) / side
      colors = Array(repeating: [:], count: rows * columns)
      for y in 0..<dots.height {
        for x in 0..<dots.width {
          let (red, green, blue) = dots.color(x: x, y: y)
          colors[y / side * columns + x / side][dots.tone(x: x, y: y), default: Shade()]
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

  /// The tones that something behind the words can have.
  ///
  /// Each of them fills a whole square somewhere on the picture, and no letter is
  /// as thick as that.
  private struct PaperTones {
    /// The side of such a square, in points.
    private static let side = 12

    private(set) var tones: Set<Tone> = []

    init(of image: CGImage, scale: Double) {
      // One dot for each point is enough.
      let dots = Dots(
        of: image, width: Int(Double(image.width) / scale),
        height: Int(Double(image.height) / scale))
      // How large a square of one tone can be that ends at each dot of a row.
      var above = (tones: [Tone](), sides: [Int]())
      for y in 0..<dots.height {
        var row = (tones: [Tone](), sides: [Int]())
        for x in 0..<dots.width {
          let tone = dots.tone(x: x, y: y)
          var side = 1
          if x > 0, y > 0, row.tones[x - 1] == tone, above.tones[x] == tone,
            above.tones[x - 1] == tone
          {
            side += min(row.sides[x - 1], above.sides[x], above.sides[x - 1])
          }
          if side == Self.side { tones.insert(tone) }
          row.tones.append(tone)
          row.sides.append(side)
        }
        above = row
      }
    }
  }

  /// The colors of a picture, dot by dot.
  private struct Dots {
    let width: Int
    let height: Int
    private let bytes: [UInt8]

    /// Draws `image` in this size and reads it. No colors mix on the way.
    init(of image: CGImage, width: Int, height: Int) {
      var bytes = [UInt8](repeating: 0, count: width * height * 4)
      bytes.withUnsafeMutableBytes { memory in
        let context = CGContext(
          data: memory.baseAddress, width: width, height: height, bitsPerComponent: 8,
          bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        context?.interpolationQuality = .none
        context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
      }
      self.width = width
      self.height = height
      self.bytes = bytes
    }

    func color(x: Int, y: Int) -> (red: UInt8, green: UInt8, blue: UInt8) {
      let at = (y * width + x) * 4
      return (bytes[at], bytes[at + 1], bytes[at + 2])
    }

    func tone(x: Int, y: Int) -> Tone {
      let dot = color(x: x, y: y)
      return Tone(dot.red >> 3) << 10 | Tone(dot.green >> 3) << 5 | Tone(dot.blue >> 3)
    }
  }
}
