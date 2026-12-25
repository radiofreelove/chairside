import SwiftUI
import UIKit

/// A sheet that can be open.
enum OpenSheet: Hashable, Identifiable {
  case filter
  case comfort
  case visitPrep
  case about
  case word(ChairsideGlossaryItem)

  var id: OpenSheet { self }
}

/// The sheet that `sheet` names.
struct SheetView: View {
  let sheet: OpenSheet
  let model: ReaderModel
  var onJumpToStory: @MainActor (String) -> Void = { _ in }

  var body: some View {
    switch sheet {
    case .filter: FilterSheet(model: model)
    case .comfort: ComfortSheet(model: model)
    case .visitPrep: VisitPrepSheet(model: model, onJumpToStory: onJumpToStory)
    case .about: AboutSheet()
    case .word(let item):
      ReaderSheet(title: item.term) { Words(item.definition, ChairsideType.body) }
    }
  }
}

/// A heading inside a sheet.
private struct SheetHeading: View {
  let words: String

  @Environment(\.theme) private var theme

  var body: some View {
    WholeWords(words, ChairsideType.bodyStrong, room: theme.textWidth)
      .accessibilityAddTraits(.isHeader)
      .accessibilityHeading(.h2)
  }
}

/// Chooses which topics to see. The choice stays on the device.
private struct FilterSheet: View {
  @Bindable var model: ReaderModel

  var body: some View {
    let counts = model.filterCounts
    let matchCount = model.stories.count
    ReaderSheet(
      title: ChairsideCopy.filterTitle,
      closeLabel: ChairsideCopy.filterDone(count: matchCount, savedOnly: model.filter.savedOnly)
    ) {
      Words(ChairsideCopy.filterIntro, ChairsideType.note)
      CapsuleGroup {
        CapsuleToggle(
          label: ChairsideCopy.filterCount(label: ChairsideCopy.filterAll, count: counts.all),
          accessibilityLabel: ChairsideCopy.filterCountAccessible(
            label: ChairsideCopy.filterAll, count: counts.all),
          isOn: $model[shows: .everything])
        CapsuleToggle(
          label: ChairsideCopy.filterCount(label: ChairsideCopy.filterSaved, count: counts.saved),
          accessibilityLabel: ChairsideCopy.filterCountAccessible(
            label: ChairsideCopy.filterSaved, count: counts.saved),
          isOn: $model[shows: .saved])
        ForEach(CancerTag.allCases, id: \.self) { topic in
          let count = counts.count(for: topic)
          CapsuleToggle(
            label: ChairsideCopy.filterCount(label: topic.rawValue, count: count),
            accessibilityLabel: ChairsideCopy.filterCountAccessible(
              label: topic.rawValue, count: count),
            isOn: $model[shows: .topic(topic)])
        }
      }
    }
  }
}

/// Changes the look, the text size, and the side of the main button.
private struct ComfortSheet: View {
  let model: ReaderModel

  var body: some View {
    let comfort = model.comfort
    ReaderSheet(title: ChairsideCopy.comfortTitle) {
      Choices(
        title: ChairsideCopy.comfortLook, chosen: comfort.look,
        names: [
          (.match, ChairsideCopy.lookMatch), (.daylight, ChairsideCopy.lookDaylight),
          (.evening, ChairsideCopy.lookEvening),
        ]
      ) { model.updateComfort(look: $0) }
      Choices(
        title: ChairsideCopy.comfortText, chosen: comfort.textSize,
        names: [
          (.standard, ChairsideCopy.textStandard), (.larger, ChairsideCopy.textLarger),
          (.largest, ChairsideCopy.textLargest),
        ]
      ) { model.updateComfort(textSize: $0) }
      Choices(
        title: ChairsideCopy.comfortHand, chosen: comfort.thumbSide,
        names: [(.right, ChairsideCopy.handRight), (.left, ChairsideCopy.handLeft)]
      ) { model.updateComfort(thumbSide: $0) }
    }
  }
}

/// One question with one answer.
private struct Choices<Value: Hashable>: View {
  let title: String
  let chosen: Value
  let names: [(value: Value, name: String)]
  let choose: @MainActor (Value) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: ChairsideLayoutTokens.Space.s) {
      SheetHeading(words: title)
      CapsuleGroup {
        ForEach(names, id: \.value) { value, name in
          CapsuleButton(label: name, isLit: value == chosen) { choose(value) }
            .accessibilityAddTraits(value == chosen ? .isSelected : [])
        }
      }
    }
  }
}

/// Where assistive technology and keyboard focus move during saved-story
/// confirmation, removal, and undo in Visit prep.
private enum VisitPrepFocus: Hashable, Sendable {
  case story(String)
  case keepSaved(String)
  case remove(String)
  case empty
}

/// Inline confirmation shown before removing a saved story with a question
/// or from an earlier edition.
struct RemovalConfirmation<FocusValue: Hashable>: View {
  let hasQuestion: Bool
  let focus: AccessibilityFocusState<FocusValue?>.Binding
  let keyboardFocus: FocusState<FocusValue?>.Binding
  let keepFocusTarget: FocusValue
  let onKeep: @MainActor () -> Void
  let onConfirm: @MainActor () -> Void

  private var prompt: String {
    hasQuestion
      ? ChairsideCopy.visitRemoveConfirmQuestion
      : ChairsideCopy.visitRemoveConfirmPrior
  }

  var body: some View {
    VStack(alignment: .leading, spacing: ChairsideLayoutTokens.Space.m) {
      Words(prompt, ChairsideType.bodyStrong, .attention)
      CapsuleGroup {
        CapsuleButton(label: ChairsideCopy.visitKeepSaved, action: onKeep)
          .focused(keyboardFocus, equals: keepFocusTarget)
          .accessibilityFocused(focus, equals: keepFocusTarget)
        CapsuleButton(
          label: ChairsideCopy.visitConfirmRemove, isAttention: true, action: onConfirm)
      }
    }
    .onAppear {
      UIAccessibility.post(
        notification: .announcement,
        argument: EditionScreen.queuedAnnouncement(prompt))
    }
  }
}

/// Non-expiring inline undo bar shown after a saved story is removed.
struct UndoRemovalBar: View {
  private typealias Tokens = ChairsideLayoutTokens

  /// Headline of the removed story, used for VoiceOver removal and restoration
  /// announcements.
  let headline: String

  /// Restores the most recently removed saved story.
  let onUndo: @MainActor () -> Void

  @Environment(\.theme) private var theme

  var body: some View {
    Group {
      if theme.stacksRows {
        VStack(alignment: .leading, spacing: Tokens.Space.s) {
          Words(ChairsideCopy.visitUndoNotice, ChairsideType.note)
          CapsuleButton(label: ChairsideCopy.visitUndo, action: performUndo)
        }
      } else {
        HStack(spacing: Tokens.Space.m) {
          Words(ChairsideCopy.visitUndoNotice, ChairsideType.note)
            .frame(maxWidth: .infinity, alignment: .leading)
          CapsuleButton(label: ChairsideCopy.visitUndo, action: performUndo)
        }
      }
    }
    .padding(.horizontal, Tokens.Space.l)
    .padding(.vertical, Tokens.Space.m)
    .background(
      Color(token: theme.palette.inset), in: RoundedRectangle(cornerRadius: Tokens.Radius.paper))
    .environment(\.theme, themeOnBar)
    .onChange(of: headline, initial: true) { _, removedHeadline in
      UIAccessibility.post(
        notification: .announcement,
        argument: EditionScreen.queuedAnnouncement(
          ChairsideCopy.visitRemoved(headline: removedHeadline)))
    }
  }

  @MainActor
  private func performUndo() {
    let restoredHeadline = headline
    onUndo()
    UIAccessibility.post(
      notification: .announcement,
      argument: EditionScreen.queuedAnnouncement(
        ChairsideCopy.visitRestored(headline: restoredHeadline)))
  }

  private var themeOnBar: ChairsideTheme {
    var copy = theme
    copy.cardMargin = Tokens.Space.l
    return copy
  }
}

/// Inline undo bar shared by story, notice, and resting pages.
///
/// Hidden while a modal sheet covers the screen so background pages never show
/// a duplicate active undo control behind Visit prep.
struct InlineUndoSection: View {
  let model: ReaderModel
  var isVisible = true
  var top = ChairsideLayoutTokens.Space.m

  /// Optional callback run right after undo restores the removed story.
  var onAfterUndo: @MainActor () -> Void = {}

  var body: some View {
    if isVisible, let removed = model.lastRemoved {
      UndoRemovalBar(headline: removed.saved.story.headline) {
        model.undoRemove()
        onAfterUndo()
      }
      .inside(top: top)
    }
  }
}

/// Saved stories, private questions, and a note for the next visit.
///
/// Nothing here is sent anywhere. The reader can hand the page to another app
/// or to a printer, and the system asks where it should go.
private struct VisitPrepSheet: View {
  let model: ReaderModel
  let onJumpToStory: @MainActor (String) -> Void

  @AccessibilityFocusState private var focusedTarget: VisitPrepFocus?
  @FocusState private var keyboardFocus: VisitPrepFocus?
  @State private var pendingKeyboardFocus: VisitPrepFocus?
  @State private var focusHandoffCount = 0
  @State private var confirmingIDs: Set<String> = []

  var body: some View {
    let savedStories = model.savedStories
    ReaderSheet(title: ChairsideCopy.visitTitle) {
      Words(ChairsideCopy.visitIntro, ChairsideType.note)
      if let removed = model.lastRemoved {
        UndoRemovalBar(headline: removed.saved.story.headline) {
          let restoredID = removed.saved.story.id
          model.undoRemove()
          handoffFocus(to: .story(restoredID), needsPendingKeyboardFocus: true)
        }
      }
      if savedStories.isEmpty {
        Words(ChairsideCopy.visitEmpty, ChairsideType.body)
          .focusable(allowsKeyboardFocus(for: .empty))
          .focused($keyboardFocus, equals: .empty)
          .accessibilityFocused($focusedTarget, equals: .empty)
      }
      ForEach(Array(savedStories.enumerated()), id: \.element.id) { index, saved in
        SavedStoryCard(
          saved: saved,
          model: model,
          focus: $focusedTarget,
          keyboardFocus: $keyboardFocus,
          allowsKeyboardFocus: allowsKeyboardFocus(for: .story(saved.id)),
          isConfirmingRemoval: confirmingIDs.contains(saved.id),
          onReadStory: { onJumpToStory(saved.story.id) },
          onRemove: { requestRemove(saved, at: index, from: savedStories) },
          onKeepSaved: { keepSaved(saved.id) },
          onConfirmRemove: { remove(saved, at: index, from: savedStories) })
      }
      VisitNoteField(model: model)
      VisitPrepActions(model: model)
    }
    .onDisappear { model.clearLastRemoved() }
  }

  private func allowsKeyboardFocus(for target: VisitPrepFocus) -> Bool {
    pendingKeyboardFocus == target || keyboardFocus == target
  }

  @MainActor
  private func handoffFocus(
    to target: VisitPrepFocus, needsPendingKeyboardFocus: Bool = false
  ) {
    focusHandoffCount += 1
    let handoff = focusHandoffCount
    pendingKeyboardFocus = needsPendingKeyboardFocus ? target : nil
    Task { @MainActor in
      await Task.yield()
      guard focusHandoffCount == handoff else { return }
      focusedTarget = target
      keyboardFocus = target
      pendingKeyboardFocus = nil
    }
  }

  @MainActor
  private func requestRemove(
    _ saved: SavedStorySummary, at index: Int, from savedStories: [SavedStorySummary]
  ) {
    if model.needsRemovalConfirmation(saved.id) {
      confirmingIDs.insert(saved.id)
      handoffFocus(to: .keepSaved(saved.id))
      return
    }
    remove(saved, at: index, from: savedStories)
  }

  @MainActor
  private func keepSaved(_ storyID: String) {
    confirmingIDs.remove(storyID)
    handoffFocus(to: .remove(storyID))
  }

  @MainActor
  private func remove(
    _ saved: SavedStorySummary, at index: Int, from savedStories: [SavedStorySummary]
  ) {
    confirmingIDs.remove(saved.id)
    let remaining = savedStories.filter { $0.id != saved.id }
    let nextTarget: VisitPrepFocus =
      remaining.isEmpty ? .empty : .story(remaining[min(index, remaining.count - 1)].id)
    model.toggleSave(saved.story.id)
    handoffFocus(to: nextTarget, needsPendingKeyboardFocus: true)
  }
}

/// Observes only the visit note draft so typing does not rebuild the whole sheet.
private struct VisitNoteField: View {
  let model: ReaderModel

  var body: some View {
    PrivateField(
      label: ChairsideCopy.visitNoteLabel, text: model.visitNote,
      limit: ChairsideLimits.maxVisitNoteLength
    ) { model.updateVisitNote($0) }
  }
}

/// Share and print actions that stay synchronized with the latest visit prep text.
private struct VisitPrepActions: View {
  let model: ReaderModel

  var body: some View {
    let prep = model.visitPrep
    if !prep.isEmpty {
      VStack(alignment: .leading, spacing: ChairsideLayoutTokens.Space.m) {
        if model.hasRetractedSaved {
          Words(ChairsideCopy.visitRetractedExcluded, ChairsideType.note)
        }
        CapsuleGroup {
          ShareLink(item: prep.plainText) {
            CapsuleFace(label: ChairsideCopy.visitShare)
          }
          .buttonStyle(PressStyle())
          PrintButton(model: model)
        }
      }
    }
  }
}

/// Prints visit prep in large type.
private struct PrintButton: View {
  /// Where the button is, because the print sheet of an iPad points at it.
  @MainActor
  final class Place {
    weak var view: UIView?
  }

  let model: ReaderModel

  @State private var place = Place()

  var body: some View {
    CapsuleButton(label: ChairsideCopy.visitPrint) {
      PagePrinter.printPage(
        model.visitPrep.printHTML, named: ChairsideCopy.visitTitle, from: place.view)
    }
    .background(PlaceReader(place: place))
  }

  private struct PlaceReader: UIViewRepresentable {
    let place: Place

    func makeUIView(context: Context) -> UIView {
      let view = UIView()
      view.isUserInteractionEnabled = false
      place.view = view
      return view
    }

    func updateUIView(_ view: UIView, context: Context) {}
  }
}

/// A saved story with its clinical details, private question, and actions.
private struct SavedStoryCard: View {
  private typealias Tokens = ChairsideLayoutTokens

  let saved: SavedStorySummary
  let model: ReaderModel
  let focus: AccessibilityFocusState<VisitPrepFocus?>.Binding
  let keyboardFocus: FocusState<VisitPrepFocus?>.Binding
  let allowsKeyboardFocus: Bool
  let isConfirmingRemoval: Bool
  let onReadStory: @MainActor () -> Void
  let onRemove: @MainActor () -> Void
  let onKeepSaved: @MainActor () -> Void
  let onConfirmRemove: @MainActor () -> Void

  @Environment(\.theme) private var theme

  var body: some View {
    let story = saved.story
    let metaLine =
      "\(story.badgeLine)\u{A0}· \(ChairsideCopy.visitSaved(date: saved.savedOn.longText))"
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      VStack(alignment: .leading, spacing: Tokens.Space.xs) {
        SheetHeading(words: story.headline)
          .focusable(allowsKeyboardFocus)
          .focused(keyboardFocus, equals: .story(story.id))
          .accessibilityFocused(focus, equals: .story(story.id))
        Words(metaLine, ChairsideType.badge, .secondary)
        Words(
          story.primarySource.citationLine(nonBreakingDots: true),
          ChairsideType.caption, .secondary)
      }
      if saved.isRetracted {
        Words(ChairsideCopy.retractedSaved, ChairsideType.bodyStrong, .attention)
      }
      if let note = story.correctionNote, !note.isEmpty {
        LabeledParagraph(
          label: ChairsideCopy.correctionLabel, words: note, labelInk: .attention)
      }
      StoryQuestionField(
        storyID: story.id, model: model,
        accessibilityLabel: ChairsideCopy.visitQuestionLabel(headline: story.headline))
      if isConfirmingRemoval {
        RemovalConfirmation(
          hasQuestion: !(model.state.savedStory(story.id)?.question.isEmpty ?? true),
          focus: focus,
          keyboardFocus: keyboardFocus,
          keepFocusTarget: .keepSaved(story.id),
          onKeep: onKeepSaved,
          onConfirm: onConfirmRemove)
      } else {
        CapsuleGroup {
          CapsuleButton(
            label: ChairsideCopy.visitReadStory,
            accessibilityLabel: ChairsideCopy.visitReadStoryLabel(headline: story.headline),
            action: onReadStory)
          CapsuleLink(label: ChairsideCopy.sourceLink, address: story.primarySource.url)
          CapsuleButton(
            label: ChairsideCopy.visitRemove,
            accessibilityLabel: ChairsideCopy.visitRemoveStory(headline: story.headline),
            action: onRemove)
          .focused(keyboardFocus, equals: .remove(story.id))
          .accessibilityFocused(focus, equals: .remove(story.id))
        }
      }
    }
    .padding(Tokens.Space.l)
    .background(
      Color(token: theme.palette.inset), in: RoundedRectangle(cornerRadius: Tokens.Radius.paper))
    .environment(\.theme, themeOnCard)
  }

  private var themeOnCard: ChairsideTheme {
    var copy = theme
    copy.cardMargin = Tokens.Space.l
    return copy
  }
}

/// What Chairside is, how a story is made, and where to read more.
private struct AboutSheet: View {
  var body: some View {
    ReaderSheet(title: ChairsideCopy.aboutTitle) {
      ForEach(
        [
          ChairsideCopy.aboutWhat, ChairsideCopy.aboutMethod, ChairsideCopy.aboutPeople,
          ChairsideCopy.aboutPrivacy, ChairsideCopy.aboutReminder,
        ], id: \.self
      ) { Words($0, ChairsideType.body) }
      CapsuleGroup {
        CapsuleLink(label: ChairsideCopy.aboutMethodLink, address: ChairsideLinks.methodURL)
        CapsuleLink(
          label: ChairsideCopy.aboutCorrectionsLink, address: ChairsideLinks.correctionsURL)
        CapsuleLink(label: ChairsideCopy.aboutPrivacyLink, address: ChairsideLinks.privacyURL)
        CapsuleLink(
          label: ChairsideCopy.aboutReport, address: "mailto:\(ChairsideLinks.reportEmail)",
          hint: "")
      }
    }
  }
}
