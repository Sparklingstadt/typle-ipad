import SwiftUI
import TypleCore

/// 公式パック (src/app/(workspace)/packs/catalog/page.tsx): every official pack, to follow, open or unfollow. With
/// interests, the packs that fit them come first in a section of their own. Following stays on this page, so that more
/// packs can be followed one after another.
struct CatalogView: View {
  @Environment(AppModel.self) private var app
  @State private var unfollowing: WordPack?
  @State private var error: String?
  @State private var saving = false

  var body: some View {
    let entries = catalogEntries(app.library)
    let split = !app.interests.isEmpty
    let matching = entries.filter { matchesInterests(category: $0.entry.pack.category, tags: $0.entry.pack.tags, app.interests) }
    let others = entries.filter { !matchesInterests(category: $0.entry.pack.category, tags: $0.entry.pack.tags, app.interests) }
    PageScroll {
      VStack(alignment: .leading, spacing: 12) {
        PageHeader(title: L("wordLists.catalog.title"), description: L("wordLists.catalog.description"))
        Button { app.navigate(.lists) } label: { Label(L("wordLists.catalog.back"), systemImage: "arrow.left") }
          .buttonStyle(.typle(.ghost))
          .foregroundStyle(Palette.mutedForeground)
          .padding(.leading, -8)
      }
      if let error { FieldErrorText(text: error) }
      if !split {
        cards(entries)
      } else {
        VStack(alignment: .leading, spacing: 32) {
          VStack(alignment: .leading, spacing: 12) {
            HStack {
              Text(L("wordLists.catalog.matching")).font(.system(size: 16, weight: .bold)).accessibilityAddTraits(.isHeader)
              Spacer()
              Button { app.navigate(.interests) } label: { Text(L("wordLists.catalog.changeInterests")).underline() }
                .buttonStyle(.plain)
                .font(.system(size: 14))
            }
            if matching.isEmpty {
              Text(L("wordLists.catalog.noMatching")).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .overlay(RoundedRectangle(cornerRadius: Radius.xl).strokeBorder(Palette.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
            } else {
              cards(matching)
            }
          }
          if !others.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
              Text(L("wordLists.catalog.others")).font(.system(size: 16, weight: .bold)).accessibilityAddTraits(.isHeader)
              cards(others)
            }
          }
        }
      }
    }
    .sheet(item: $unfollowing) { pack in UnfollowSheet(pack: pack) }
  }

  private func cards(_ items: [CatalogEntry]) -> some View {
    VStack(spacing: 0) {
      ForEach(Array(items.enumerated()), id: \.element.entry.catalogId) { index, item in
        if index > 0 { Hairline() }
        card(item)
      }
    }
    .card()
  }

  private func card(_ item: CatalogEntry) -> some View {
    let entry = item.entry
    // Following takes one of the followed packs, not lists: their lists are not counted in maxLists.
    let full = app.followedPackCount >= maxFollowedPacks
    let owned = item.followed ? (app.packs.first { $0.origin?.catalogId == entry.catalogId } ?? app.packs.first { $0.id == entry.catalogId }) : nil
    let words = entry.lists.reduce(0) { $0 + $1.words.count }
    return HStack(alignment: .center, spacing: 16) {
      VStack(alignment: .leading, spacing: 6) {
        Text(entry.pack.name).font(.system(size: 16, weight: .bold)).fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)
        WrapLayout(spacing: 4, lineSpacing: 4) { LabelChips(category: entry.pack.category, tags: entry.pack.tags) }
        Text("\(L("wordLists.pack.lists", entry.lists.count)) · \(L("wordLists.pack.wordCount", words))")
          .font(.system(size: 13)).monospacedDigit().foregroundStyle(Palette.mutedForeground)
        if !item.followed && full {
          Text(L("wordLists.catalog.full", maxFollowedPacks)).font(.system(size: 13)).foregroundStyle(Palette.mutedForeground)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      HStack(spacing: 8) {
        if let owned {
          Button { app.navigate(.packs(pack: owned.id, list: nil)) } label: { Label(L("wordLists.catalog.open"), systemImage: "arrow.up.forward.square") }
            .buttonStyle(.typle(.outline))
        }
        if item.followed {
          Button {} label: { Label(L("wordLists.catalog.following"), systemImage: "checkmark") }
            .buttonStyle(.typle(.primary))
            .disabled(true)
          if let owned {
            Button { unfollowing = owned } label: { Label(L("wordLists.follow.unfollow"), systemImage: "person.badge.minus") }
              .buttonStyle(.typle(.outline))
              .disabled(saving)
              .accessibilityLabel(L("wordLists.catalog.unfollowPack", entry.pack.name))
          }
        } else {
          Button { follow(entry) } label: { Label(L("wordLists.catalog.follow"), systemImage: "plus") }
            .buttonStyle(.typle(.primary))
            .disabled(full || saving)
            .accessibilityLabel(L("wordLists.catalog.followPack", entry.pack.name))
        }
      }
    }
    .padding(.horizontal, 20)
    .padding(.vertical, 16)
  }

  private func follow(_ entry: OfficialPack) {
    Task {
      saving = true
      defer { saving = false }
      do {
        let pack = try await app.follow(entry)
        error = nil
        app.notify(L("wordLists.catalog.followed", pack.name))
      } catch {
        self.error = errorText(error)
      }
    }
  }
}
