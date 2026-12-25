import Foundation
import XCTest

@testable import Chairside

/// Replays every file in `test_vectors/`, exactly as `vectors_test.dart` does
/// in Dart.
///
/// Both languages read the same committed files, so a change in either one that
/// breaks the shared contract fails here or there.
final class ChairsideCoreParityTests: XCTestCase {
  func testEveryVectorFileIsKnownToThisTest() {
    let files = Bundle(for: Self.self).urls(forResourcesWithExtension: "json", subdirectory: nil)
    XCTAssertEqual(
      (files ?? []).map(\.lastPathComponent).sorted(),
      [
        "design_wcag_vectors.json",
        "ed25519_rfc8032.json",
        "edition_invalid_cases.json",
        "edition_retracted.json",
        "edition_valid_full.json",
        "reader_filter_visit_prep.json",
      ])
  }

  // MARK: ed25519_rfc8032.json

  func testSignaturesPassAndFailLikeInDart() throws {
    let cases = try VectorObject(file: "ed25519_rfc8032").objects("cases")
    let valid = try cases.filter { try $0.flag("valid") }.map { try $0.text("name") }
    for name in ["TEST 1", "TEST 2", "TEST 3", "TEST 1024", "TEST SHA(abc)"] {
      XCTAssertTrue(valid.contains { $0.contains(name) }, "\(name) is missing")
    }
    XCTAssertGreaterThan(cases.count - valid.count, 9)

    for item in cases {
      let name = try item.text("name")
      XCTAssertEqual(
        EditionVerifier.isSignature(
          try bytes(ofHex: item.text("signature")),
          for: try bytes(ofHex: item.text("message")),
          by: try bytes(ofHex: item.text("public_key"))),
        try item.flag("valid"), name)
    }
  }

  // MARK: edition_valid_full.json

  func testAValidEditionReadsBackFieldForField() throws {
    let file = try VectorObject(file: "edition_valid_full")
    let edition = try EditionVerifier.edition(
      from: file.json("envelope"), trustedKeys: file.trustedKeys(), now: file.moment("now"))
    XCTAssertEqual(try storedObject(edition), try file.object("edition").raw as NSDictionary)
    XCTAssertEqual(edition.stories.count, ChairsideLimits.maxStories)
  }

  func testStoriesUseTheSameWordsOnBothPlatforms() throws {
    let file = try VectorObject(file: "edition_valid_full")
    let edition = try JSONDecoder().decode(ChairsideEdition.self, from: file.json("edition"))
    let display = try file.object("display")
    XCTAssertEqual(edition.editionDate.editionText, try display.text("date"))

    let expected = try display.objects("stories")
    XCTAssertEqual(expected.count, edition.stories.count)
    for (index, (story, words)) in zip(edition.stories, expected).enumerated() {
      let certainty = ChairsideCertainty.of(story.evidenceStage, story.approvalPathway)
      XCTAssertEqual(
        ChairsideCopy.storyPosition(current: index + 1, total: edition.stories.count),
        try words.text("position"))
      XCTAssertEqual(certainty.text, try words.text("certainty"))
      XCTAssertEqual(
        ChairsideCopy.published(date: story.primarySource.publishedOn.longText),
        try words.text("published"))
      XCTAssertEqual(
        story.primarySource.citationLine(),
        try words.text("citation"))
      XCTAssertEqual(
        story.primarySource.citationLine(nonBreakingDots: true),
        try words.text("citation_non_breaking"))
      XCTAssertEqual(story.audit.line, try words.text("audit"))
      try assertComparison(in: story.whyItMatters, matches: words.raw["comparison"])
      XCTAssertEqual(
        story.listenScript(withNotes: false, isRetracted: false), try words.texts("listen"))
      XCTAssertEqual(
        story.listenScript(withNotes: true, isRetracted: false),
        try words.texts("listen_with_notes"))
      XCTAssertEqual(
        story.listenScript(withNotes: false, isRetracted: true),
        try words.texts("listen_retracted"))
    }
  }

  // MARK: edition_retracted.json

  func testRetractionsAndCorrectionsReachSavedCopies() throws {
    let file = try VectorObject(file: "edition_retracted")
    var machine = ReaderStateMachine(trustedKeys: try file.trustedKeys())
    try run(try file.objects("steps"), of: file, on: &machine)
    try assertState(of: machine, matches: file.object("expected"), "edition_retracted")
    XCTAssertTrue(machine.state.saved.contains { $0.isRetracted })
    XCTAssertTrue(machine.state.saved.contains { $0.story.correctionNote != nil })
  }

  // MARK: edition_invalid_cases.json

  func testEditionsAreRefusedForTheSameReasons() throws {
    let file = try VectorObject(file: "edition_invalid_cases")
    let cases = try file.objects("cases")
    let trustedKeys = try file.trustedKeys()
    XCTAssertEqual(
      Set(try cases.map { try $0.text("expected") }),
      Set(ChairsideEditionRejection.allCases.map(\.rawValue) + ["accepted"]))

    for item in cases {
      let name = try item.text("name")
      var start = ReaderState()
      if let watermark = item.raw["watermark"] {
        start.watermark = try JSONDecoder().decode(
          EditionWatermark.self, from: JSONSerialization.data(withJSONObject: watermark))
      }
      var machine = ReaderStateMachine(trustedKeys: trustedKeys, state: start)
      let now = try item.raw["now"] == nil ? file.moment("now") : item.moment("now")
      let bytes = try downloadedFile(item)
      let outcome: String
      do {
        try machine.verifyAndIngest(bytes, now: now)
        outcome = "accepted"
      } catch {
        outcome = error.rawValue
      }
      XCTAssertEqual(outcome, try item.text("expected"), name)
      XCTAssertEqual(machine.state.edition == nil, outcome != "accepted", name)
    }
  }

  // MARK: reader_filter_visit_prep.json

  func testReadersFilterSaveAndPrepareTheSameWay() throws {
    let file = try VectorObject(file: "reader_filter_visit_prep")
    let scenarios = try file.objects("scenarios")
    XCTAssertGreaterThan(scenarios.count, 10)
    for scenario in scenarios {
      var start = ReaderState()
      if let stored = scenario.raw["start"], !(stored is NSNull) {
        start = try JSONDecoder().decode(
          ReaderState.self, from: JSONSerialization.data(withJSONObject: stored))
      }
      var machine = ReaderStateMachine(trustedKeys: try file.trustedKeys(), state: start)
      try run(try scenario.objects("steps"), of: file, on: &machine)
      try assertState(
        of: machine, matches: scenario.object("expected"), scenario.text("name"))
    }
  }

  func testRemovalConfirmationMatchesDart() throws {
    let valid = try VectorObject(file: "edition_valid_full")
    let edition = try JSONDecoder().decode(ChairsideEdition.self, from: valid.json("edition"))
    let cases = try VectorObject(file: "reader_filter_visit_prep").objects("removal_confirmation")
    XCTAssertEqual(Set(try cases.map { try $0.flag("expected") }), [true, false])
    for item in cases {
      let name = try item.text("name")
      var state = try JSONDecoder().decode(
        ReaderState.self,
        from: JSONSerialization.data(withJSONObject: item.object("start").raw))
      if try item.flag("has_edition") {
        state.edition = edition
      }
      XCTAssertEqual(
        state.needsRemovalConfirmation(try item.text("story")),
        try item.flag("expected"),
        name)
    }
  }

  func testTypedTextIsCleanedTheSameWay() throws {
    let cases = try VectorObject(file: "reader_filter_visit_prep").objects("typed_text")
    XCTAssertFalse(cases.isEmpty)
    for item in cases {
      let input = try item.text("input")
      XCTAssertEqual(
        ReaderText.clean(input, limit: try item.integer("limit")),
        try item.text("expected"),
        input)
    }
  }

  func testEveryModelHasTheSameName() throws {
    let cases = try VectorObject(file: "reader_filter_visit_prep").objects("model_names")
    XCTAssertTrue(
      Set(try cases.map { try $0.text("id") }).isSuperset(of: chairsideModelNames.keys))
    for item in cases {
      XCTAssertEqual(ChairsideAuditStamp.modelName(try item.text("id")), try item.text("name"))
    }
  }

  func testTheSameComparisonsAreFound() throws {
    let cases = try VectorObject(file: "reader_filter_visit_prep").objects("comparisons")
    let found = cases.filter { !($0.raw["expected"] is NSNull) }
    XCTAssertFalse(found.isEmpty)
    XCTAssertLessThan(found.count, cases.count)
    for item in cases {
      try assertComparison(in: item.text("text"), matches: item.raw["expected"])
    }
  }

  func testDatesAreReadAndWrittenTheSameWay() throws {
    let file = try VectorObject(file: "reader_filter_visit_prep")
    let dates = try file.objects("dates")
    XCTAssertFalse(dates.isEmpty)
    for item in dates {
      let text = try item.text("date")
      let date = try XCTUnwrap(ChairsideDate(text), text)
      XCTAssertEqual(date.text, text)
      XCTAssertEqual(date.dayNumber, try item.integer("day_number"), text)
      XCTAssertEqual(ChairsideDate(dayNumber: date.dayNumber), date, text)
      XCTAssertEqual(date.weekday, try item.integer("weekday"), text)
      XCTAssertEqual(date.editionText, try item.text("edition"), text)
      XCTAssertEqual(date.longText, try item.text("long"), text)
    }
    for text in try file.texts("not_dates") {
      XCTAssertNil(ChairsideDate(text), text)
    }
    for item in try file.objects("timestamps") {
      let text = try item.text("text")
      let timestamp = try XCTUnwrap(ChairsideTimestamp(text), text)
      XCTAssertEqual(timestamp.secondsSince1970, try item.integer("seconds"), text)
      XCTAssertEqual(timestamp.text, text)
    }
    for text in try file.texts("not_timestamps") {
      XCTAssertNil(ChairsideTimestamp(text), text)
    }
  }

  func testPagesTurnTheSameWay() throws {
    for item in try VectorObject(file: "reader_filter_visit_prep").objects("deck") {
      var deck = EditionDeck(storyCount: try item.integer("stories"))
      for press in try item.texts("presses") {
        switch press {
        case "next": deck = deck.next()
        case "previous": deck = deck.previous()
        case "top": deck = deck.toTop()
        default: XCTFail("Unknown press: \(press)")
        }
      }
      if let count = item.raw["then_stories"] as? Int {
        deck = deck.withStoryCount(count)
      }
      let expected = try item.object("expected")
      XCTAssertEqual(deck.index, try expected.integer("page"), "\(item.raw)")
      XCTAssertEqual(deck.isAtEnd, try expected.flag("is_at_end"), "\(item.raw)")
      XCTAssertEqual(deck.canGoBack, try expected.flag("can_go_back"), "\(item.raw)")
    }
  }

  func testThePlaceInAnotherEditionIsTheSame() throws {
    let cases = try VectorObject(file: "reader_filter_visit_prep").objects("deck_follows")
    XCTAssertGreaterThan(cases.count, 5)
    for item in cases {
      let before = try item.texts("before")
      let after = try item.texts("after")
      let deck = EditionDeck(storyCount: before.count, index: try item.integer("page"))
        .follow(from: before, to: after)
      XCTAssertEqual(deck.storyCount, after.count, "\(item.raw)")
      XCTAssertEqual(deck.index, try item.integer("expected"), "\(item.raw)")
    }
  }

  func testTheRestoredPlaceInAnEditionIsTheSame() throws {
    let cases = try VectorObject(file: "reader_filter_visit_prep").objects("deck_restore")
    XCTAssertGreaterThan(cases.count, 4)
    for item in cases {
      let stories = try item.texts("stories")
      let deck = EditionDeck.restore(stories, openStoryID: item.optionalText("open_story_id"))
      XCTAssertEqual(deck.storyCount, stories.count, "\(item.raw)")
      XCTAssertEqual(deck.index, try item.integer("expected"), "\(item.raw)")
    }
  }

  func testJumpingToAStoryInTheDeckIsTheSame() throws {
    let cases = try VectorObject(file: "reader_filter_visit_prep").objects("deck_jumps")
    XCTAssertGreaterThan(cases.count, 3)
    for item in cases {
      let stories = try item.texts("stories")
      let deck = EditionDeck(storyCount: stories.count, index: try item.integer("page"))
        .jump(to: try item.text("target"), in: stories)
      let expected = try item.object("expected")
      XCTAssertEqual(deck.storyCount, try expected.integer("story_count"), "\(item.raw)")
      XCTAssertEqual(deck.index, try expected.integer("page"), "\(item.raw)")
      XCTAssertEqual(deck.isAtEnd, try expected.flag("is_at_end"), "\(item.raw)")
      XCTAssertEqual(deck.canGoBack, try expected.flag("can_go_back"), "\(item.raw)")
    }
  }

  func testEditionsAreAskedForAndCalledLateAtTheSameTimes() throws {
    let file = try VectorObject(file: "reader_filter_visit_prep")
    for item in try file.objects("refetch") {
      XCTAssertEqual(
        EditionTiming.shouldRefetch(
          cachedAt: item.optionalText("cached_at") == nil ? nil : try item.moment("cached_at"),
          now: try item.moment("now")),
        try item.flag("expected"),
        "\(item.raw)")
    }
    for item in try file.objects("stale") {
      XCTAssertEqual(
        EditionTiming.isStale(
          publishedAt: try XCTUnwrap(ChairsideTimestamp(item.text("published_at"))),
          now: try item.moment("now")),
        try item.flag("expected"),
        "\(item.raw)")
    }
  }

  func testTheSameCalmThingsAreSaidAboutAnEdition() throws {
    let valid = try VectorObject(file: "edition_valid_full")
    let edition = try JSONDecoder().decode(ChairsideEdition.self, from: valid.json("edition"))
    let cases = try VectorObject(file: "reader_filter_visit_prep").objects("edition_notices")
    XCTAssertEqual(
      Set(try cases.map { try $0.text("request") }), Set(EditionRequest.allCases.map(\.rawValue)))
    for item in cases {
      XCTAssertEqual(
        ReaderNotice.about(
          try item.flag("has_edition") ? edition : nil,
          after: try XCTUnwrap(EditionRequest(rawValue: item.text("request"))),
          now: try item.moment("now"),
          isManualRefresh: try item.flag("is_manual_refresh"))?.rawValue,
        item.optionalText("expected"),
        "\(item.raw)")
    }
  }

  func testTheSameCalmThingsAreSaidAboutAnEditionWithoutStories() throws {
    let file = try VectorObject(file: "reader_filter_visit_prep").object("empty_edition")
    var state = ReaderState()
    state.edition = try JSONDecoder().decode(ChairsideEdition.self, from: file.json("edition"))
    let cases = try file.objects("notices")
    XCTAssertEqual(
      Set(try cases.map { try $0.text("request") }), Set(EditionRequest.allCases.map(\.rawValue)))
    for item in cases {
      XCTAssertEqual(
        ReaderNotice.aboutEmptyPages(
          of: state, after: try XCTUnwrap(EditionRequest(rawValue: item.text("request"))),
          now: try item.moment("now"))?.rawValue,
        item.optionalText("expected"),
        "\(item.raw)")
    }
  }

  func testFilterCountsMatchDart() throws {
    let valid = try VectorObject(file: "edition_valid_full")
    let edition = try JSONDecoder().decode(ChairsideEdition.self, from: valid.json("edition"))
    let cases = try VectorObject(file: "reader_filter_visit_prep").objects("filter_counts")
    XCTAssertFalse(cases.isEmpty)
    for item in cases {
      let name = try item.text("name")
      let stories = try item.flag("is_empty_edition") ? [] : edition.stories
      let savedCount = try item.integer("saved_count")
      let saved = edition.stories.prefix(savedCount).map {
        SavedStory(story: $0, savedOn: edition.editionDate)
      }
      let counts = FilterCounts(stories: stories, saved: saved)
      let expected = try item.object("expected")
      XCTAssertEqual(counts.all, try expected.integer("all"), name)
      XCTAssertEqual(counts.saved, try expected.integer("saved"), name)
      let expectedTopics = try expected.object("topics")
      for tag in CancerTag.allCases {
        XCTAssertEqual(counts.count(for: tag), try expectedTopics.integer(tag.rawValue), name)
      }
    }
  }

  func testFilterCopyMatchesDart() throws {
    let cases = try VectorObject(file: "reader_filter_visit_prep").objects("filter_copy")
    XCTAssertFalse(cases.isEmpty)
    for item in cases {
      let label = try item.text("label")
      let count = try item.integer("count")
      let savedOnly = try item.flag("saved_only")
      XCTAssertEqual(ChairsideCopy.filterCount(label: label, count: count), try item.text("toggle"))
      XCTAssertEqual(
        ChairsideCopy.filterCountAccessible(label: label, count: count),
        try item.text("accessible"))
      XCTAssertEqual(
        ChairsideCopy.filterDone(count: count, savedOnly: savedOnly),
        try item.text("done"))
    }
  }

  func testSourceCitationsMatchDart() throws {
    let cases = try VectorObject(file: "reader_filter_visit_prep").objects("source_citations")
    XCTAssertFalse(cases.isEmpty)
    for item in cases {
      let name = try item.text("name")
      let source = try JSONDecoder().decode(
        ChairsidePrimarySource.self,
        from: JSONSerialization.data(withJSONObject: item.object("source").raw))
      XCTAssertEqual(source.identifiers.formattedValues, try item.texts("identifiers"), name)
      XCTAssertEqual(source.citationLine(), try item.text("citation"), name)
      XCTAssertEqual(
        source.citationLine(nonBreakingDots: true),
        try item.text("citation_non_breaking"),
        name)
    }
  }

  // MARK: design_wcag_vectors.json

  func testColorsHaveTheSameLightAndContrast() throws {
    let file = try VectorObject(file: "design_wcag_vectors")
    let luminance = try file.objects("luminance")
    XCTAssertGreaterThan(luminance.count, 20)
    for item in luminance {
      let color = try WcagColor(hex: item.text("color"))
      XCTAssertEqual(color.luminance, try item.number("luminance"), accuracy: 1e-12)
      XCTAssertEqual(color.passesBlueCeiling, try item.flag("passes_blue_ceiling"))
    }
    let contrast = try file.objects("contrast")
    XCTAssertGreaterThan(contrast.count, 40)
    for item in contrast {
      let ratio = try WcagColor(hex: item.text("over"))
        .contrast(with: WcagColor(hex: item.text("under")))
      XCTAssertEqual(ratio, try item.number("ratio"), accuracy: 1e-12)
      XCTAssertGreaterThanOrEqual(ratio, try item.number("least"), "\(item.raw)")
    }
  }

  func testTheSameNumbersStandAboveTheirBars() throws {
    let cases = try VectorObject(file: "design_wcag_vectors").objects("stacked_comparisons")
    XCTAssertEqual(Set(try cases.map { try $0.flag("expected") }), [true, false])
    for item in cases {
      XCTAssertEqual(
        ChairsideLayoutTokens.TextScale.stacksComparison(
          scale: try item.number("scale"), width: try item.number("width"),
          value: try item.number("value"), room: try item.number("room"),
          gap: try item.number("gap")),
        try item.flag("expected"), "\(item.raw)")
    }
  }

  func testTheAppHasTheCommittedPalettes() throws {
    let palettes = try VectorObject(file: "design_wcag_vectors").object("palettes")
    let looks: [String: ChairsidePalette] = [
      "daylight": .of(dark: false, highContrast: false),
      "evening": .of(dark: true, highContrast: false),
      "daylight_high_contrast": .of(dark: false, highContrast: true),
      "evening_high_contrast": .of(dark: true, highContrast: true),
    ]
    XCTAssertEqual(Set(palettes.raw.keys), Set(looks.keys))
    for (name, palette) in looks {
      let colors = Mirror(reflecting: palette).children.map { child in
        (child.label ?? "", String(format: "#%06X", child.value as? UInt32 ?? 0))
      }
      let expected: [String: String] = try palettes.value(name)
      XCTAssertEqual(Dictionary(uniqueKeysWithValues: colors), expected, name)
    }
  }

  func testTextGrowsAndRowsStackTheSameWay() throws {
    typealias Scale = ChairsideLayoutTokens.TextScale
    let styles: [String: ChairsideTypeStyle] = [
      "masthead": ChairsideType.masthead,
      "headline": ChairsideType.headline,
      "end_headline": ChairsideType.endHeadline,
      "sheet_title": ChairsideType.sheetTitle,
      "lead": ChairsideType.lead,
      "body": ChairsideType.body,
      "body_strong": ChairsideType.bodyStrong,
      "control": ChairsideType.control,
      "note": ChairsideType.note,
      "caption": ChairsideType.caption,
      "dock_label": ChairsideType.dockLabel,
      "dock_primary": ChairsideType.dockPrimary,
      "badge": ChairsideType.badge,
      "date": ChairsideType.date,
      "figure": ChairsideType.figure,
    ]
    let file = try VectorObject(file: "design_wcag_vectors")
    let cases = try file.objects("text_scale")
    XCTAssertTrue(try cases.contains { try $0.number("expected") == 3.1 })
    for item in cases {
      let comfort = try XCTUnwrap(ChairsideComfortSize(rawValue: item.text("comfort")))
      let width = try item.number("width")
      let scale = Scale.effective(device: try item.number("device"), comfort: comfort)
      XCTAssertEqual(scale, try item.number("expected"), accuracy: 1e-12)
      XCTAssertEqual(
        Scale.stacksRows(scale: scale, width: width), try item.flag("stacks_rows"), "\(item.raw)")
      XCTAssertEqual(
        DockLayout.fitting(width: width, scale: scale).rawValue, try item.text("dock"),
        "\(item.raw)")
      XCTAssertEqual(
        ChairsideLayoutTokens.Page.gutter(for: width), try item.number("gutter"), "\(item.raw)")
      let sizes = try item.object("sizes")
      XCTAssertEqual(Set(sizes.raw.keys), Set(styles.keys))
      for (name, style) in styles {
        XCTAssertEqual(
          Scale.pointSize(style.size, scale: scale), try sizes.number(name), accuracy: 1e-9, name)
      }
    }

    let words = try file.objects("fitted_text")
    XCTAssertGreaterThan(words.count, 4)
    for item in words {
      XCTAssertEqual(
        Scale.fittedSize(
          try item.number("size"), scale: try item.number("scale"),
          word: try item.number("word"), room: try item.number("room")),
        try item.number("expected"), accuracy: 1e-9, "\(item.raw)")
    }
  }

  func testEvidenceIsRatedTheSameWay() throws {
    let cases = try VectorObject(file: "design_wcag_vectors").objects("certainty")
    XCTAssertEqual(cases.count, EvidenceStage.allCases.count * ApprovalPathway.allCases.count)
    for item in cases {
      let stage = try XCTUnwrap(EvidenceStage(rawValue: item.text("stage")))
      let pathway = try XCTUnwrap(ApprovalPathway(rawValue: item.text("pathway")))
      let certainty = ChairsideCertainty.of(stage, pathway)
      XCTAssertEqual(certainty.steps, try item.integer("steps"))
      XCTAssertEqual(certainty.label, try item.text("label"))
    }
  }

  func testPanesHaveTheSameCorners() throws {
    let drawings = try VectorObject(file: "design_wcag_vectors").object("drawings")
    let rails = try drawings.objects("rails")
    XCTAssertTrue(
      Set(try rails.map { try $0.integer("total") }).isSuperset(of: [1, ChairsideLimits.maxStories]))
    for item in rails {
      let rail = RailDrawing(total: try item.integer("total"))
      XCTAssertEqual(rail.width, try item.number("width"), accuracy: 1e-9)
      XCTAssertEqual(RailDrawing.height, try item.number("height"))
      XCTAssertEqual(RailDrawing.wordShift, try item.number("word_shift"))
      assertPoints(rail.panes.flatMap(\.corners), match: try item.numbers("panes"))
      let mark = rail.mark(under: try item.integer("current"))
      assertPoints([mark.start, mark.end], match: try item.numbers("mark"))
    }

    let steps = try drawings.object("steps")
    XCTAssertEqual(StepsDrawing.width, try steps.number("width"), accuracy: 1e-9)
    XCTAssertEqual(StepsDrawing.height, try steps.number("height"))
    assertPoints(StepsDrawing.panes.flatMap(\.corners), match: try steps.numbers("panes"))

    let bars = try drawings.objects("bars")
    XCTAssertTrue(Set(try bars.map { try $0.number("share") }).isSuperset(of: [0, 1]))
    for item in bars {
      let bar = BarDrawing(length: try item.number("length"), share: try item.number("share"))
      assertPoints(bar.outline.corners, match: try item.numbers("outline"))
      assertPoints(bar.fill.corners, match: try item.numbers("fill"))
      assertPoints(bar.lines.flatMap { [$0.start, $0.end] }, match: try item.numbers("lines"))
    }
  }
}

// MARK: - Replaying the files

extension ChairsideCoreParityTests {
  /// The downloaded file of an invalid case. A large payload is described by its
  /// size, so the vector file itself stays small.
  private func downloadedFile(_ item: VectorObject) throws -> Data {
    if let size = item.raw["payload_size"] as? Int {
      return try JSONSerialization.data(withJSONObject: [
        "format": "chairside.signed-edition",
        "version": 1,
        "key_id": "2000-01",
        "payload": Data(count: size).base64EncodedString(),
        "signature": Data(count: 64).base64EncodedString(),
      ])
    }
    if let size = item.raw["file_size"] as? Int { return Data(count: size) }
    return Data(try item.text("file").utf8)
  }

  /// Does what a scenario says, one step after another.
  private func run(
    _ steps: [VectorObject], of file: VectorObject, on machine: inout ReaderStateMachine
  ) throws {
    for step in steps {
      switch try step.text("do") {
      case "open":
        try machine.verifyAndIngest(
          file.object("envelopes").json(step.text("envelope")), now: file.moment("now"))
      case "topic":
        machine.toggleTopic(try XCTUnwrap(CancerTag(rawValue: step.text("topic"))))
      case "everything":
        machine.showEverything()
      case "saved_only":
        machine.showSavedOnly()
      case "save":
        let origin = try step.optionalText("origin").map {
          try XCTUnwrap(ChairsideRemovalOrigin(rawValue: $0))
        } ?? .story
        machine.toggleSave(
          try step.text("story"), on: try XCTUnwrap(ChairsideDate(step.text("on"))),
          origin: origin)
      case "undo_remove":
        machine.undoRemove()
      case "clear_last_removed":
        let origin = try step.optionalText("origin").map {
          try XCTUnwrap(ChairsideRemovalOrigin(rawValue: $0))
        }
        machine.clearLastRemoved(origin: origin)
      case "question":
        machine.updateQuestion(try step.text("story"), try step.text("text"))
      case "nod":
        machine.toggleNod(try step.text("story"))
      case "nod_numbered":
        // Too many ids to list, so both languages build them the same way.
        for number in try step.integer("from")...step.integer("to") {
          machine.toggleNod(
            "00000000-0000-4000-8000-" + String(format: "%012d", number))
        }
      case "visit_note":
        machine.updateVisitNote(try step.text("text"))
      case "comfort":
        machine.updateComfort(
          look: step.optionalText("look").flatMap(ChairsideReaderLook.init(rawValue:)),
          textSize: step.optionalText("text_size").flatMap(ChairsideComfortSize.init(rawValue:)),
          thumbSide: step.optionalText("thumb_side").flatMap(ChairsideThumbSide.init(rawValue:)))
      case let other:
        XCTFail("Unknown step: \(other)")
      }
    }
  }

  private func assertState(
    of machine: ReaderStateMachine, matches expected: VectorObject, _ name: String
  ) throws {
    if let state = expected.raw["state"] as? NSDictionary {
      XCTAssertEqual(try storedObject(machine.state), state, name)
      let again = try JSONDecoder().decode(
        ReaderState.self, from: JSONEncoder().encode(machine.state))
      XCTAssertEqual(try storedObject(again), state, name)
    }
    XCTAssertEqual(machine.visibleStories.map(\.id), try expected.texts("visible"), name)
    let now = try SampleEditions().now()
    XCTAssertEqual(
      ReaderNotice.aboutEmptyPages(of: machine.state, after: .accepted, now: now)?.rawValue,
      expected.optionalText("notice"), name)
    XCTAssertEqual(
      ReaderNotice.aboutRetractedSaved(in: machine.state)?.rawValue,
      expected.optionalText("retracted_saved_notice"), name)
    if let count = expected.raw["nod_count"] as? Int {
      XCTAssertEqual(machine.state.nods.count, count, name)
      XCTAssertEqual(machine.state.nods.first, try expected.text("oldest_nod"), name)
    }
    if let text = expected.optionalText("today") {
      let today = try XCTUnwrap(ChairsideDate(text))
      let visit = VisitPrep(state: machine.state, today: today)
      XCTAssertEqual(visit.isEmpty, try expected.flag("visit_prep_is_empty"), name)
      XCTAssertEqual(visit.plainText, try expected.text("plain_text"), name)
      XCTAssertEqual(visit.printHTML, try expected.text("print_html"), name)
    }
  }

  private func assertComparison(in text: String, matches expected: Any?) throws {
    let found = NumberComparison(in: text)
    guard let expected, !(expected is NSNull) else {
      XCTAssertNil(found, text)
      return
    }
    let comparison = try XCTUnwrap(found, text)
    let sides = try VectorObject(expected)
    for (side, key) in [(comparison.first, "first"), (comparison.second, "second")] {
      let words = try sides.object(key)
      XCTAssertEqual(side.value, try words.text("value"), text)
      XCTAssertEqual(side.caption, try words.text("caption"), text)
      XCTAssertEqual(side.share, try words.number("share"), accuracy: 1e-12, text)
    }
  }

  private func assertPoints(
    _ points: [DrawingPoint], match numbers: [Double],
    file: StaticString = #filePath, line: UInt = #line
  ) {
    let drawn = points.flatMap { [Double($0.x), Double($0.y)] }
    XCTAssertEqual(drawn.count, numbers.count, file: file, line: line)
    for (value, expected) in zip(drawn, numbers) {
      XCTAssertEqual(value, expected, accuracy: 1e-9, file: file, line: line)
    }
  }
}
