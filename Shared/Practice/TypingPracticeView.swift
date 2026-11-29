import SwiftUI
import TypleCore

/// One word of a typing run: the word to type, coloured by what has been typed, and the field it is typed in.
struct TypingPracticeView: View {
  @Environment(AppModel.self) private var app
  var list: WordList
  var model: PracticeModel
  @Binding var inputFocused: Bool
  /// Whether the field has had focus in this visit: the resume button shows only after that.
  @Binding var focusedOnce: Bool
  /// A sheet or a confirmation is over the card, which has the focus for now.
  var paused: Bool
  /// Esc in the field: starts again in the mode the list has now.
  var onRestart: () -> Void

  var body: some View {
    let words = list.words
    let session = model.session
    let word = words[min(session.index, words.count - 1)]
    let comparison = compareInput(target: word.input, typed: session.input, missed: session.missed)
    let showResume = focusedOnce && !inputFocused && !paused
    let recall = model.mode == .recall
    VStack(spacing: 0) {
      VStack(spacing: 14) {
        if recall {
          recallPromptView(word, comparison: comparison)
        } else if !word.annotation.isEmpty {
          Text(word.annotation).font(.system(size: 16)).multilineTextAlignment(.center)
        }
        if recall {
          EmptyView()
        } else if word.display == word.input {
          TargetTextView(comparison: comparison, size: practiceWordSize(word.display))
        } else {
          Text(word.display).font(.system(size: practiceWordSize(word.display), weight: .medium)).multilineTextAlignment(.center)
          HStack(spacing: 10) {
            Text(L("practice.word.typeThis")).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
              .padding(.horizontal, 8).frame(height: 22).overlay(Capsule().strokeBorder(Palette.border))
            TargetTextView(comparison: comparison, size: 30).fixedSize()
          }
        }
      }
      .frame(maxWidth: .infinity, minHeight: 208)
      .padding(.horizontal, 24)
      .padding(.top, 32)
      .overlay {
        if showResume { resumeButton }
      }
      VStack(spacing: 10) {
        // A wrong key is not entered; `missed` marks the next character as mistyped until the right one is typed.
        let invalid = comparison.errorIndex != nil
        PracticeTextField(
          text: session.input, placeholder: L("practice.word.placeholder"),
          focusRequest: model.focusRequest,
          onCommit: { value in
            guard let current = model.list(in: app.lists) else { return }
            model.enter(value, list: current, device: app.chosenPracticeDevice, app: app)
          },
          currentText: { model.session.input },
          onComposingChange: { model.setComposing($0) },
          onFocusChange: { focused in
            inputFocused = focused
            if focused { focusedOnce = true }
          },
          onEscape: onRestart)
          .frame(height: 56)
          .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.lg))
          .overlay(RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(invalid ? Palette.destructive : inputFocused ? Palette.primary : Palette.input, lineWidth: 2))
          .overlay(
            RoundedRectangle(cornerRadius: Radius.lg + 4)
              .strokeBorder(invalid ? Palette.destructive.opacity(0.2) : Palette.ring.opacity(inputFocused ? 0.35 : 0), lineWidth: 4)
              .padding(-4)
          )
          .frame(maxWidth: 440)
        // Kana are typed in romaji: a spelling of the word is shown, following the keys already typed (typle-r v2.64.0).
        // Recall leaves it out, as it would give away the answer.
        if !recall, let guide = romajiGuide(word.input, position: session.input.unicodeScalars.count, typed: session.romajiTyped, pending: session.pendingKana) {
          (Text(guide.typed).foregroundColor(Palette.mutedForeground.opacity(0.7)) + Text(guide.rest).foregroundColor(Palette.foreground))
            .font(.system(size: 16, design: .monospaced))
            .tracking(0.5)
            .multilineTextAlignment(.center)
            .accessibilityLabel(L("practice.word.romaji") + " " + guide.typed + guide.rest)
        }
        feedback(comparison)
        // With simple input on, the keys that stand for the word's accented and Cyrillic letters. Recall leaves them out.
        if app.typingOptions.ignoreAccents && !recall {
          simpleKeys(simpleInputKeys(word.input))
        }
      }
      .padding(.horizontal, 24)
      .padding(.top, 8)
      .padding(.bottom, 20)
    }
  }

  /// Recall (WordPrompt): the annotation with the answer taken out and the display text when it differs from what is
  /// typed, never the original annotation. The answer is hidden until typed or shown.
  @ViewBuilder
  private func recallPromptView(_ word: Word, comparison: InputComparison) -> some View {
    let prompt = recallPrompt(word)
    let hint = recallDisplayHint(word)
    if !prompt.isEmpty {
      Text(prompt).font(.system(size: 16)).multilineTextAlignment(.center)
    }
    if !hint.isEmpty {
      Text(hint).font(.system(size: 26, weight: .medium)).multilineTextAlignment(.center)
    }
    if prompt.isEmpty && hint.isEmpty {
      Text(L("practice.recall.noHint")).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
    }
    TargetTextView(comparison: comparison, size: practiceWordSize(word.input), concealed: !model.session.revealed)
    Button {
      guard let current = model.list(in: app.lists) else { return }
      model.reveal(list: current, device: app.chosenPracticeDevice, app: app)
    } label: {
      Label(L("practice.recall.reveal"), systemImage: "eye")
    }
    .buttonStyle(.typle(.outline, size: .sm))
    .disabled(model.session.revealed)
  }

  /// The simple input keys of the word (TypingInput): é → e, ш → sh, and a link to the whole table on 入力.
  @ViewBuilder
  private func simpleKeys(_ keys: [(character: String, key: String)]) -> some View {
    if !keys.isEmpty {
      FlowLayout(spacing: 12, lineSpacing: 6) {
        Text(L("practice.word.simpleKeys")).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
        ForEach(keys.indices, id: \.self) { index in
          HStack(spacing: 4) {
            Text(keys[index].character).font(.system(size: 14)).foregroundStyle(Palette.foreground)
            Image(systemName: "arrow.right").font(.system(size: 10)).foregroundStyle(Palette.mutedForeground)
            KeyCap(text: keys[index].key)
          }
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(keys[index].character + ", " + keys[index].key)
        }
        Button(L("practice.word.simpleKeysAll")) { app.navigate(.input) }
          .buttonStyle(.plain)
          .font(.system(size: 12))
          .foregroundStyle(Palette.mutedForeground)
          .underline()
      }
      .frame(maxWidth: 560)
    }
  }

  private var resumeButton: some View {
    Button { model.focusRequest += 1 } label: {
      Label(L("practice.word.resume"), systemImage: Platform.resumeIcon)
        .font(.system(size: 14, weight: .medium))
        .labelStyle(TightLabelStyle())
        .foregroundStyle(Palette.primaryForeground)
        .padding(.horizontal, 16)
        .frame(height: 40)
        .background(Palette.primary, in: Capsule())
    }
    .buttonStyle(.plain)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Palette.card.opacity(0.7))
    .background(.ultraThinMaterial)
  }

  private func feedback(_ comparison: InputComparison) -> some View {
    Group {
      if let errorIndex = comparison.errorIndex {
        Label(L("practice.feedback.mismatch", errorIndex + 1), systemImage: "exclamationmark.circle")
          .font(.system(size: 13, weight: .medium))
          .foregroundStyle(Palette.destructive)
      } else if model.composing {
        Text(L("practice.feedback.composing"))
      } else {
        HStack(spacing: 6) { Kbd(text: "Esc"); Text(L("practice.feedback.restart")) }
      }
    }
    .labelStyle(TightLabelStyle())
    .font(.system(size: 12))
    .foregroundStyle(Palette.mutedForeground)
    .frame(minHeight: 20)
    .accessibilityAddTraits(.updatesFrequently)
  }
}

/// The size of the word to type or copy: shorter text gets the large size; anything over 24 characters gets a
/// paragraph size.
func practiceWordSize(_ text: String) -> CGFloat {
  let length = text.unicodeScalars.count
  if length > 24 { return 26 }
  return length > 10 ? 44 : 64
}
