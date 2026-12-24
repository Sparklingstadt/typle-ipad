import SwiftUI
import TypleCore

/// The practice screen for someone with no pack (src/components/Practice/StarterPacks.tsx): a few official packs to
/// start with, each showing the first words of its first list. Choosing one follows it and starts that list at once. The
/// first pack is the suggested one.
struct StarterPacksView: View {
  @Environment(AppModel.self) private var app
  /// The catalog id being followed: its button says it is preparing, and the others wait.
  @State private var starting: String?
  @State private var error: String?

  var body: some View {
    let entries = starterPacks()
    VStack(alignment: .leading, spacing: 24) {
      VStack(alignment: .leading, spacing: 8) {
        Text(L("practice.starter.title")).font(.system(size: 24, weight: .bold)).accessibilityAddTraits(.isHeader)
        Text(L("practice.starter.description")).font(.system(size: 16)).foregroundStyle(Palette.mutedForeground)
          .fixedSize(horizontal: false, vertical: true)
      }
      if let error { FieldErrorText(text: error) }
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 16, alignment: .top)], alignment: .leading, spacing: 16) {
        ForEach(entries, id: \.catalogId) { entry in card(entry, suggested: entry.catalogId == entries.first?.catalogId) }
      }
      HStack(spacing: 8) {
        Button { app.navigate(.catalog) } label: { Label(L("practice.starter.catalog"), systemImage: "books.vertical") }.buttonStyle(.typle(.ghost))
        Button { app.navigate(.createPack) } label: { Label(L("practice.starter.create"), systemImage: "plus") }.buttonStyle(.typle(.ghost))
      }
      .padding(.leading, -12)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func card(_ entry: OfficialPack, suggested: Bool) -> some View {
    let words = entry.lists.reduce(0) { $0 + $1.words.count }
    return VStack(alignment: .leading, spacing: 12) {
      Text("\(L("wordLists.pack.lists", entry.lists.count)) · \(L("wordLists.pack.wordCount", words))")
        .font(.system(size: 13)).monospacedDigit().foregroundStyle(Palette.mutedForeground)
      Text(entry.pack.name).font(.system(size: 18, weight: .bold)).fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)
      if let first = entry.lists.first {
        Text(L("practice.starter.first", first.name)).font(.system(size: 13)).foregroundStyle(Palette.mutedForeground)
          .fixedSize(horizontal: false, vertical: true)
        VStack(alignment: .leading, spacing: 4) {
          ForEach(Array(first.words.prefix(3).enumerated()), id: \.offset) { _, word in
            Text(word.display).font(.system(size: 15, design: .monospaced)).lineLimit(1)
          }
        }
      }
      Spacer(minLength: 0)
      Button { start(entry) } label: {
        Label(L(starting == entry.catalogId ? "practice.starter.preparing" : "practice.starter.start"), systemImage: "keyboard").frame(maxWidth: .infinity)
      }
      .buttonStyle(.typle(suggested ? .primary : .outline))
      .disabled(starting != nil)
      .accessibilityHint(entry.pack.name)
    }
    .padding(20)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .card()
  }

  private func start(_ entry: OfficialPack) {
    starting = entry.catalogId
    error = nil
    Task {
      defer { starting = nil }
      do {
        let pack = try await app.follow(entry)
        if let first = app.lists.first(where: { $0.packId == pack.id }) { app.practice(listId: first.id) }
      } catch {
        self.error = errorText(error)
      }
    }
  }
}
