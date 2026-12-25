import SwiftUI

/// One switch of the filter.
enum FilterChoice: Hashable {
  /// Every topic, saved or not.
  case everything

  /// Only what the reader saved.
  case saved

  /// One topic. Several can be on at once.
  case topic(CancerTag)
}

/// A page of the edition.
enum ReaderPage: Hashable, Sendable {
  /// The page of one story.
  case story(String)

  /// The first page when there is no story to show.
  case notice

  /// The last page.
  case end

  /// A name for the page. The id of a story is a UUID, so none is the same.
  var name: String {
    switch self {
    case .story(let id): id
    case .notice: "notice"
    case .end: "end"
    }
  }
}

/// Joins the shared reader logic to the screen and to the device.
///
/// All behavior lives in `ReaderStateMachine` and `EditionDeck`. This class only
/// adds what belongs to one visit: the open page, the open study notes, the
/// request that is running, and the story that is being read aloud. It belongs
/// to the main actor, and every change is saved on the device at once. Nothing
/// that a reader saves, writes, or chooses is ever sent.
@MainActor
@Observable
final class ReaderModel {
  /// Where the open page is in the edition.
  private(set) var deck = EditionDeck(storyCount: 0)

  private var machine: ReaderStateMachine
  private var request = EditionRequest.running
  private var openNotes: Set<String> = []
  private var storyReadAloud: String?

  @ObservationIgnored private var isOpen = false
  @ObservationIgnored private var opening: Task<Void, Never>?
  @ObservationIgnored private var isAsking = false
  @ObservationIgnored private var hasLeft = false
  @ObservationIgnored private var cameBackWhileAsking = false
  private let fetcher: EditionFetcher
  private let store: LocalStore
  private let voice: any ReadingVoice
  private let now: @MainActor () -> Date

  /// Creates a model that has not read anything from the device yet.
  init(
    fetcher: EditionFetcher, store: LocalStore, voice: any ReadingVoice,
    now: @escaping @MainActor () -> Date = { Date() }
  ) {
    self.fetcher = fetcher
    self.store = store
    self.voice = voice
    self.now = now
    machine = ReaderStateMachine(trustedKeys: fetcher.trustedKeys)
  }

  /// What the app remembers.
  var state: ReaderState { machine.state }

  /// The stories to show, after the reader's filter.
  var stories: [ChairsideStory] { machine.visibleStories }

  /// The open story, or nil on the resting card.
  var openStory: ChairsideStory? {
    stories.indices.contains(deck.index) ? stories[deck.index] : nil
  }

  /// What to say about the edition, or nil when all is well.
  var editionNotice: ReaderNotice? {
    ReaderNotice.about(state.edition, after: request, now: now())
  }

  /// Why there is no story to show, or nil when there is one.
  var emptyNotice: ReaderNotice? {
    ReaderNotice.aboutEmptyPages(of: state, after: request, now: now())
  }

  /// The open page.
  ///
  /// A day without stories is over at once. An older edition without stories
  /// says first what is known about today.
  var page: ReaderPage {
    if emptyNotice == .noStories { return .end }
    if stories.isEmpty { return .notice }
    if let openStory { return .story(openStory.id) }
    return .end
  }

  /// The page for the next visit, dated with the reader's own day.
  var visitPrep: VisitPrep { VisitPrep(state: state, today: today) }

  private var today: ChairsideDate { ChairsideDate(of: now(), in: .current) }

  // MARK: Editions

  /// Reads what the device remembers, and checks the last edition again.
  ///
  /// The first screen calls this, and not the launch of the app. iOS can launch
  /// an app before the device was ever unlocked, when its settings look empty.
  /// Saving at that moment would erase what the reader kept.
  func open() async {
    if let opening {
      await opening.value
      return
    }
    guard !isOpen else { return }
    let task = Task {
      let persisted = store.state
      machine = ReaderStateMachine(trustedKeys: fetcher.trustedKeys, state: persisted)
      let watermark = persisted.watermark
      let moment = now()
      if let edition = await fetcher.cached(after: watermark, now: moment) {
        take(edition)
      }
      isOpen = true
      opening = nil
    }
    opening = task
    await task.value
  }

  /// Asks for the newest edition, unless that is happening already.
  func refresh() async {
    await opening?.value
    guard !isAsking else { return }
    isAsking = true
    cameBackWhileAsking = false
    request = .running
    switch await fetcher.newest(after: state.watermark, now: now()) {
    case .accepted(let edition):
      take(edition)
      request = .accepted
      store.editionArrivedAt = now()
    case .offline: request = .offline
    case .refused: request = .refused
    }
    isAsking = false
    // iOS cuts the connection of an app that leaves the screen. When the reader
    // was back before the request knew of it, the return counts from here.
    if request == .offline, cameBackWhileAsking { await comeBack() }
  }

  /// Asks again when the reader comes back after more than 3 hours.
  ///
  /// Before that nothing is asked, and an older word about a missing connection
  /// ends, because nobody knows whether it still holds.
  func comeBack() async {
    await opening?.value
    let wasAway = hasLeft
    hasLeft = false
    if isAsking {
      if wasAway { cameBackWhileAsking = true }
      return
    }
    let arrival = state.edition == nil ? nil : store.editionArrivedAt
    if EditionTiming.shouldRefetch(cachedAt: arrival, now: now()) {
      await refresh()
    } else if request == .offline {
      request = .accepted
    }
  }

  /// Falls silent when the app leaves the screen.
  func leave() {
    hasLeft = true
    stopReading()
  }

  /// Takes in an edition that passed every check.
  private func take(_ edition: ChairsideEdition) {
    let before = stories.map(\.id)
    let story = openStory
    let previous = state
    // The fetcher compared it with the same watermark, so it is never refused.
    try? machine.ingest(edition)
    deck = deck.follow(from: before, to: stories.map(\.id))
    if openStory != story { stopReading() }
    if !state.hasSamePersistedFields(as: previous) {
      store.state = state
    }
  }

  // MARK: Pages

  /// Opens the next page.
  func turnOn() { turn(to: deck.next()) }

  /// Opens the previous page.
  func turnBack() { turn(to: deck.previous()) }

  /// Opens the first page.
  func turnToTop() { turn(to: deck.toTop()) }

  private func turn(to page: EditionDeck) {
    stopReading()
    deck = page
  }

  // MARK: The reader's choices

  /// Whether a choice of the filter is on. A switch can hold on to it.
  ///
  /// Every change starts at the first story that is left. Something is always
  /// on: without a topic, the edition shows everything.
  subscript(shows choice: FilterChoice) -> Bool {
    get {
      switch choice {
      case .everything: state.filter.isEverything
      case .saved: state.filter.savedOnly
      case .topic(let topic): state.filter.topics.contains(topic)
      }
    }
    set {
      guard newValue != self[shows: choice] else { return }
      switch choice {
      case .saved where newValue: showSavedOnly()
      case .everything, .saved: showEverything()
      case .topic(let topic): toggleTopic(topic)
      }
    }
  }

  /// Adds or removes a topic, and starts at the first story that is left.
  func toggleTopic(_ topic: CancerTag) { changeFilter { $0.toggleTopic(topic) } }

  /// Shows the whole edition from its first story.
  func showEverything() { changeFilter { $0.showEverything() } }

  /// Shows saved stories only.
  func showSavedOnly() { changeFilter { $0.showSavedOnly() } }

  private func changeFilter(_ filter: (inout ReaderStateMachine) -> Void) {
    stopReading()
    filter(&machine)
    deck = EditionDeck(storyCount: stories.count)
    store.state = state
  }

  /// Saves a story, or removes it with its question.
  func toggleSave(_ storyID: String) { change { $0.toggleSave(storyID, on: today) } }

  /// Sets the private question on a saved story.
  func updateQuestion(_ storyID: String, _ text: String) {
    change { $0.updateQuestion(storyID, text) }
  }

  /// Whether a story has a quiet nod.
  func hasNod(_ storyID: String) -> Bool { state.nods.contains(storyID) }

  /// Leaves a quiet nod, or takes it back.
  func toggleNod(_ storyID: String) { change { $0.toggleNod(storyID) } }

  /// Sets the note for the next visit.
  func updateVisitNote(_ text: String) { change { $0.updateVisitNote(text) } }

  /// Changes one or more comfort choices.
  func updateComfort(
    look: ChairsideReaderLook? = nil,
    textSize: ChairsideComfortSize? = nil,
    thumbSide: ChairsideThumbSide? = nil
  ) {
    change { $0.updateComfort(look: look, textSize: textSize, thumbSide: thumbSide) }
  }

  private func change(_ change: (inout ReaderStateMachine) -> Void) {
    let before = stories.map(\.id)
    let story = openStory?.id
    change(&machine)
    deck = deck.follow(from: before, to: stories.map(\.id))
    if openStory?.id != story { stopReading() }
    store.state = state
  }

  // MARK: One story

  /// Whether the study notes of a story are open. A fold can hold on to it.
  subscript(hasOpenNotes storyID: String) -> Bool {
    get { openNotes.contains(storyID) }
    set {
      if newValue { openNotes.insert(storyID) } else { openNotes.remove(storyID) }
    }
  }

  /// Whether a story is being read aloud.
  func isReadingAloud(_ storyID: String) -> Bool { storyReadAloud == storyID }

  /// Reads `story` aloud with whatever is open, or stops.
  func toggleListening(to story: ChairsideStory) {
    guard storyReadAloud == nil else { return stopReading() }
    storyReadAloud = story.id
    let script = story.listenScript(
      withNotes: self[hasOpenNotes: story.id],
      isRetracted: state.savedStory(story.id)?.isRetracted ?? false)
    voice.read(script) { [weak self] in self?.storyReadAloud = nil }
  }

  private func stopReading() {
    guard storyReadAloud != nil else { return }
    storyReadAloud = nil
    voice.stop()
  }

  // MARK: Rest

  /// Counts a day that ended with the resting card, and says whether this is a
  /// fair moment to ask for a review.
  func rest() -> Bool {
    var timing = store.reviewTiming
    defer { store.reviewTiming = timing }
    return timing.rest(on: today)
  }
}

extension ChairsideDate {
  /// The calendar day of `moment` in `zone`.
  init(of moment: Date, in zone: TimeZone) {
    let seconds = moment.timeIntervalSince1970 + Double(zone.secondsFromGMT(for: moment))
    self.init(dayNumber: Int((seconds / 86_400).rounded(.down)))
  }
}
