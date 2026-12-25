import SwiftUI
import UIKit

/// A private text field with its label above it.
///
/// What the reader types stays on the device. It is cleaned and cut to its
/// limit while they type, so the count under the field is always true. The
/// field grows with its text and never hides a line.
struct PrivateField: View {
  private typealias Space = ChairsideLayoutTokens.Space

  /// What the field is for.
  let label: String

  /// What assistive technology calls the field when it needs more context than `label`.
  let accessibilityLabel: String?

  /// The saved text.
  let text: String

  /// The most characters, counted as Unicode scalar values.
  let limit: Int

  /// Whether it shows how much of the limit is used.
  var showsCount = false

  /// Receives every change.
  let onChange: @MainActor (String) -> Void

  @State private var draft: String
  @State private var wasTrimmed = false
  @FocusState private var isFocused: Bool
  @Environment(\.theme) private var theme

  /// Creates a field that holds `text` and at most `limit` characters.
  init(
    label: String, accessibilityLabel: String? = nil, text: String, limit: Int,
    showsCount: Bool = false,
    onChange: @escaping @MainActor (String) -> Void
  ) {
    self.label = label
    self.accessibilityLabel = accessibilityLabel
    self.text = text
    self.limit = limit
    self.showsCount = showsCount
    self.onChange = onChange
    _draft = State(initialValue: text)
  }

  var body: some View {
    let letters = theme.font(ChairsideType.body)
    let shape = RoundedRectangle(cornerRadius: ChairsideLayoutTokens.Radius.sheet)
    let ring = RoundedRectangle(cornerRadius: ChairsideLayoutTokens.Radius.sheet + 4.5)
    VStack(alignment: .leading, spacing: Space.s) {
      // The field itself says its label, so nobody hears it twice.
      Words(label, ChairsideType.note)
        .accessibilityHidden(true)
      TextField("", text: $draft, axis: .vertical)
        .focused($isFocused)
        .lineLimit(3...)
        .font(Font(letters))
        .lineSpacing(theme.lineHeight(for: letters, in: ChairsideType.body) - letters.lineHeight)
        .foregroundStyle(Ink.primary.color(in: theme.palette))
        .tint(Ink.primary.color(in: theme.palette))
        .textInputAutocapitalization(.sentences)
        .padding(Space.m)
        .background(Color(token: theme.palette.card), in: shape)
        .overlay {
          shape.strokeBorder(
            Color(token: theme.palette.controlBorder), lineWidth: Outline.width)
        }
        .overlay {
          if isFocused {
            ring
              .stroke(Color(token: theme.palette.primaryText), lineWidth: 3)
              .padding(-4.5)
              .allowsHitTesting(false)
          }
        }
        .accessibilityLabel(accessibilityLabel ?? label)
      if showsCount {
        Words(
          ChairsideCopy.questionCount(count: ReaderText.length(of: text), limit: limit),
          ChairsideType.caption, .secondary
        )
        .frame(maxWidth: .infinity, alignment: .trailing)
      }
      if wasTrimmed {
        Words(ChairsideCopy.textTrimmed(limit: limit), ChairsideType.caption, .attention)
      }
    }
    .onChange(of: draft) { _, typed in
      let clean = ReaderText.clean(typed, limit: limit)
      let cleanLength = ReaderText.length(of: clean)
      let trimmed =
        cleanLength == limit
        && ReaderText.length(of: ReaderText.clean(typed, limit: limit + 1)) > limit
      if trimmed {
        if !wasTrimmed {
          wasTrimmed = true
          UIAccessibility.post(
            notification: .announcement,
            argument: NSAttributedString(
              string: ChairsideCopy.textTrimmed(limit: limit),
              attributes: [.accessibilitySpeechQueueAnnouncement: true]
            )
          )
        }
      } else if cleanLength < limit && wasTrimmed {
        wasTrimmed = false
      }
      if clean != typed { draft = clean }
      if clean != text { onChange(clean) }
    }
    .onChange(of: text) { _, saved in
      // The same question can be open on the story and in visit prep.
      if saved != draft { draft = saved }
      if wasTrimmed && ReaderText.length(of: saved) < limit {
        wasTrimmed = false
      }
    }
  }
}
