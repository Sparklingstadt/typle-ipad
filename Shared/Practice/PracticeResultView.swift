import SwiftUI
import TypleCore

/// The result of a finished run (src/components/Practice/PracticeResult.tsx). Ranks use the same order as the best
/// records, so only rank 1 is shown as an improvement, and only runs at this word count are compared. A review (only
/// the words missed last time, or the list's weak words) is compared with nothing and not recorded.
struct PracticeResultView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.openURL) private var openURL
  var list: WordList
  var session: TypingSession
  var device: PracticeDevice?
  /// Runs are compared with runs of the same mode only.
  var mode = PracticeMode.normal
  var record: StoredRecord?
  var saveState: SaveState
  var review: ReviewKind? = nil
  var onRestart: () -> Void
  /// Practises the given words of the run again, as a review.
  var onReview: ([Word]) -> Void
  var onRetry: () -> Void
  var onChooseList: () -> Void

  var body: some View {
    let result = sessionResult(session)
    let speed = typingSpeed(session, now: 0)
    let compared = compareRun(record, list.records, wordCount: list.words.count, saved: saveState == .saved, mode: mode)
    let isBest: Bool = { if review == nil, case .best = compared.kind { return true } else { return false } }()
    let faster: Bool = { if isBest, case .best(let difference) = compared.kind { return difference < 0 } else { return false } }()
    let mistakes = session.wordMistakes.filter { list.words.indices.contains($0.index) }
    let missed = mistakes.map { list.words[$0.index] }
    VStack(alignment: .leading, spacing: 20) {
      HStack(spacing: 12) {
        Text(L("practice.result.title")).font(.system(size: 26, weight: .bold))
        if mode == .recall {
          Label(L("practice.recall.resultHeading"), systemImage: "brain")
            .font(.system(size: 13, weight: .bold))
            .labelStyle(TightLabelStyle())
            .foregroundStyle(Palette.primary)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(Palette.primary.opacity(0.1), in: Capsule())
        }
        if mode == .writing {
          Text(L("practice.mode.writing"))
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Palette.mutedForeground)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(Palette.muted, in: Capsule())
        }
        if isBest {
          Label(L("practice.result.newBest"), systemImage: "trophy")
            .font(.system(size: 13, weight: .bold))
            .labelStyle(TightLabelStyle())
            .foregroundStyle(Palette.amber)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(Palette.amberSoft, in: Capsule())
        }
      }
      HStack(spacing: 12) {
        tile(L("practice.result.time"), Format.seconds(result.time), unit: L("practice.result.seconds"),
             note: review == nil ? note(compared.kind) : "", good: isBest, icon: faster ? "chart.line.downtrend.xyaxis" : nil)
        tile(L("practice.result.accuracy"), Format.number(result.accuracy), unit: "%",
             note: L(mode == .writing ? "practice.result.mistakesWords" : "practice.result.mistakes", result.mistakes))
        // Handwriting judges whole words, so its speed is words per minute, not keys.
        tile(L("practice.result.speed"), speed.map { "\($0)" } ?? "—", unit: L(mode == .writing ? "practice.result.wordSpeedUnit" : "practice.result.speedUnit"),
             note: L(mode == .writing ? "practice.result.correctWords" : "practice.result.correct", session.attempts - session.mistakes))
        tile(L("practice.result.missed.tile"), "\(missed.count)", unit: L("practice.result.missed.of", list.words.count), note: Format.device(device), icon: "keyboard")
      }
      // The tiles share the height of the tallest, and no more.
      .fixedSize(horizontal: false, vertical: true)
      Group {
        switch saveState {
        case _ where review != nil && saveState != .failed:
          Text(L(review == .weak && mode != .writing ? "practice.result.reviewNoteWeak" : "practice.result.reviewNote"))
            .foregroundStyle(Palette.mutedForeground)
        case .failed:
          VStack(alignment: .leading, spacing: 10) {
            Label(L("practice.result.saveFailed"), systemImage: "exclamationmark.circle").foregroundStyle(Palette.destructive)
            Button(L("practice.result.retry"), action: onRetry).buttonStyle(.typle(.outline))
          }
          .padding(14)
          .callout(.destructive)
        case .saving, .idle:
          Label(L("practice.result.saving"), systemImage: "arrow.triangle.2.circlepath").foregroundStyle(Palette.mutedForeground)
        case .saved:
          Label(L("practice.result.saved", compared.rank), systemImage: "checkmark.circle").foregroundStyle(Palette.success)
        }
      }
      .font(.system(size: 14))
      .labelStyle(TightLabelStyle())
      FlowLayout(spacing: 8, lineSpacing: 8, alignment: .leading) {
        Button(action: onRestart) {
          HStack(spacing: 8) {
            Label(L("practice.result.again"), systemImage: "arrow.counterclockwise")
            Text("Enter").font(.system(size: 11, weight: .medium)).padding(.horizontal, 5).frame(height: 20)
              .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Palette.primaryForeground.opacity(0.4)))
          }
        }
        .buttonStyle(.typle(.primary, size: .lg))
        .keyboardShortcut(.return, modifiers: [])
        if !missed.isEmpty {
          Button { onReview(missed) } label: { Label(L("practice.result.missed.review", missed.count), systemImage: "repeat") }
            .buttonStyle(.typle(.outline, size: .lg))
        }
        Button(L("practice.result.chooseList"), action: onChooseList).buttonStyle(.typle(.outline, size: .lg))
        Button { app.navigate(.records) } label: {
          HStack(spacing: 6) { Text(L("practice.result.viewRecords")); Image(systemName: "arrow.right").font(.system(size: 12)) }
        }
        .buttonStyle(.typle(.ghost, size: .lg))
        // A review is not a result of the list, so it is not shared.
        if review == nil, let url = shareURL(result, speed: speed) {
          Button { openURL(url) } label: { Label(L("practice.result.shareOnX"), systemImage: "square.and.arrow.up") }
            .buttonStyle(.typle(.ghost, size: .lg))
            .accessibilityAddTraits(.isLink)
        }
      }
      MissedWordsView(words: list.words, mistakes: mistakes, writing: mode == .writing)
    }
    .padding(.horizontal, 24)
    .padding(.top, 28)
    .padding(.bottom, 24)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(L("practice.result.completed", practiceNameString(list)))
  }

  /// A post on X with the result and a link to the web app's /result page, which shows it. X opens in the browser or its
  /// app with the text filled in; nothing is sent until the person posts it.
  private func shareURL(_ result: SessionResult, speed: Int?) -> URL? {
    let name = practiceNameString(list)
    let query = sharedResultQuery(name: name, time: result.time, accuracy: result.accuracy, speed: speed, words: list.words.count, mode: mode)
    let text = L("practice.result.shareText", sharedName(name), Format.seconds(result.time), Format.number(result.accuracy)) + " #Typle"
    return xIntentURL(text: text, url: "\(webAppURL.appendingPathComponent("result").absoluteString)?\(query)")
  }

  private func note(_ comparison: RunComparison.Kind) -> String {
    switch comparison {
    case .behind(let previous):
      let time = Format.seconds(previous.time)
      return previous.accuracy.map { L("practice.result.behind", time, Format.number($0)) } ?? L("practice.result.behindNoAccuracy", time)
    case .best(let difference):
      return difference < 0 ? L("practice.result.faster", Format.seconds(-difference)) : L("practice.result.bestByAccuracy")
    case .firstAtCount: return L("practice.result.firstAtCount", list.words.count)
    case .firstForList: return L("practice.result.firstForList")
    }
  }

  private func tile(_ term: String, _ value: String, unit: String, note: String, good: Bool = false, icon: String? = nil) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(term).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
      ValueWithUnit(value: value, unit: unit, size: 28)
      HStack(alignment: .top, spacing: 4) {
        if let icon { Image(systemName: icon).font(.system(size: 10)).padding(.top, 2) }
        Text(note).fixedSize(horizontal: false, vertical: true)
      }
      .font(.system(size: 12, weight: good ? .medium : .regular))
      .foregroundStyle(good ? Palette.success : Palette.mutedForeground)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .padding(.horizontal, 16)
    .padding(.vertical, 14)
    .outlined()
    .accessibilityElement(children: .combine)
  }
}

/// The words that went wrong in the run (src/components/Practice/MissedWords.tsx): the word, its meaning, how it first
/// went wrong and how many times. A run without any says so in one line.
struct MissedWordsView: View {
  var words: [Word]
  var mistakes: [WordMistake]
  var writing: Bool

  var body: some View {
    if mistakes.isEmpty {
      Text(L("practice.result.missed.none")).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
    } else {
      VStack(alignment: .leading, spacing: 8) {
        Text(L("practice.result.missed.title")).font(.system(size: 16, weight: .bold)).accessibilityAddTraits(.isHeader)
        VStack(spacing: 0) {
          Hairline()
          ForEach(mistakes.indices, id: \.self) { index in
            if index > 0 { Hairline() }
            row(mistakes[index], words[mistakes[index].index])
          }
          Hairline()
        }
      }
    }
  }

  private func row(_ mistake: WordMistake, _ word: Word) -> some View {
    let meaning = word.annotation.isEmpty ? "" : wordMeaning(display: word.display, annotation: word.annotation)
    return HStack(alignment: .firstTextBaseline, spacing: 16) {
      wordText(mistake, word).frame(width: 224, alignment: .leading)
      Text(meaning).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground).frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
      Text(how(mistake)).font(.system(size: 13)).foregroundStyle(Palette.mutedForeground)
      Text(mistake.count > 0 ? L("practice.result.missed.count", mistake.count) : "")
        .font(.system(size: 14, weight: .bold)).monospacedDigit().foregroundStyle(Palette.destructive)
        .frame(width: 64, alignment: .trailing)
    }
    .padding(.vertical, 12)
    .accessibilityElement(children: .combine)
  }

  /// The display text when it differs, then the text to type with the character the first wrong key should have been
  /// marked (Handwriting shows the display text only).
  private func wordText(_ mistake: WordMistake, _ word: Word) -> Text {
    let display = word.display != word.input ? Text(word.display + " ").font(.system(size: 18)) : Text("")
    if writing { return display + (word.display == word.input ? Text(word.input).font(.system(size: 18, design: .monospaced)) : Text("")) }
    let characters = word.input.unicodeScalars.map(String.init)
    let font = Font.system(size: 18, design: .monospaced)
    guard let position = mistake.position, position < characters.count else { return display + Text(word.input).font(font) }
    return display
      + Text(characters[..<position].joined()).font(font)
      + Text(characters[position]).font(font).foregroundColor(Palette.destructive).underline(true, color: Palette.destructive)
      + Text(characters[(position + 1)...].joined()).font(font)
  }

  private func how(_ mistake: WordMistake) -> String {
    if mistake.skipped { return L("practice.result.missed.skipped") }
    if mistake.revealed { return L("practice.result.missed.revealed") }
    guard let typed = mistake.typed else { return "" }
    if writing { return L("practice.result.missed.wrote", typed) }
    // A space or another blank key is named, as it would be invisible.
    let key = typed.unicodeScalars.count == 1 && typed.unicodeScalars.first!.properties.isWhitespace ? L("practice.result.missed.space") : typed
    return L("practice.result.missed.typed", (mistake.position ?? 0) + 1, key)
  }
}
