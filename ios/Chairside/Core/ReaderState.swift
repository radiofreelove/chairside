import Foundation

/// How the reader likes to read.
///
/// Kept only on the device. A damaged or unknown choice falls back to the
/// device's own setting, and the other choices stay.
struct ComfortPreferences: Codable, Hashable, Sendable {
  /// Light, dark, or the same as the device.
  var look = ChairsideReaderLook.match

  /// An extra step of text size on top of the device's own.
  var textSize = ChairsideComfortSize.standard

  /// Where the main button sits.
  var thumbSide = ChairsideThumbSide.right

  private enum CodingKeys: String, CodingKey {
    case look
    case textSize = "text_size"
    case thumbSide = "thumb_side"
  }

  /// Creates preferences that follow the device.
  init() {}

  init(from decoder: any Decoder) throws {
    let fields = try decoder.container(keyedBy: CodingKeys.self)
    look = (try? fields.decode(ChairsideReaderLook.self, forKey: .look)) ?? .match
    textSize = (try? fields.decode(ChairsideComfortSize.self, forKey: .textSize)) ?? .standard
    thumbSide = (try? fields.decode(ChairsideThumbSide.self, forKey: .thumbSide)) ?? .right
  }
}

/// Which stories the reader wants to see.
struct StoryFilter: Hashable, Sendable {
  /// The chosen topics, in the order they were chosen. None means every topic.
  var topics: [CancerTag] = []

  /// Whether to show the reader's saved stories instead of the edition.
  var savedOnly = false

  /// Whether nothing is held back.
  var isEverything: Bool { topics.isEmpty && !savedOnly }

  /// The stories that this filter lets through.
  ///
  /// The topic for supportive care also matches any story marked as supportive
  /// care. When the reader asks for saved stories, the copies in `saved` show
  /// instead of `stories`.
  func stories(from stories: [ChairsideStory], saved: [SavedStory]) -> [ChairsideStory] {
    if savedOnly { return saved.map(\.story) }
    if topics.isEmpty { return stories }
    return stories.filter { story in
      topics.contains(story.cancerTag)
        || (story.isSupportiveCare && topics.contains(.supportiveCare))
    }
  }
}

/// Story counts for each choice in the topic filter sheet.
struct FilterCounts: Hashable, Sendable {
  /// The number of stories in the current edition.
  let all: Int

  /// The number of saved stories on the device.
  let saved: Int

  /// The number of stories matching each cancer topic, including
  /// `isSupportiveCare` overlap for `.supportiveCare`.
  let topics: [CancerTag: Int]

  /// Counts stories for `All Cancer Advances`, `Saved`, and every `CancerTag`.
  ///
  /// Each topic count uses the exact matching rule of `StoryFilter.stories`, so
  /// `.supportiveCare` includes stories tagged as supportive care or marked with
  /// `isSupportiveCare`.
  init(stories: [ChairsideStory], saved: [SavedStory]) {
    all = stories.count
    self.saved = saved.count
    var counts: [CancerTag: Int] = [:]
    for tag in CancerTag.allCases {
      counts[tag] = StoryFilter(topics: [tag]).stories(from: stories, saved: saved).count
    }
    topics = counts
  }

  /// The number of stories matching `topic`, or zero when absent.
  func count(for topic: CancerTag) -> Int {
    topics[topic] ?? 0
  }
}

extension ChairsideCopy {
  /// The accessible label of a filter toggle with its story count, such as
  /// `Breast, 2 stories` or `Lung, 0 stories`.
  static func filterCountAccessible(label: String, count: Int) -> String {
    count == 1
      ? filterCountAccessibleOne(label: label)
      : filterCountAccessibleMany(label: label, count: count)
  }

  /// The close button label on the filter sheet for `count` matching stories.
  static func filterDone(count: Int, savedOnly: Bool = false) -> String {
    switch count {
    case 0: savedOnly ? filterDoneSavedZero : filterDoneZero
    case 1: filterDoneOne
    default: filterDoneMany(count: count)
    }
  }
}

/// A story that the reader saved, copied in full so it stays readable after its
/// edition is gone.
///
/// The question is private. It leaves the device only when the reader shares or
/// prints the visit prep page.
struct SavedStory: Codable, Hashable, Identifiable, Sendable {
  /// The full story.
  var story: ChairsideStory

  /// The day the reader saved it.
  let savedOn: ChairsideDate

  /// The reader's private question, or empty text.
  var question = ""

  /// Whether a later edition withdrew the story.
  var isRetracted = false

  /// The id of the story.
  var id: String { story.id }

  private enum CodingKeys: String, CodingKey {
    case story
    case savedOn = "saved_on"
    case question
    case isRetracted = "is_retracted"
  }

  /// Saves a copy of `story`.
  init(story: ChairsideStory, savedOn: ChairsideDate) {
    self.story = story
    self.savedOn = savedOn
  }

  init(from decoder: any Decoder) throws {
    let fields = try decoder.container(keyedBy: CodingKeys.self)
    story = try fields.decode(ChairsideStory.self, forKey: .story)
    savedOn = try fields.date(.savedOn)
    question = try fields.optionalText(.question) ?? ""
    isRetracted = try fields.decode(Bool.self, forKey: .isRetracted)
  }

  func encode(to encoder: any Encoder) throws {
    var fields = encoder.container(keyedBy: CodingKeys.self)
    try fields.encode(story, forKey: .story)
    try fields.encode(savedOn.text, forKey: .savedOn)
    try fields.encode(question.isEmpty ? nil : question, forKey: .question)
    try fields.encode(isRetracted, forKey: .isRetracted)
  }

  /// The copy after `edition` arrived, with its corrections and retractions.
  func refreshed(by edition: ChairsideEdition) -> SavedStory {
    var copy = self
    if edition.retractedIDs.contains(id) {
      copy.isRetracted = true
    } else if let newer = edition.stories.first(where: { $0.id == id }),
      newer.updatedAt > story.updatedAt
    {
      copy.story = newer
    }
    return copy
  }

  /// The copy after an edition arrived, using pre-indexed retractions and stories.
  func refreshed(
    retractedIDs: Set<String>,
    storiesByID: [String: ChairsideStory]
  ) -> SavedStory {
    var copy = self
    if retractedIDs.contains(id) {
      copy.isRetracted = true
    } else if let newer = storiesByID[id], newer.updatedAt > story.updatedAt {
      copy.story = newer
    }
    return copy
  }
}

/// Everything the reader app remembers. None of it leaves the device.
///
/// The edition on screen is not part of the stored form. Its signed file is
/// cached on its own and checked again on every cold start.
struct ReaderState: Hashable, Sendable {
  /// The edition on screen, or nil before the first one arrives.
  var edition: ChairsideEdition?

  /// The newest edition this device has accepted.
  var watermark: EditionWatermark?

  /// Which stories to show.
  var filter = StoryFilter()

  /// Saved stories, newest first.
  var saved: [SavedStory] = []

  /// The ids of stories with a quiet nod, oldest first.
  var nods: [String] = []

  /// Private free text for the next visit.
  var visitNote = ""

  /// How the reader likes to read.
  var comfort = ComfortPreferences()

  /// The id of the open story, `EditionDeck.endOfEditionMarker` for the resting
  /// card, or nil for the first story.
  var openStoryID: String?

  /// The stories to show, after the reader's filter.
  var visibleStories: [ChairsideStory] {
    filter.stories(from: edition?.stories ?? [], saved: saved)
  }

  /// Story counts for `All Cancer Advances`, `Saved`, and each topic.
  var filterCounts: FilterCounts {
    FilterCounts(stories: edition?.stories ?? [], saved: saved)
  }

  /// The saved copy of the story with `id`, or nil.
  func savedStory(_ id: String) -> SavedStory? { saved.first { $0.id == id } }

  /// Whether removing the saved story with `storyID` needs confirmation first.
  ///
  /// Returns `true` when the saved copy has a non-empty private question or
  /// when the story is absent from `edition`, because removing it would lose
  /// the only local copy. Returns `false` when the story is not saved.
  func needsRemovalConfirmation(_ storyID: String) -> Bool {
    guard let item = savedStory(storyID) else { return false }
    if !item.question.isEmpty { return true }
    let inEdition = edition?.stories.contains { $0.id == storyID } ?? false
    return !inEdition
  }

  /// Whether everything that is written to settings matches `other`.
  func hasSamePersistedFields(as other: ReaderState) -> Bool {
    watermark == other.watermark
      && filter == other.filter
      && saved == other.saved
      && nods == other.nods
      && visitNote == other.visitNote
      && comfort == other.comfort
      && openStoryID == other.openStoryID
  }
}

extension ReaderState: Codable {
  private enum CodingKeys: String, CodingKey {
    case watermark
    case topics
    case savedOnly = "saved_only"
    case saved
    case nods
    case visitNote = "visit_note"
    case comfort
    case openStoryID = "open_story_id"
  }

  /// Reads the stored form.
  ///
  /// A damaged part is dropped and the rest is kept, so one bad value never
  /// costs a reader their other saved stories.
  init(from decoder: any Decoder) throws {
    self.init()
    let fields = try decoder.container(keyedBy: CodingKeys.self)
    watermark = try? fields.decode(EditionWatermark.self, forKey: .watermark)
    for topic in fields.wholeItems(.topics, of: CancerTag.self) where !filter.topics.contains(topic)
    {
      filter.topics.append(topic)
    }
    filter.savedOnly = (try? fields.decode(Bool.self, forKey: .savedOnly)) ?? false
    saved = fields.wholeItems(.saved, of: SavedStory.self)
    nods = fields.wholeItems(.nods, of: String.self)
      .filter { ChairsidePattern.matches($0, ChairsidePattern.uuid) }
    visitNote = (try? fields.decode(String.self, forKey: .visitNote)) ?? ""
    comfort = (try? fields.decode(ComfortPreferences.self, forKey: .comfort)) ?? comfort
    if let candidate = try? fields.decode(String.self, forKey: .openStoryID),
      candidate == EditionDeck.endOfEditionMarker
        || ChairsidePattern.matches(candidate, ChairsidePattern.uuid)
    {
      openStoryID = candidate
    }
  }

  func encode(to encoder: any Encoder) throws {
    var fields = encoder.container(keyedBy: CodingKeys.self)
    try fields.encode(watermark, forKey: .watermark)
    try fields.encode(filter.topics, forKey: .topics)
    try fields.encode(filter.savedOnly, forKey: .savedOnly)
    try fields.encode(saved, forKey: .saved)
    try fields.encode(nods, forKey: .nods)
    try fields.encode(visitNote, forKey: .visitNote)
    try fields.encode(comfort, forKey: .comfort)
    try fields.encode(openStoryID, forKey: .openStoryID)
  }
}

/// A value that reads as nothing, instead of an error, when it is damaged.
private struct Lenient<Value: Decodable>: Decodable {
  let value: Value?

  init(from decoder: any Decoder) {
    value = try? Value(from: decoder)
  }
}

extension KeyedDecodingContainer {
  /// The items of a list that can be read. Damaged ones are left out.
  fileprivate func wholeItems<Item: Decodable>(_ key: Key, of kind: Item.Type) -> [Item] {
    let items = try? decode([Lenient<Item>].self, forKey: key)
    return items?.compactMap(\.value) ?? []
  }
}
