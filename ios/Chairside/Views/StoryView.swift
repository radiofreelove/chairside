import SwiftUI
import UIKit

/// One story: what happened, what it means, and what to do with it.
///
/// Every part keeps its words on screen. No meaning rests on a color, a shape,
/// or a symbol alone.
struct StoryView: View {
  private typealias Space = ChairsideLayoutTokens.Space

  /// The story.
  let story: ChairsideStory

  /// What the reader has done with it.
  let model: ReaderModel

  /// Opens the meaning of a word.
  let openWord: @MainActor (ChairsideGlossaryItem) -> Void

  /// Builds the queued VoiceOver announcement spoken when a story is unsaved.
  static func removalAnnouncement(headline: String) -> NSAttributedString {
    EditionScreen.queuedAnnouncement(ChairsideCopy.visitRemoved(headline: headline))
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      StoryHeader(story: story)
      StoryRetractionBanner(storyID: story.id, model: model)
      if let note = story.correctionNote {
        LabeledParagraph(
          label: ChairsideCopy.correctionLabel, words: note, labelInk: .attention
        )
        .inside(top: Space.l)
      }
      StoryFindings(story: story)
      StoryGlossary(story: story, openWord: openWord)
      StoryActions(story: story, model: model)
        .inside(top: Space.xxl)
      StoryQuestionSection(storyID: story.id, model: model)
      ShadedPart {
        StudyNotes(story: story, model: model)
      }
      .padding(.top, Space.xxl)
      Words(ChairsideCopy.verificationFooter, ChairsideType.caption, .secondary)
        .inside(top: Space.xl)
    }
  }
}

/// The static heading, badge, and evidence steps of a story.
private struct StoryHeader: View {
  private typealias Space = ChairsideLayoutTokens.Space

  let story: ChairsideStory

  @Environment(\.theme) private var theme

  var body: some View {
    let certainty = ChairsideCertainty.of(story.evidenceStage, story.approvalPathway)
    VStack(alignment: .leading, spacing: 0) {
      WholeWords(story.badgeLine, ChairsideType.badge, .secondary, room: theme.textWidth)
        .inside(top: Space.xxl)
      WholeWords(story.headline, ChairsideType.headline, room: theme.textWidth)
        .accessibilityAddTraits(.isHeader)
        .accessibilityHeading(.h2)
        .inside(top: Space.m)
      WrappingRows(spacing: Space.m, rowSpacing: Space.xs) {
        EvidenceSteps(certainty: certainty)
        Words(certainty.text, ChairsideType.note, .secondary)
      }
      .inside(top: Space.l)
    }
  }
}

/// The static summary, comparison bars, and takeaways of a story.
private struct StoryFindings: View {
  private typealias Space = ChairsideLayoutTokens.Space

  let story: ChairsideStory

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Words(story.whyItMatters, ChairsideType.lead)
        .inside(top: Space.l)
      if let comparison = NumberComparison(in: story.whyItMatters) {
        ShadedPart { ComparisonBars(comparison: comparison) }
          .padding(.top, Space.xl)
      }
      ForEach(Array(story.keyTakeaways.enumerated()), id: \.offset) { index, takeaway in
        LabeledParagraph(label: takeaway.label, words: takeaway.text)
          .inside(top: index == 0 ? Space.xl : Space.m)
      }
    }
  }
}

/// Warns when a saved copy of a story was retracted in a later edition.
private struct StoryRetractionBanner: View {
  let storyID: String
  let model: ReaderModel

  var body: some View {
    if model.isRetracted(storyID) {
      Words(ChairsideCopy.retractedSaved, ChairsideType.bodyStrong, .attention)
        .inside(top: ChairsideLayoutTokens.Space.l)
    }
  }
}

/// Plain-language term capsules shown in layer one when a story has a glossary.
private struct StoryGlossary: View {
  private typealias Space = ChairsideLayoutTokens.Space

  let story: ChairsideStory
  let openWord: @MainActor (ChairsideGlossaryItem) -> Void

  @Environment(\.theme) private var theme

  var body: some View {
    if !story.glossary.isEmpty {
      WholeWords(ChairsideCopy.glossaryHeading, ChairsideType.bodyStrong, room: theme.textWidth)
        .accessibilityAddTraits(.isHeader)
        .accessibilityHeading(.h3)
        .inside(top: Space.xxl)
      CapsuleGroup {
        ForEach(story.glossary, id: \.self) { item in
          CapsuleButton(label: item.term, hint: ChairsideCopy.glossaryHint) { openWord(item) }
        }
      }
      .inside(top: Space.m)
    }
  }
}

/// Where assistive technology and keyboard focus move during story-page removal
/// confirmation.
enum StoryActionFocus: Hashable, Sendable {
  case save
  case keepSaved

  /// Focus target when inline removal confirmation opens.
  static func onRequestConfirmation() -> StoryActionFocus {
    .keepSaved
  }

  /// Focus target when inline removal confirmation is canceled.
  static func onCancelConfirmation() -> StoryActionFocus {
    .save
  }
}

/// Interactive listen, save, and nod buttons for a single story.
private struct StoryActions: View {
  let story: ChairsideStory
  let model: ReaderModel

  @Environment(\.accessibilityVoiceOverEnabled) private var hearsVoiceOver
  @AccessibilityFocusState private var focusedTarget: StoryActionFocus?
  @FocusState private var keyboardFocus: StoryActionFocus?
  @State private var focusGeneration = 0
  @State private var isConfirmingRemoval = false

  var body: some View {
    let isReading = model.isReadingAloud(story.id)
    let isPaused = model.isPausedReading(story.id)
    let isSaved = model.isSaved(story.id)
    let hasNod = model.hasNod(story.id)
    let showConfirm = isConfirmingRemoval && isSaved
    VStack(alignment: .leading, spacing: ChairsideLayoutTokens.Space.m) {
      CapsuleGroup {
        // VoiceOver reads the page itself. A second voice would talk over it.
        if !hearsVoiceOver {
          if isReading {
            CapsuleButton(
              label: ChairsideCopy.listenPause, isLit: true, hasCheckMark: false
            ) { model.pauseListening() }
            CapsuleButton(
              label: ChairsideCopy.listenOn, isLit: false, hasCheckMark: false
            ) { model.stopReading() }
          } else if isPaused {
            CapsuleButton(
              label: ChairsideCopy.listenResume, isLit: true, hasCheckMark: false
            ) { model.resumeListening() }
            CapsuleButton(
              label: ChairsideCopy.listenOn, isLit: false, hasCheckMark: false
            ) { model.stopReading() }
          } else {
            CapsuleButton(
              label: ChairsideCopy.listenOff, isLit: false, hasCheckMark: false
            ) { model.toggleListening(to: story) }
          }
        }
        CapsuleButton(
          label: isSaved ? ChairsideCopy.saveOn : ChairsideCopy.saveOff, isLit: isSaved
        ) {
          if model.needsRemovalConfirmation(story.id) {
            isConfirmingRemoval = true
            scheduleFocus(StoryActionFocus.onRequestConfirmation())
          } else {
            isConfirmingRemoval = false
            let wasSaved = isSaved
            model.toggleSave(story.id, origin: .story)
            if wasSaved {
              UIAccessibility.post(
                notification: .announcement,
                argument: StoryView.removalAnnouncement(headline: story.headline))
            }
          }
        }
        .focused($keyboardFocus, equals: .save)
        .accessibilityFocused($focusedTarget, equals: .save)
        .sensoryFeedback(.impact(weight: .light), trigger: isSaved)
        CapsuleButton(
          label: hasNod ? ChairsideCopy.nodOn : ChairsideCopy.nodOff, isLit: hasNod
        ) { model.toggleNod(story.id) }
        .sensoryFeedback(.impact(weight: .light), trigger: hasNod)
      }
      if showConfirm {
        RemovalConfirmation(
          hasQuestion: !(model.state.savedStory(story.id)?.question.isEmpty ?? true),
          keepFocusTarget: StoryActionFocus.keepSaved,
          focus: $focusedTarget,
          keyboardFocus: $keyboardFocus,
          onKeep: {
            isConfirmingRemoval = false
            scheduleFocus(StoryActionFocus.onCancelConfirmation())
          },
          onConfirm: {
            isConfirmingRemoval = false
            model.toggleSave(story.id, origin: .story)
            UIAccessibility.post(
              notification: .announcement,
              argument: StoryView.removalAnnouncement(headline: story.headline))
          })
      }
    }
    .onChange(of: story.id) {
      focusGeneration += 1
      isConfirmingRemoval = false
    }
    .onChange(of: isSaved) {
      if !isSaved {
        focusGeneration += 1
        isConfirmingRemoval = false
      }
    }
  }

  @MainActor
  private func scheduleFocus(_ target: StoryActionFocus) {
    focusGeneration += 1
    let handoff = focusGeneration
    Task { @MainActor in
      await Task.yield()
      guard focusGeneration == handoff else { return }
      focusedTarget = target
      keyboardFocus = target
    }
  }
}

/// Shows the private question field when `storyID` is saved, or a read-only
/// block when the saved story has been retracted.
private struct StoryQuestionSection: View {
  let storyID: String
  let model: ReaderModel

  var body: some View {
    if model.isSaved(storyID) {
      if model.isRetracted(storyID) {
        let question = model.question(for: storyID)
        if !question.isEmpty {
          RetractedQuestionBlock(question: question)
            .inside(top: ChairsideLayoutTokens.Space.xl)
        }
      } else {
        StoryQuestionField(storyID: storyID, model: model)
          .inside(top: ChairsideLayoutTokens.Space.xl)
      }
    }
  }
}

/// Read-only display of a private question saved before a story was retracted.
struct RetractedQuestionBlock: View {
  /// The saved question text.
  let question: String

  var body: some View {
    VStack(alignment: .leading, spacing: ChairsideLayoutTokens.Space.xs) {
      Words(ChairsideCopy.retractedQuestionLabel, ChairsideType.note, .secondary)
      Words(question, ChairsideType.body)
    }
  }
}

/// Observes only one story's private question so typing stays local to the field.
struct StoryQuestionField: View {
  /// The id of the saved story.
  let storyID: String

  /// The model holding the isolated question draft.
  let model: ReaderModel

  /// An optional accessible name that includes the story headline.
  let accessibilityLabel: String?

  /// Creates a question field bound to `storyID`.
  init(storyID: String, model: ReaderModel, accessibilityLabel: String? = nil) {
    self.storyID = storyID
    self.model = model
    self.accessibilityLabel = accessibilityLabel
  }

  var body: some View {
    PrivateField(
      label: ChairsideCopy.privateNoteLabel,
      accessibilityLabel: accessibilityLabel,
      text: model.question(for: storyID),
      limit: ChairsideLimits.maxQuestionLength, showsCount: true
    ) { model.updateQuestion(storyID, $0) }
  }
}

/// The second layer of a story, folded away until the reader wants it.
struct StudyNotes: View {
  private typealias Space = ChairsideLayoutTokens.Space

  /// The story.
  let story: ChairsideStory

  /// Remembers whether the notes are open, for the voice that reads aloud and
  /// for a reader who turns back to this page.
  @Bindable var model: ReaderModel

  @Environment(\.theme) private var theme

  var body: some View {
    DisclosureGroup(isExpanded: $model[hasOpenNotes: story.id]) {
      notes
    } label: {
      CapsuleFace(
        label: ChairsideCopy.layerTwoToggle, isUnfolded: model[hasOpenNotes: story.id])
    }
    .disclosureGroupStyle(FoldStyle())
  }

  private var notes: some View {
    VStack(alignment: .leading, spacing: 0) {
      heading(ChairsideCopy.howItWorks)
      Words(story.howItWorks, ChairsideType.body)
      heading(ChairsideCopy.whatsMissing)
      Words(story.whatsMissing, ChairsideType.body)
      heading(ChairsideCopy.sourceHeading)
      source
    }
  }

  @ViewBuilder
  private var source: some View {
    let source = story.primarySource
    Words(source.title, ChairsideType.body)
    Words(source.citationLine(nonBreakingDots: true), ChairsideType.caption, .secondary)
      .padding(.top, Space.xs)
    if let credit = source.credit {
      Words(credit, ChairsideType.caption, .secondary)
    }
    CapsuleGroup {
      CapsuleLink(label: ChairsideCopy.sourceLink, address: source.url)
    }
    .padding(.top, Space.m)
    Words(story.audit.line, ChairsideType.caption, .secondary)
      .padding(.top, Space.xl)
  }

  private func heading(_ words: String) -> some View {
    WholeWords(words, ChairsideType.bodyStrong, room: theme.textWidth)
      .accessibilityAddTraits(.isHeader)
      .accessibilityHeading(.h3)
      .padding(.top, Space.xxl)
      .padding(.bottom, Space.xs)
  }
}

/// A capsule that opens the part under it and folds it away again.
///
/// Assistive technology meets a button that says whether the part is open. The
/// system's own disclosure control would be plain text to VoiceOver here, and
/// would not answer.
private struct FoldStyle: DisclosureGroupStyle {
  func makeBody(configuration: Configuration) -> some View {
    Fold(configuration: configuration)
  }
}

private struct Fold: View {
  let configuration: DisclosureGroupStyleConfiguration

  @Environment(\.theme) private var theme

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Button {
        withAnimation(theme.animation(ChairsideLayoutTokens.Motion.unfold)) {
          configuration.isExpanded.toggle()
        }
      } label: {
        configuration.label
      }
      .buttonStyle(PressStyle())
      .accessibilityValue(
        configuration.isExpanded ? ChairsideCopy.layerTwoOpen : ChairsideCopy.layerTwoClosed)
      if configuration.isExpanded {
        configuration.content
          .transition(.opacity)
      }
    }
  }
}

/// A part of the sheet on the shaded side of the crease, from edge to edge.
struct ShadedPart<Content: View>: View {
  @ViewBuilder let content: Content

  @Environment(\.theme) private var theme

  var body: some View {
    VStack(alignment: .leading, spacing: 0) { content }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, theme.gutter)
      .padding(.vertical, ChairsideLayoutTokens.Space.xl)
      .background(Color(token: theme.palette.inset))
  }
}

private struct Inside: ViewModifier {
  let top: Double

  @Environment(\.theme) private var theme

  func body(content: Content) -> some View {
    content
      .padding(.top, top)
      .padding(.horizontal, theme.gutter)
  }
}

extension View {
  /// Keeps a view inside the margins of the sheet, with `top` points above it.
  func inside(top: Double) -> some View { modifier(Inside(top: top)) }
}
