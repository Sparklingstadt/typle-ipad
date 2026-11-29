import SwiftUI
import TypleCore

/// The first-visit tour (src/components/Welcome/WelcomeTour.tsx, typle-r v2.61.0 and v2.65.0): pick interests, choose an
/// entry pack for each, start practice. On the left the question and keycap choices; on the right 「あなたの最初の練習」,
/// which fills as interests are picked and gains a check on each pack in the second step. Nothing is saved until 「追加する」.
/// Before the first save the chosen packs' lists replace the starting lists; afterwards (opened from 一般) they are added.
struct WelcomeTourView: View {
  @Environment(AppModel.self) private var app

  enum Step: Int, CaseIterable { case interests, packs, start }

  @State private var step = Step.interests
  @State private var chosen: [String] = []
  @State private var checked: Set<String> = []
  /// The packs the checks were set for, so that coming back from the interests keeps the checks of the packs that stay.
  @State private var checkedFor: [String] = []
  @State private var saving = false
  @State private var status: StatusMessage?
  /// The packs added, for the last step.
  @State private var added: [OfficialPack] = []
  /// Whether the chosen packs replace the starting lists: decided when the tour opens, as the save raises the revision.
  @State private var replacing: Bool?
  @State private var width: CGFloat = 0

  private var entries: [OfficialPack] { welcomePacks(chosen) }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 32) {
        header
        if let status { StatusLabel(status: status) }
        if step == .start {
          startStep
        } else {
          // Two columns where there is room, as the web app's from its sm breakpoint; the panel goes below otherwise.
          if width >= 860 {
            HStack(alignment: .top, spacing: 40) {
              left.frame(maxWidth: .infinity, alignment: .leading)
              panel.frame(width: min(420, width * 0.42))
            }
          } else {
            VStack(alignment: .leading, spacing: 24) { left; panel }
          }
        }
      }
      .frame(maxWidth: 1040, alignment: .leading)
      .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
      .padding(.horizontal, 32)
      .padding(.vertical, 40)
      .frame(maxWidth: .infinity)
    }
    .background(Palette.page)
    .onAppear { if replacing == nil { replacing = app.revision == 0 } }
    .animation(.spring(response: 0.35, dampingFraction: 0.85), value: entries.map(\.catalogId))
    .animation(.easeOut(duration: 0.2), value: step)
  }

  private var header: some View {
    HStack {
      StepDots(current: step.rawValue + 1, total: Step.allCases.count)
      Spacer()
      if step != .start {
        Button(action: later) {
          HStack(spacing: 6) { Text(L("tour.later")); Kbd(text: "Esc") }
        }
        .buttonStyle(.typle(.ghost, size: .sm))
        .keyboardShortcut(.cancelAction)
        .disabled(saving)
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(L("tour.step", step.rawValue + 1, Step.allCases.count))
  }

  @ViewBuilder
  private var left: some View {
    if step == .interests { interestsStep } else { packsStep }
  }

  // MARK: Step 1

  private var interestsStep: some View {
    VStack(alignment: .leading, spacing: 20) {
      VStack(alignment: .leading, spacing: 8) {
        TypedHeading(text: L("tour.interests.heading"))
        Text(L("tour.interests.text")).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
      }
      ForEach(interestOptions, id: \.id) { option in
        VStack(alignment: .leading, spacing: 8) {
          Text(parentName(option.id)).font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.mutedForeground)
            .accessibilityAddTraits(.isHeader)
          FlowLayout(spacing: 8, lineSpacing: 8, alignment: .leading) {
            ForEach(option.children, id: \.self) { child in
              let name = interestName(child)
              let native = nativeLanguageNames[child]
              KeyToggle(checked: chosen.contains(child), label: native ?? name, sub: native != nil && native != name ? name : nil,
                        mono: native == nil, accessibleName: name) {
                chosen = toggleWelcomeInterest(chosen, child)
              }
            }
          }
        }
      }
      Button(action: toPacks) {
        HStack(spacing: 6) { Text(L("tour.next")); Text("↵").accessibilityHidden(true) }
      }
      .buttonStyle(.typle(.primary, size: .lg))
      .keyboardShortcut(.defaultAction)
      .disabled(!hasChildInterest(chosen))
    }
  }

  private func parentName(_ id: String) -> String {
    guard let parent = InterestParent(rawValue: id) else { return id }
    return L("interests.parent.\(parent.rawValue)")
  }

  private func interestName(_ id: String) -> String {
    guard let name = InterestName(rawValue: String(id.split(separator: "/").last ?? "")) else { return id }
    return L("interests.name.\(name.rawValue)")
  }

  // MARK: Step 2

  private var packsStep: some View {
    let count = entries.filter { checked.contains($0.catalogId) }.count
    return VStack(alignment: .leading, spacing: 16) {
      TypedHeading(text: entries.count == 1 ? L("tour.packs.headingOne") : L("tour.packs.heading", entries.count))
      Text(L(replacing == false ? "tour.packs.textAdd" : "tour.packs.text")).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
        .fixedSize(horizontal: false, vertical: true)
      if !entries.isEmpty {
        Text(L("tour.packs.keys", min(entries.count, 9))).font(.system(size: 13)).foregroundStyle(Palette.mutedForeground)
      }
      HStack(spacing: 8) {
        Button { Task { await add() } } label: {
          HStack(spacing: 6) {
            Text(saving ? L("tour.packs.adding") : L("tour.packs.add"))
            Text("↵").accessibilityHidden(true)
          }
        }
        .buttonStyle(.typle(.primary, size: .lg))
        .keyboardShortcut(.defaultAction)
        .disabled(saving || count == 0)
        if !saving {
          Button { step = .interests } label: { Label(L("tour.packs.back"), systemImage: "arrow.left") }
            .buttonStyle(.typle(.ghost, size: .lg))
            .keyboardShortcut(.leftArrow, modifiers: [])
        }
        if saving { ProgressView().padding(.leading, 4) }
      }
    }
  }

  // MARK: The panel

  private var panel: some View {
    let choosing = step == .packs
    return VStack(alignment: .leading, spacing: 10) {
      Text(L("tour.panel.title")).font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.mutedForeground)
      if entries.isEmpty {
        Text(L("tour.panel.empty")).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
          .frame(maxWidth: .infinity).padding(.vertical, 24)
      }
      ForEach(Array(entries.enumerated()), id: \.element.catalogId) { index, entry in
        packCard(entry, index: index, choosing: choosing)
          .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
      }
    }
    .padding(18)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Palette.muted.opacity(0.7), in: RoundedRectangle(cornerRadius: 16))
  }

  private func packCard(_ entry: OfficialPack, index: Int, choosing: Bool) -> some View {
    let on = checked.contains(entry.catalogId)
    let words = entry.lists.reduce(0) { $0 + $1.words.count }
    let sample = entry.lists.first.map { $0.words.prefix(3).map(\.display).joined(separator: " · ") } ?? ""
    return HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 4) {
        Text(entry.pack.name).font(.system(size: 14, weight: .bold)).fixedSize(horizontal: false, vertical: true)
        if choosing {
          Text(L("tour.packs.stats", entry.lists.count, words)).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
        } else if !sample.isEmpty {
          Text(sample).font(.system(size: 13, design: .monospaced)).lineLimit(2)
        }
      }
      Spacer(minLength: 0)
      if choosing {
        KeyToggle(checked: on, label: on ? "✓" : " ", accessibleName: L("tour.packs.select", entry.pack.name),
                  shortcut: index < 9 ? String(index + 1) : nil, disabled: saving) { toggle(entry.catalogId) }
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .card(radius: 12)
    .opacity(choosing && !on ? 0.5 : 1)
  }

  // MARK: Step 3

  private var startStep: some View {
    let first = added.first
    let list = first.flatMap { entry in app.lists.first { $0.id == entry.lists.first?.id } }
    return VStack(spacing: 20) {
      if let list { Text(L("tour.packs.first", list.name)).font(.system(size: 13)).foregroundStyle(Palette.mutedForeground) }
      if let word = list?.words.first {
        TypingDemo(word: word).frame(maxWidth: .infinity).padding(.vertical, 24).card(radius: 16)
      }
      TypedHeading(text: L("tour.start.heading"))
      Text(L("tour.start.text", first?.pack.name ?? "")).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
        .multilineTextAlignment(.center)
      Button { start(list) } label: {
        HStack(spacing: 6) { Text(L("tour.start.button")); Text("↵").accessibilityHidden(true) }
      }
      .buttonStyle(.typle(.primary, size: .lg))
      .keyboardShortcut(.defaultAction)
    }
    .frame(maxWidth: 640)
    .frame(maxWidth: .infinity)
    .transition(.move(edge: .bottom).combined(with: .opacity))
  }

  // MARK: Actions

  private func later() {
    app.dismissWelcome()
    app.navigate(.home)
  }

  private func toPacks() {
    guard hasChildInterest(chosen) else { return }
    let ids = entries.map(\.catalogId)
    checked = carryChecks(checked, before: checkedFor, after: ids)
    checkedFor = ids
    step = .packs
  }

  private func toggle(_ catalogId: String) {
    if checked.contains(catalogId) { checked.remove(catalogId) } else { checked.insert(catalogId) }
  }

  private func add() async {
    let choices = entries.filter { checked.contains($0.catalogId) }
    guard !choices.isEmpty, !saving else { return }
    saving = true
    status = nil
    do {
      try await app.addOfficialPacks(choices, replacing: replacing ?? false)
      added = choices
      app.dismissWelcome()
      step = .start
    } catch {
      status = .failure(error)
    }
    saving = false
  }

  private func start(_ list: WordList?) {
    if let list { app.practice(listId: list.id) } else { app.navigate(.practice) }
  }
}

/// The tour's progress as short bars (StepDots).
private struct StepDots: View {
  var current: Int
  var total: Int
  var body: some View {
    HStack(spacing: 4) {
      ForEach(0..<total, id: \.self) { index in
        Capsule().fill(index < current ? Palette.primary : Palette.border).frame(width: 24, height: 4)
      }
    }
    .accessibilityHidden(true)
  }
}

/// A checkbox drawn as a keycap (KeyToggle): its number key toggles it in the second step.
private struct KeyToggle: View {
  var checked: Bool
  var label: String
  var sub: String? = nil
  var mono = false
  var accessibleName: String
  var shortcut: String? = nil
  var disabled = false
  var action: () -> Void

  var body: some View {
    let button = Button(action: action) {
      VStack(spacing: 1) {
        HStack(spacing: 6) {
          if let shortcut {
            Text(shortcut).font(.system(size: 12)).foregroundStyle(checked ? Palette.primaryForeground.opacity(0.8) : Palette.mutedForeground)
          }
          Text(label).font(.system(size: 14, weight: .medium, design: mono ? .monospaced : .default))
        }
        if let sub {
          Text(sub).font(.system(size: 11)).foregroundStyle(checked ? Palette.primaryForeground.opacity(0.8) : Palette.mutedForeground)
        }
      }
      .foregroundStyle(checked ? Palette.primaryForeground : Palette.foreground)
      .padding(.horizontal, 12)
      .padding(.vertical, 4)
      .frame(minHeight: 40)
      .background(checked ? Palette.primary : Palette.card, in: RoundedRectangle(cornerRadius: Radius.md))
      .overlay(alignment: .bottom) {
        // The keycap's thicker lower edge.
        UnevenRoundedRectangle(bottomLeadingRadius: Radius.md, bottomTrailingRadius: Radius.md)
          .fill(checked ? Palette.primary.opacity(0.7) : Palette.foreground.opacity(0.2)).frame(height: 3)
      }
      .overlay(RoundedRectangle(cornerRadius: Radius.md).strokeBorder(checked ? Palette.primary : Palette.border))
      .offset(y: checked ? 1 : 0)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(disabled)
    .opacity(disabled ? 0.6 : 1)
    .accessibilityLabel(accessibleName)
    .accessibilityAddTraits(checked ? .isSelected : [])
    if let shortcut, let key = shortcut.first {
      button.keyboardShortcut(KeyEquivalent(key), modifiers: [])
    } else {
      button
    }
  }
}

/// A heading that types itself in, with a caret (TypedHeading). VoiceOver reads it whole; with Reduce Motion it is shown
/// whole at once. It advances a character at a time and then stops, so the app goes idle (and UI tests can tap) once
/// the heading is typed.
private struct TypedHeading: View {
  var text: String
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var shown = 0

  var body: some View {
    let characters = Array(text)
    let count = reduceMotion ? characters.count : min(shown, characters.count)
    (Text(String(characters.prefix(count))) + Text(String(characters.dropFirst(count))).foregroundColor(.clear) + Text("▏").foregroundColor(Palette.primary))
      .font(.system(size: 28, weight: .bold))
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(text)
      .accessibilityAddTraits(.isHeader)
      .task(id: text) {
        guard !reduceMotion else { return }
        // 40ms a character, the whole heading in a second at most.
        let step = min(0.04, 1.0 / Double(max(characters.count, 1)))
        for next in 1...max(characters.count, 1) {
          shown = next
          try? await Task.sleep(for: .seconds(step))
          if Task.isCancelled { return }
        }
      }
  }
}

/// The first word, drawn as in practice, typing itself over and over (TypingDemo). Decoration only, hidden from
/// VoiceOver; with Reduce Motion it shows the word fully typed and stays still. It moves a character every 120ms rather
/// than every frame, so the app is idle between the steps.
private struct TypingDemo: View {
  var word: Word
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var elapsed = 0.0

  private let perCharacter = 120.0
  private let pause = 1200.0

  var body: some View {
    let typed = reduceMotion ? word.input : demoProgress(word.input, elapsed: elapsed, perCharacter: perCharacter)
    let comparison = compareInput(target: word.input, typed: typed)
    VStack(spacing: 12) {
      if word.display != word.input && word.inputType != "code" {
        Text(word.display).font(.system(size: practiceWordSize(word.display), weight: .medium)).multilineTextAlignment(.center)
        TargetTextView(comparison: comparison, size: 30).fixedSize()
      } else {
        TargetTextView(comparison: comparison, size: practiceWordSize(word.input))
      }
    }
    .padding(.horizontal, 24)
    .accessibilityHidden(true)
    .task(id: word.input) {
      guard !reduceMotion else { return }
      let length = Double(word.input.unicodeScalars.count)
      while !Task.isCancelled {
        // Typed a character at a time, held whole for the pause, then from the start again.
        for count in 0...Int(length) {
          elapsed = Double(count) * perCharacter
          try? await Task.sleep(for: .milliseconds(Int(count == Int(length) ? pause : perCharacter)))
          if Task.isCancelled { return }
        }
      }
    }
  }
}

/// The keys of the interests' names: `interests.parent.<parent>` and `interests.name.<child>`, the last part of the ids
/// in interestOptions (the web app's `interests.parents` and `interests.children`).
enum InterestParent: String {
  case language, programming
}

enum InterestName: String {
  case zh, ru, ko, en, es, fr, de, cs, ja, go, kotlin, java, typescript, php, ruby, sql, linux, vim, test, node, shell, cloud
}
