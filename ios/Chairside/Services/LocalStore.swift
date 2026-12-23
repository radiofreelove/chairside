import Foundation

/// What stays on the device.
@MainActor
struct LocalStore {
  init(defaults: UserDefaults = .standard) {}

  var state: ReaderState {
    get { ReaderState() }
    nonmutating set {}
  }

  var editionArrivedAt: Date? {
    get { nil }
    nonmutating set {}
  }

  var reviewTiming: ReviewTiming {
    get { ReviewTiming() }
    nonmutating set {}
  }
}

/// When it is fair to ask for a review.
struct ReviewTiming: Codable, Hashable, Sendable {
  mutating func rest(on day: ChairsideDate) -> Bool { false }
}
