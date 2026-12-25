import Foundation

/// What stays on the device between two visits.
///
/// Everything here lives in the app's own settings and is never sent anywhere.
/// A value that cannot be read counts as missing, so damage never stops the
/// app. The store belongs to the main actor, like the screen that uses it.
@MainActor
final class LocalStore {
  private enum Key {
    static let state = "chairside.state.v1"
    static let editionArrivedAt = "chairside.edition_arrived_at.v1"
    static let reviewTiming = "chairside.review_timing.v1"
  }

  private let defaults: UserDefaults
  private let writeDelay: Duration
  private var pendingState: ReaderState?
  private var pendingWrite: Task<Void, Never>?
  private var writeGeneration: UInt64 = 0

  /// Creates a store in `defaults`.
  init(defaults: UserDefaults = .standard, writeDelay: Duration = .milliseconds(300)) {
    self.defaults = defaults
    self.writeDelay = writeDelay
  }

  /// What the reader saved, wrote, and chose, without the edition itself.
  var state: ReaderState {
    get {
      if let pendingState { return pendingState }
      return value(for: Key.state) ?? ReaderState()
    }
    set {
      pendingWrite?.cancel()
      pendingWrite = nil
      pendingState = nil
      writeGeneration &+= 1
      keep(newValue, for: Key.state)
    }
  }

  /// Schedules a coalesced write of `state`, encoding JSON off the main actor.
  ///
  /// Pass `.zero` for `delay` to start encoding off the main actor immediately
  /// without waiting for the debounce window.
  func scheduleStateWrite(_ state: ReaderState, delay: Duration? = nil) {
    pendingState = state
    writeGeneration &+= 1
    let generation = writeGeneration
    pendingWrite?.cancel()
    let effectiveDelay = delay ?? writeDelay
    pendingWrite = Task { [weak self] in
      if effectiveDelay > .zero {
        try? await Task.sleep(for: effectiveDelay)
      }
      guard !Task.isCancelled else { return }
      let encoded = await Self.encodeState(state)
      guard !Task.isCancelled, let self, self.writeGeneration == generation else { return }
      self.pendingState = nil
      self.pendingWrite = nil
      if let encoded {
        self.defaults.set(encoded, forKey: Key.state)
      }
    }
  }

  /// Schedules an immediate off-main-actor write of any pending state change.
  func flushAsync() {
    guard let state = pendingState else { return }
    scheduleStateWrite(state, delay: .zero)
  }

  /// Writes any pending state change to `UserDefaults` synchronously.
  func flush() {
    pendingWrite?.cancel()
    pendingWrite = nil
    writeGeneration &+= 1
    guard let state = pendingState else { return }
    pendingState = nil
    keep(state, for: Key.state)
  }

  /// Waits for any in-flight asynchronous state write to finish.
  func waitForPendingWrite() async {
    while let task = pendingWrite {
      await task.value
    }
  }

  /// When the last edition arrived.
  var editionArrivedAt: Date? {
    get { defaults.object(forKey: Key.editionArrivedAt) as? Date }
    set { defaults.set(newValue, forKey: Key.editionArrivedAt) }
  }

  /// When it is fair to ask for a review.
  var reviewTiming: ReviewTiming {
    get { value(for: Key.reviewTiming) ?? ReviewTiming() }
    set { keep(newValue, for: Key.reviewTiming) }
  }

  private func value<Value: Decodable>(for key: String) -> Value? {
    defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
  }

  private func keep(_ value: some Encodable, for key: String) {
    guard let data = try? JSONEncoder().encode(value) else { return }
    defaults.set(data, forKey: key)
  }

  private nonisolated static func encodeState(_ state: ReaderState) async -> Data? {
    await Task.detached(priority: .utility) {
      try? JSONEncoder().encode(state)
    }.value
  }
}

/// When it is fair to ask for a review.
///
/// The app asks after five different days that ended with the resting card, and
/// at most once in 365 days. The count never leaves the device.
struct ReviewTiming: Codable, Hashable, Sendable {
  private static let daysNeeded = 5
  private static let daysBetween = 365

  /// The latest days of rest since the app last asked, as day numbers.
  private var restDays: [Int] = []

  private var askedOn: Int?

  /// Counts `day` as a day of rest, and says whether to ask now.
  mutating func rest(on day: ChairsideDate) -> Bool {
    let today = day.dayNumber
    if !restDays.contains(today) {
      restDays = restDays.suffix(Self.daysNeeded - 1) + [today]
    }
    let isTooSoon = askedOn.map { today - $0 < Self.daysBetween } ?? false
    guard restDays.count == Self.daysNeeded, !isTooSoon else { return false }
    restDays = []
    askedOn = today
    return true
  }
}
