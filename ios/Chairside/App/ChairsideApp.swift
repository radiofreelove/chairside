import SwiftUI

/// The Chairside app.
///
/// There is one window and one model, and both live on the main actor. Nothing
/// happens before the window appears.
@main
struct ChairsideApp: App {
  @State private var model = ReaderModel.forThisDevice()

  var body: some Scene {
    WindowGroup {
      ReaderWindow(model: model)
        #if DEBUG
          .background(TestWindowSize())
        #endif
    }
  }
}

extension ReaderModel {
  /// The model that downloads, remembers, and reads aloud on this device.
  ///
  /// A debug build can take its editions from a test instead. The build for the
  /// App Store does not contain that code.
  static func forThisDevice() -> ReaderModel {
    #if DEBUG
      if let launch = TestLaunch.current { return launch.model() }
    #endif
    let download = EditionDownload()
    return ReaderModel(
      fetcher: EditionFetcher(
        trustedKeys: ChairsideTrustedKeys.publicKeys.compactMapValues(StrictBase64.decode),
        cache: .standard, download: { try await download.file() }),
      store: LocalStore(), voice: SpeechController())
  }
}
