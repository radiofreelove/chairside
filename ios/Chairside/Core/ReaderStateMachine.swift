import Foundation

/// A saved story removed during this session, kept in memory for undo.
struct RemovedSavedStory: Hashable, Sendable {
  /// The saved story snapshot, including its question and retraction flag.
  let saved: SavedStory

  /// The position in `ReaderState.saved` before removal.
  let index: Int

  /// The surface where the story was removed.
  let origin: ChairsideRemovalOrigin

  /// Creates a record of `saved` removed from `index` on `origin`.
  init(saved: SavedStory, index: Int, origin: ChairsideRemovalOrigin = .story) {
    self.saved = saved
    self.index = index
    self.origin = origin
  }
}

/// The whole behavior of the reader app, without a screen or a network.
///
/// This is the Swift twin of `ReaderStateMachine` in `chairside_core`. The
/// shared test vectors hold the two together. It is a plain value, so it can
/// cross between actors, and a screen can compare the state before and after.
struct ReaderStateMachine: Sendable {
  /// The public keys that may sign an edition, by key id.
  let trustedKeys: [String: Data]

  /// What the app remembers now.
  private(set) var state: ReaderState

  /// The most recently removed saved story in this session, or nil.
  private(set) var lastRemoved: RemovedSavedStory?

  /// Creates a machine that trusts `trustedKeys` and starts from `state`.
  init(trustedKeys: [String: Data], state: ReaderState = ReaderState()) {
    self.trustedKeys = trustedKeys
    self.state = state
  }

  /// The stories to show, after the reader's filter.
  var visibleStories: [ChairsideStory] { state.visibleStories }

  /// Checks a signed edition file and takes it in.
  mutating func verifyAndIngest(
    _ file: Data, now: Date
  ) throws(ChairsideEditionRejection) {
    try ingest(EditionVerifier.edition(from: file, trustedKeys: trustedKeys, now: now))
  }

  /// Takes in an edition whose signature was checked.
  ///
  /// Nothing changes when it is older than one this device already accepted.
  /// Saved copies receive its corrections and retractions.
  mutating func ingest(_ edition: ChairsideEdition) throws(ChairsideEditionRejection) {
    let incoming = EditionWatermark(of: edition)
    guard WatermarkGuard.accepts(incoming, after: state.watermark) else { throw .rolledBack }
    state.edition = edition
    state.watermark = incoming
    if !state.saved.isEmpty {
      let retractedIDs = Set(edition.retractedIDs)
      let storiesByID = Dictionary(
        edition.stories.map { ($0.id, $0) },
        uniquingKeysWith: { first, _ in first })
      state.saved = state.saved.map {
        $0.refreshed(retractedIDs: retractedIDs, storiesByID: storiesByID)
      }
      if let removed = lastRemoved {
        lastRemoved = RemovedSavedStory(
          saved: removed.saved.refreshed(retractedIDs: retractedIDs, storiesByID: storiesByID),
          index: removed.index,
          origin: removed.origin)
      }
    } else if let removed = lastRemoved {
      lastRemoved = RemovedSavedStory(
        saved: removed.saved.refreshed(by: edition),
        index: removed.index,
        origin: removed.origin)
    }
  }

  /// Adds or removes `topic` from the filter.
  mutating func toggleTopic(_ topic: CancerTag) {
    var topics = state.filter.topics
    if let index = topics.firstIndex(of: topic) {
      topics.remove(at: index)
    } else {
      topics.append(topic)
    }
    state.filter = StoryFilter(topics: topics)
    state.openStoryID = nil
  }

  /// Shows every story in the edition.
  mutating func showEverything() {
    state.filter = StoryFilter()
    state.openStoryID = nil
  }

  /// Shows the reader's saved stories.
  mutating func showSavedOnly() {
    state.filter = StoryFilter(savedOnly: true)
    state.openStoryID = nil
  }

  /// Remembers the open story id or `EditionDeck.endOfEditionMarker`, or clears it.
  mutating func setOpenStoryID(_ id: String?) {
    if let id,
      id == EditionDeck.endOfEditionMarker || ChairsidePattern.matches(id, ChairsidePattern.uuid)
    {
      state.openStoryID = id
    } else {
      state.openStoryID = nil
    }
  }

  /// Saves the story with `storyID`, or removes it with its question.
  mutating func toggleSave(
    _ storyID: String, on day: ChairsideDate, origin: ChairsideRemovalOrigin = .story
  ) {
    if let existingIndex = state.saved.firstIndex(where: { $0.id == storyID }) {
      lastRemoved = RemovedSavedStory(
        saved: state.saved[existingIndex], index: existingIndex, origin: origin)
      state.saved.remove(at: existingIndex)
    } else if let story = state.edition?.stories.first(where: { $0.id == storyID }) {
      if lastRemoved?.saved.id == storyID {
        lastRemoved = nil
      }
      state.saved.insert(SavedStory(story: story, savedOn: day), at: 0)
    }
  }

  /// Restores the most recently removed saved story to its previous position.
  ///
  /// Does nothing when no removal is held in memory.
  mutating func undoRemove() {
    guard let removed = lastRemoved else { return }
    lastRemoved = nil
    guard state.savedStory(removed.saved.id) == nil else { return }
    let target = min(max(removed.index, 0), state.saved.count)
    state.saved.insert(removed.saved, at: target)
  }

  /// Clears the in-memory undo record for the last removed saved story.
  ///
  /// When `origin` is given, clears the record only if it originated there.
  mutating func clearLastRemoved(origin: ChairsideRemovalOrigin? = nil) {
    if let origin, lastRemoved?.origin != origin { return }
    lastRemoved = nil
  }

  /// Sets the private question on a saved story.
  ///
  /// Keeps the first 280 characters. Returns the cleaned question when it
  /// changed, or `nil` when the story is not saved or its question is already
  /// identical.
  @discardableResult
  mutating func updateQuestion(_ storyID: String, _ text: String) -> String? {
    guard let index = state.saved.firstIndex(where: { $0.id == storyID }) else { return nil }
    let question = ReaderText.clean(text, limit: ChairsideLimits.maxQuestionLength)
    guard state.saved[index].question != question else { return nil }
    state.saved[index].question = question
    return question
  }

  /// Leaves a quiet nod on a story, or takes it back.
  ///
  /// Only the newest 500 stay.
  mutating func toggleNod(_ storyID: String) {
    if let index = state.nods.firstIndex(of: storyID) {
      state.nods.remove(at: index)
    } else {
      state.nods.append(storyID)
    }
    state.nods = Array(state.nods.suffix(ChairsideLimits.maxNods))
  }

  /// Sets the private text for the next visit.
  mutating func updateVisitNote(_ text: String) {
    state.visitNote = ReaderText.clean(text, limit: ChairsideLimits.maxVisitNoteLength)
  }

  /// Changes one or more comfort choices.
  mutating func updateComfort(
    look: ChairsideReaderLook? = nil,
    textSize: ChairsideComfortSize? = nil,
    thumbSide: ChairsideThumbSide? = nil
  ) {
    if let look { state.comfort.look = look }
    if let textSize { state.comfort.textSize = textSize }
    if let thumbSide { state.comfort.thumbSide = thumbSide }
  }
}

/// Rules for text that a reader types.
enum ReaderText {
  /// Cleans `text` and keeps its first `limit` characters.
  ///
  /// Line endings become `\n`, and other control characters except tabs are
  /// removed. Characters are Unicode scalar values, as they are in Dart.
  static func clean(_ text: String, limit: Int) -> String {
    var clean = String.UnicodeScalarView()
    var count = 0
    var followsReturn = false
    for scalar in text.unicodeScalars {
      let isSecondHalf = followsReturn && scalar == "\n"
      followsReturn = scalar == "\r"
      if isSecondHalf || count == limit { continue }
      switch scalar.value {
      case 0x0D: clean.append("\n")
      case 0x00...0x08, 0x0B...0x1F, 0x7F: continue
      default: clean.append(scalar)
      }
      count += 1
    }
    return String(clean)
  }

  /// How many characters `text` has, counted the way that `clean` counts them.
  static func length(of text: String) -> Int { text.unicodeScalars.count }
}
