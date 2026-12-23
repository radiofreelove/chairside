#if DEBUG
  import SwiftUI
  import UIKit

  /// What a test asks for when it starts the app.
  ///
  /// This whole file is left out of the build for the App Store, and the release
  /// check looks for its names in the finished app. It holds no story of its own:
  /// a test brings a signed edition and the key that signed it, and the edition
  /// passes the same checks as any other.
  struct TestLaunch {
    /// What this launch was asked for, or nil when a person opened the app.
    static let current = TestLaunch(ProcessInfo.processInfo.environment)

    /// What the server answers. Nil means that there is no connection.
    private let edition: Data?

    private let trustedKeys: [String: Data]
    private let now: Date

    /// Whether the app still knows what the last launch saved.
    private let remembers: Bool

    init?(_ environment: [String: String]) {
      guard let answer = environment["CHAIRSIDE_TEST_ANSWER"] else { return nil }
      edition = answer == "offline" ? nil : Data(answer.utf8)
      let key = environment["CHAIRSIDE_TEST_KEY"].flatMap(StrictBase64.decode)
      trustedKeys = key.map { [environment["CHAIRSIDE_TEST_KEY_ID", default: ""]: $0] } ?? [:]
      let moment = environment["CHAIRSIDE_TEST_NOW"].flatMap(ChairsideTimestamp.init)
      now = moment.map { Date(timeIntervalSince1970: TimeInterval($0.secondsSince1970)) } ?? Date()
      remembers = environment["CHAIRSIDE_TEST_REMEMBERS"] != nil
    }

    /// A model that never reaches the network and leaves the app's own settings
    /// alone.
    @MainActor
    func model() -> ReaderModel {
      let name = "chairside.test"
      let cache = EditionCache(url: URL.cachesDirectory.appending(path: "edition_test.json"))
      if !remembers {
        UserDefaults.standard.removePersistentDomain(forName: name)
        try? FileManager.default.removeItem(at: cache.url)
      }
      return ReaderModel(
        fetcher: EditionFetcher(
          trustedKeys: trustedKeys, cache: cache,
          download: { [edition] in
            guard let edition else { throw URLError(.notConnectedToInternet) }
            return edition
          }),
        store: LocalStore(defaults: UserDefaults(suiteName: name) ?? .standard),
        voice: SpeechController(), now: { [now] in now })
    }
  }

  /// Shrinks the window to the smallest size that iOS gives an app.
  ///
  /// `CHAIRSIDE_TEST_WINDOW` holds a width and a height, such as `320x568`. That
  /// is the size of a small phone with Display Zoom, which a simulator cannot
  /// turn on.
  struct TestWindowSize: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView { WindowSizer() }

    func updateUIView(_ view: UIView, context: Context) {}

    private final class WindowSizer: UIView {
      override func didMoveToWindow() {
        super.didMoveToWindow()
        let size = ProcessInfo.processInfo.environment["CHAIRSIDE_TEST_WINDOW"]?
          .split(separator: "x").compactMap { Double($0) }
        guard let window, let size, size.count == 2 else { return }
        // The system sets its own size first, and it does so only once.
        DispatchQueue.main.async {
          window.frame = CGRect(x: 0, y: 0, width: size[0], height: size[1])
        }
      }
    }
  }
#endif
