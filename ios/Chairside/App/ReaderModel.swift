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

/// A saved story without its editable question, so typing does not invalidate
/// lists or headers that only need the story and its status.
struct SavedStorySummary: Hashable, Identifiable, Sendable {
  /// The full story.
  let story: ChairsideStory

  /// The day the reader saved it.
  let savedOn: ChairsideDate

  /// Whether a later edition withdrew the story.
  let isRetracted: Bool

  /// The id of the story.
  var id: String { story.id }
}

/// The state of reading a story aloud.
enum ReadingState: Equatable, Sendable {
  /// Nothing is being read aloud.
  case idle

  /// Actively speaking the story with this id.
  case speaking(String)

  /// Paused on the story with this id.
  case paused(String)
}

/// An isolated text slice observed only by the field editing that note.
@MainActor
@Observable
private final class NoteDraft {
  var text: String

  init(text: String = "") {
    self.text = text
  }
}

/// Joins the shared reader logic to the screen and to the device.
///
/// All behavior lives in `ReaderStateMachine` and `EditionDeck`. This class only
/// adds what belongs to one visit: the open page, the open study notes, the
/// request that is running, and the story that is being read aloud. It belongs
/// to the main actor, and nothing that a reader saves, writes, or chooses is
/// ever sent.
@MainActor
@Observable
final class ReaderModel {
  /// Where the open page is in the edition.
  private(set) var deck = EditionDeck(storyCount: 0)

  /// The edition on screen, or nil before the first one arrives.
  private(set) var edition: ChairsideEdition?

  /// The stories to show, after the reader's filter.
  private(set) var stories: [ChairsideStory] = []

  /// Which stories to show.
  private(set) var filter = StoryFilter()

  /// How the reader likes to read.
  private(set) var comfort = ComfortPreferences()

  /// The ids of stories with a quiet nod, oldest first.
  private(set) var nods: [String] = []

  /// Saved stories in display order, without their private questions.
  private(set) var savedStories: [SavedStorySummary] = []

  /// Whether visit prep has active saved stories or note text to export.
  private(set) var hasVisitPrepExport = false

  /// The most recently removed saved story in this session, or nil.
  private(set) var lastRemoved: RemovedSavedStory?

  /// The current read-aloud playback state.
  private(set) var readingState = ReadingState.idle

  private var savedIDs: Set<String> = []
  private var retractedSavedIDs: Set<String> = []
  private var request = EditionRequest.running
  private var isManualRefresh = false
  private var openNotes: Set<String> = []

  @ObservationIgnored private var machine: ReaderStateMachine
  @ObservationIgnored private var questionNotes: [String: NoteDraft] = [:]
  @ObservationIgnored private let visitNoteDraft = NoteDraft()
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

  /// The date of the edition on screen, if any.
  var editionDate: ChairsideDate? { edition?.editionDate }

  /// Story counts for `All Cancer Advances`, `Saved`, and each topic.
  var filterCounts: FilterCounts {
    _ = (edition, savedStories)
    return machine.state.filterCounts
  }

  /// The open story, or nil on the resting card.
  var openStory: ChairsideStory? {
    stories.indices.contains(deck.index) ? stories[deck.index] : nil
  }

  /// What to say about the edition, or nil when all is well.
  var editionNotice: ReaderNotice? {
    ReaderNotice.about(edition, after: request, now: now(), isManualRefresh: isManualRefresh)
  }

  /// Why there is no story to show, or nil when there is one.
  var emptyNotice: ReaderNotice? {
    _ = (edition, filter, savedIDs, stories, request)
    return ReaderNotice.aboutEmptyPages(of: machine.state, after: request, now: now())
  }

  /// What to say when at least one saved story has been retracted, or nil.
  var retractedSavedNotice: ReaderNotice? {
    _ = retractedSavedIDs
    return ReaderNotice.aboutRetractedSaved(in: machine.state)
  }

  /// How many saved stories have been retracted.
  var retractedSavedCount: Int { retractedSavedIDs.count }

  /// Whether any saved story has been retracted.
  var hasRetractedSaved: Bool { !retractedSavedIDs.isEmpty }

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
  var visitPrep: VisitPrep {
    VisitPrep(state: machine.state, today: today)
  }

  /// Private free text for the next visit.
  var visitNote: String { visitNoteDraft.text }

  /// Whether `storyID` is saved.
  func isSaved(_ storyID: String) -> Bool { savedIDs.contains(storyID) }

  /// Whether removing `storyID` needs confirmation first.
  func needsRemovalConfirmation(_ storyID: String) -> Bool {
    machine.state.needsRemovalConfirmation(storyID)
  }

  /// Whether a saved copy of `storyID` was retracted.
  func isRetracted(_ storyID: String) -> Bool { retractedSavedIDs.contains(storyID) }

  /// The private question on a saved story, or empty text.
  func question(for storyID: String) -> String {
    questionDraft(for: storyID).text
  }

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
      syncSlices()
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
  ///
  /// When `manual` is true, the notice banner stays visible with checking copy
  /// until the request finishes.
  func refresh(manual: Bool = false) async {
    if !isOpen { await open() }
    guard !isAsking else { return }
    isAsking = true
    cameBackWhileAsking = false
    isManualRefresh = manual
    request = .running
    switch await fetcher.newest(after: state.watermark, now: now()) {
    case .accepted(let edition):
      take(edition)
      request = .accepted
      store.editionArrivedAt = now()
    case .offline: request = .offline
    case .refused: request = .refused
    }
    isManualRefresh = false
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
    if !isOpen { await open() }
    let wasAway = hasLeft
    hasLeft = false
    if isAsking {
      if wasAway { cameBackWhileAsking = true }
      return
    }
    let arrival = edition == nil ? nil : store.editionArrivedAt
    if EditionTiming.shouldRefetch(cachedAt: arrival, now: now()) {
      await refresh()
    } else if request == .offline {
      request = .accepted
    }
  }

  /// Pauses active speech and flushes pending note edits when the app leaves the screen.
  func leave() {
    hasLeft = true
    pauseListening()
    store.flush()
  }

  /// Takes in an edition that passed every check.
  private func take(_ edition: ChairsideEdition) {
    let before = stories.map(\.id)
    let story = openStory
    let previous = state
    // The fetcher compared it with the same watermark, so it is never refused.
    try? machine.ingest(edition)
    syncSlices()
    let after = stories.map(\.id)
    let isNewDay =
      previous.watermark != nil
      && state.watermark?.editionDate != previous.watermark?.editionDate
    if before.isEmpty {
      let savedMarker =
        isNewDay && state.openStoryID == EditionDeck.endOfEditionMarker
        ? nil : state.openStoryID
      deck = EditionDeck.restore(after, openStoryID: savedMarker)
    } else if isNewDay && deck.isAtEnd {
      deck = EditionDeck(storyCount: after.count)
    } else {
      deck = deck.follow(from: before, to: after)
    }
    machine.setOpenStoryID(deck.marker(for: after))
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

  /// Opens `storyID` in the main deck, switching to Saved only when absent
  /// from the current visible stories.
  func jumpToStory(_ storyID: String) {
    let visibleIDs = stories.map(\.id)
    if visibleIDs.contains(storyID) {
      turn(to: deck.jump(to: storyID, in: visibleIDs))
      return
    }
    guard isSaved(storyID) else { return }
    stopReading()
    clearLastRemoved()
    machine.showSavedOnly()
    syncSlices()
    let after = stories.map(\.id)
    deck = deck.jump(to: storyID, in: after)
    machine.setOpenStoryID(deck.marker(for: after))
    store.state = state
  }

  private func turn(to page: EditionDeck) {
    stopReading()
    clearLastRemoved()
    deck = page
    let marker = deck.marker(for: stories.map(\.id))
    if state.openStoryID != marker {
      machine.setOpenStoryID(marker)
      store.state = state
    } else {
      store.flush()
    }
  }

  // MARK: The reader's choices

  /// Whether a choice of the filter is on. A switch can hold on to it.
  ///
  /// Every change starts at the first story that is left. Something is always
  /// on: without a topic, the edition shows everything.
  subscript(shows choice: FilterChoice) -> Bool {
    get {
      switch choice {
      case .everything: filter.isEverything
      case .saved: filter.savedOnly
      case .topic(let topic): filter.topics.contains(topic)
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
    machine.clearLastRemoved()
    filter(&machine)
    syncSlices()
    let after = stories.map(\.id)
    deck = EditionDeck(storyCount: after.count)
    machine.setOpenStoryID(deck.marker(for: after))
    store.state = state
  }

  /// Saves a story, or removes it with its question.
  func toggleSave(_ storyID: String, origin: ChairsideRemovalOrigin = .story) {
    change { $0.toggleSave(storyID, on: today, origin: origin) }
  }

  /// Restores the most recently removed saved story to its previous position.
  func undoRemove() {
    let restoredID = machine.lastRemoved?.saved.story.id
    change(preferring: restoredID) { $0.undoRemove() }
  }

  /// Clears the in-memory undo record for the last removed saved story.
  ///
  /// When `origin` is given, clears the record only if it originated there.
  func clearLastRemoved(origin: ChairsideRemovalOrigin? = nil) {
    guard machine.lastRemoved != nil || lastRemoved != nil else { return }
    machine.clearLastRemoved(origin: origin)
    if lastRemoved != machine.lastRemoved {
      lastRemoved = machine.lastRemoved
    }
  }

  /// Sets the private question on a saved story.
  func updateQuestion(_ storyID: String, _ text: String) {
    guard let updated = machine.updateQuestion(storyID, text) else { return }
    questionDraft(for: storyID).text = updated
    store.scheduleStateWrite(machine.state)
  }

  /// Whether a story has a quiet nod.
  func hasNod(_ storyID: String) -> Bool { nods.contains(storyID) }

  /// Leaves a quiet nod, or takes it back.
  func toggleNod(_ storyID: String) { change { $0.toggleNod(storyID) } }

  /// Sets the note for the next visit.
  func updateVisitNote(_ text: String) {
    let before = machine.state.visitNote
    machine.updateVisitNote(text)
    let after = machine.state.visitNote
    guard after != before else { return }
    visitNoteDraft.text = after
    if before.isEmpty != after.isEmpty {
      updateVisitPrepExportAvailability()
    }
    store.scheduleStateWrite(machine.state)
  }

  /// Changes one or more comfort choices.
  func updateComfort(
    look: ChairsideReaderLook? = nil,
    textSize: ChairsideComfortSize? = nil,
    thumbSide: ChairsideThumbSide? = nil
  ) {
    change { $0.updateComfort(look: look, textSize: textSize, thumbSide: thumbSide) }
  }

  private func change(
    preferring preferredID: String? = nil,
    _ change: (inout ReaderStateMachine) -> Void
  ) {
    let before = stories.map(\.id)
    let story = openStory?.id
    change(&machine)
    syncSlices()
    let after = stories.map(\.id)
    if let preferredID, after.contains(preferredID) {
      deck = deck.jump(to: preferredID, in: after)
    } else {
      deck = deck.follow(from: before, to: after)
    }
    machine.setOpenStoryID(deck.marker(for: after))
    if openStory?.id != story { stopReading() }
    store.state = state
  }

  private func questionDraft(for storyID: String) -> NoteDraft {
    if let draft = questionNotes[storyID] { return draft }
    let draft = NoteDraft(text: machine.state.savedStory(storyID)?.question ?? "")
    questionNotes[storyID] = draft
    return draft
  }

  private func syncSlices() {
    let current = machine.state
    if edition != current.edition { edition = current.edition }
    let visible = machine.visibleStories
    if stories != visible { stories = visible }
    if filter != current.filter { filter = current.filter }
    if comfort != current.comfort { comfort = current.comfort }
    if nods != current.nods { nods = current.nods }

    let summaries = current.saved.map {
      SavedStorySummary(story: $0.story, savedOn: $0.savedOn, isRetracted: $0.isRetracted)
    }
    if savedStories != summaries {
      savedStories = summaries
      savedIDs = Set(summaries.map(\.id))
      retractedSavedIDs = Set(summaries.filter(\.isRetracted).map(\.id))
    }
    if lastRemoved != machine.lastRemoved {
      lastRemoved = machine.lastRemoved
    }

    let activeIDs = Set(current.saved.map(\.id))
    for saved in current.saved {
      if let draft = questionNotes[saved.id] {
        if draft.text != saved.question {
          draft.text = saved.question
        }
      } else {
        questionNotes[saved.id] = NoteDraft(text: saved.question)
      }
    }
    for id in questionNotes.keys where !activeIDs.contains(id) {
      questionNotes[id]?.text = ""
      questionNotes.removeValue(forKey: id)
    }
    if visitNoteDraft.text != current.visitNote {
      visitNoteDraft.text = current.visitNote
    }
    updateVisitPrepExportAvailability()
  }

  private func updateVisitPrepExportAvailability() {
    let available =
      !machine.state.visitNote.isEmpty
      || machine.state.saved.contains { !$0.isRetracted }
    if hasVisitPrepExport != available {
      hasVisitPrepExport = available
    }
  }

  // MARK: One story

  /// Whether the study notes of a story are open. A fold can hold on to it.
  subscript(hasOpenNotes storyID: String) -> Bool {
    get { openNotes.contains(storyID) }
    set {
      let wasOpen = openNotes.contains(storyID)
      guard newValue != wasOpen else { return }
      if newValue { openNotes.insert(storyID) } else { openNotes.remove(storyID) }
      if isReadingAloud(storyID) || isPausedReading(storyID) {
        stopReading()
      }
    }
  }

  /// Whether a story is actively being read aloud.
  func isReadingAloud(_ storyID: String) -> Bool { readingState == .speaking(storyID) }

  /// Whether reading aloud is paused on `storyID`.
  func isPausedReading(_ storyID: String) -> Bool { readingState == .paused(storyID) }

  /// Reads `story` aloud with whatever is open, or stops an active reading.
  func toggleListening(to story: ChairsideStory) {
    guard readingState == .idle else { return stopReading() }
    readingState = .speaking(story.id)
    let script = story.listenScript(
      withNotes: self[hasOpenNotes: story.id],
      isRetracted: state.savedStory(story.id)?.isRetracted ?? false)
    voice.read(script) { [weak self] in self?.readingState = .idle }
  }

  /// Pauses active speech at the current word.
  func pauseListening() {
    guard case .speaking(let storyID) = readingState else { return }
    readingState = .paused(storyID)
    voice.pause()
  }

  /// Resumes paused speech from where it stopped.
  func resumeListening() {
    guard case .paused(let storyID) = readingState else { return }
    readingState = .speaking(storyID)
    voice.resume()
  }

  /// Stops reading aloud and discards the current position.
  func stopReading() {
    guard readingState != .idle else { return }
    readingState = .idle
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
