import SwiftUI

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

  @Environment(\.theme) private var theme
  @Environment(\.accessibilityVoiceOverEnabled) private var hearsVoiceOver

  var body: some View {
    let saved = model.state.savedStory(story.id)
    VStack(alignment: .leading, spacing: 0) {
      title
      if saved?.isRetracted ?? false {
        Words(ChairsideCopy.retractedSaved, ChairsideType.bodyStrong, .attention)
          .inside(top: Space.l)
      }
      if let note = story.correctionNote {
        LabeledParagraph(
          label: ChairsideCopy.correctionLabel, words: note, labelInk: .attention
        )
        .inside(top: Space.l)
      }
      findings
      actions(isSaved: saved != nil)
        .inside(top: Space.xxl)
      if let saved {
        PrivateField(
          label: ChairsideCopy.privateNoteLabel, text: saved.question,
          limit: ChairsideLimits.maxQuestionLength, showsCount: true
        ) { model.updateQuestion(story.id, $0) }
        .inside(top: Space.xl)
      }
      ShadedPart {
        StudyNotes(story: story, model: model, openWord: openWord)
      }
      .padding(.top, Space.xxl)
      Words(ChairsideCopy.verificationFooter, ChairsideType.caption, .secondary)
        .inside(top: Space.xl)
    }
  }

  @ViewBuilder
  private var title: some View {
    let certainty = ChairsideCertainty.of(story.evidenceStage, story.approvalPathway)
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

  @ViewBuilder
  private var findings: some View {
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

  private func actions(isSaved: Bool) -> some View {
    let isReading = model.isReadingAloud(story.id)
    let hasNod = model.hasNod(story.id)
    return CapsuleGroup {
      // VoiceOver reads the page itself. A second voice would talk over it.
      if !hearsVoiceOver {
        CapsuleButton(
          label: isReading ? ChairsideCopy.listenOn : ChairsideCopy.listenOff,
          isLit: isReading, hasCheckMark: false
        ) { model.toggleListening(to: story) }
      }
      CapsuleButton(
        label: isSaved ? ChairsideCopy.saveOn : ChairsideCopy.saveOff, isLit: isSaved
      ) { model.toggleSave(story.id) }
      .sensoryFeedback(.impact(weight: .light), trigger: isSaved)
      CapsuleButton(
        label: hasNod ? ChairsideCopy.nodOn : ChairsideCopy.nodOff, isLit: hasNod
      ) { model.toggleNod(story.id) }
      .sensoryFeedback(.impact(weight: .light), trigger: hasNod)
    }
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

  /// Opens the meaning of a word.
  let openWord: @MainActor (ChairsideGlossaryItem) -> Void

  @Environment(\.theme) private var theme

  var body: some View {
    DisclosureGroup(isExpanded: $model[hasOpenNotes: story.id]) {
      notes
    } label: {
      Text(verbatim: ChairsideCopy.layerTwoToggle)
    }
    .disclosureGroupStyle(FoldStyle())
  }

  private var notes: some View {
    VStack(alignment: .leading, spacing: 0) {
      heading(ChairsideCopy.howItWorks)
      Words(story.howItWorks, ChairsideType.body)
      heading(ChairsideCopy.whatsMissing)
      Words(story.whatsMissing, ChairsideType.body)
      if !story.glossary.isEmpty {
        heading(ChairsideCopy.glossaryHeading)
        CapsuleGroup {
          ForEach(story.glossary, id: \.self) { item in
            CapsuleButton(label: item.term, hint: ChairsideCopy.glossaryHint) { openWord(item) }
          }
        }
        .padding(.top, Space.s)
      }
      heading(ChairsideCopy.sourceHeading)
      source
    }
  }

  @ViewBuilder
  private var source: some View {
    let source = story.primarySource
    let published = ChairsideCopy.published(date: source.publishedOn.longText)
    Words(source.title, ChairsideType.body)
    Words("\(source.publisher). \(published).", ChairsideType.caption, .secondary)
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
/// Assistive technology meets the system's own disclosure control, which says
/// whether the part is open.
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
        CapsuleFace(
          label: ChairsideCopy.layerTwoToggle, isUnfolded: configuration.isExpanded)
      }
      .buttonStyle(PressStyle())
      .accessibilityRepresentation {
        DisclosureGroup(isExpanded: configuration.$isExpanded) {
          EmptyView()
        } label: {
          // By itself only the words would answer a finger that explores.
          configuration.label
            .frame(
              maxWidth: .infinity, minHeight: ChairsideLayoutTokens.Target.primaryHeight,
              maxHeight: .infinity, alignment: .leading
            )
            .contentShape(.accessibility, Rectangle())
        }
        .disclosureGroupStyle(.automatic)
        .accessibilityAddTraits(.isButton)
      }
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
