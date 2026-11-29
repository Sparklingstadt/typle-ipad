import SwiftUI
import TypleCore

/// 一般 (src/app/settings/page.tsx): the display language, the official packs to add through the tour (the apps have
/// no catalog), and how kana are typed in romaji (the web app's input page, typle-r v2.64.0). The data is always kept on
/// this device: the web app has had no login for the apps since typle-r v2.55.0.
struct GeneralSettingsView: View {
  @Environment(AppModel.self) private var app

  var body: some View {
    PageScroll(maxWidth: 832) {
      PageHeader(title: L("settings.title"), description: L("settings.description")) { EmptyView() }
      language
      packs
      romaji
    }
  }

  private var language: some View {
    settingsCard(icon: "character.book.closed", title: L("settings.language.heading"), description: L("settings.language.description")) {
      LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
        ForEach(AppLanguage.allCases) { language in
          choice(selected: app.language == language, title: L("settings.languageNames.\(language.rawValue)"),
                 subtitle: L("settings.languages.\(language.rawValue)")) { app.setLanguage(language) }
        }
      }
      Text(L("settings.language.note")).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
    }
  }

  private var packs: some View {
    settingsCard(icon: "shippingbox", title: L("settings.packs.heading"), description: L("settings.packs.description")) {
      Button { app.navigate(.welcome) } label: { Label(L("settings.packs.open"), systemImage: "plus") }
        .buttonStyle(.typle(.outline, size: .lg))
        .disabled(app.document == nil)
    }
  }

  /// RomajiInputTable: the kana with more than one spelling, and how ん and っ are typed.
  private var romaji: some View {
    settingsCard(icon: "character.ja", title: L("settings.romaji.heading"), description: L("settings.romaji.description")) {
      VStack(spacing: 0) {
        HStack {
          Text(L("settings.romaji.kana")).frame(width: 80, alignment: .leading)
          Text(L("settings.romaji.keys"))
          Spacer()
        }
        .font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.mutedForeground)
        .padding(.horizontal, 12).padding(.vertical, 8)
        ForEach(romajiExamples + [romajiSyllabicN.kana, romajiSmallTsu.kana], id: \.self) { kana in
          Hairline()
          HStack {
            Text(kana).font(.system(size: 15)).frame(width: 80, alignment: .leading)
            Text(spellings(kana).joined(separator: " · ")).font(.system(size: 14, design: .monospaced))
            Spacer()
          }
          .padding(.horizontal, 12).padding(.vertical, 8)
          .accessibilityElement(children: .combine)
        }
      }
      .outlined(radius: Radius.md)
      Text(L("settings.romaji.syllabicN")).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground).fixedSize(horizontal: false, vertical: true)
      Text(L("settings.romaji.smallTsu")).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground).fixedSize(horizontal: false, vertical: true)
    }
  }

  private func spellings(_ kana: String) -> [String] {
    if kana == romajiSyllabicN.kana { return romajiSyllabicN.romaji }
    if kana == romajiSmallTsu.kana { return romajiSmallTsu.romaji }
    return romajiSpellings(kana)
  }

  private func settingsCard<Content: View>(icon: String, title: String, description: String, @ViewBuilder content: () -> Content) -> some View {
    HStack(alignment: .top, spacing: 16) {
      IconTile(systemName: icon)
      VStack(alignment: .leading, spacing: 12) {
        VStack(alignment: .leading, spacing: 4) {
          Text(title).font(.system(size: 16, weight: .semibold))
          Text(description).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground).fixedSize(horizontal: false, vertical: true)
        }
        content()
      }
    }
    .padding(20)
    .frame(maxWidth: .infinity, alignment: .leading)
    .card()
  }

  /// A choice card like the web's language options: a check and 「使用中」 when chosen, an empty circle otherwise.
  private func choice(selected: Bool, title: String, subtitle: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text(title).font(.system(size: 16, weight: .medium)).foregroundStyle(Palette.foreground)
          Text(subtitle).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
        }
        Spacer()
        if selected {
          HStack(spacing: 4) { Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)); Text(L("settings.language.current")) }
            .font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.foreground)
        } else {
          Circle().strokeBorder(Palette.ring, lineWidth: 1.5).frame(width: 16, height: 16)
        }
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 12)
      .background(selected ? Palette.muted : Palette.card, in: RoundedRectangle(cornerRadius: Radius.md))
      .overlay(RoundedRectangle(cornerRadius: Radius.md).strokeBorder(selected ? Palette.foreground : Palette.border, lineWidth: 1))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}
