import Foundation
import Observation

/// The app without its screen.
@MainActor
@Observable
final class ReaderModel {
  let state = ReaderState()
  let deck = EditionDeck(storyCount: 0)
  let editionNotice: ReaderNotice? = nil
  let emptyNotice: ReaderNotice? = nil
  var stories: [ChairsideStory] { state.visibleStories }
  var visitPrep: VisitPrep { VisitPrep(state: state, today: ChairsideDate(dayNumber: 0)) }

  init(
    fetcher: EditionFetcher, store: LocalStore, voice: any ReadingVoice,
    now: @escaping @MainActor () -> Date
  ) {}

  func open() {}
  func refresh() async {}
  func comeBack() async {}
  func leave() {}
  func turnOn() {}
  func turnBack() {}
  func turnToTop() {}
  func toggleTopic(_ topic: CancerTag) {}
  func showEverything() {}
  func showSavedOnly() {}
  func toggleSave(_ storyID: String) {}
  func updateQuestion(_ storyID: String, _ text: String) {}
  func hasNod(_ storyID: String) -> Bool { false }
  func toggleNod(_ storyID: String) {}
  func updateVisitNote(_ text: String) {}
  func updateComfort(
    look: ChairsideReaderLook? = nil, textSize: ChairsideComfortSize? = nil,
    thumbSide: ChairsideThumbSide? = nil
  ) {}
  func setNotes(of storyID: String, open: Bool) {}
  func isReadingAloud(_ storyID: String) -> Bool { false }
  func toggleListening(to story: ChairsideStory) {}
  func rest() -> Bool { false }
}

extension ChairsideDate {
  /// The calendar day of `moment` in `zone`.
  init(of moment: Date, in zone: TimeZone) { self.init(dayNumber: 0) }
}
