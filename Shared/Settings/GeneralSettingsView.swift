import SwiftUI
import TypleCore

/// 一般 (src/app/settings/page.tsx): the display language. How characters are typed is on 入力 (InputSettingsView), and
/// the interests and their official packs on 関心 (InterestsView). The data is always kept on this device: the web app has
/// had no login for the apps since typle-r v2.55.0, so the web's sign-out of every device has no place here.
struct GeneralSettingsView: View {
  @Environment(AppModel.self) private var app

  var body: some View {
    PageScroll(maxWidth: 832) {
      PageHeader(title: L("settings.title"), description: L("settings.description")) { EmptyView() }
      language
    }
  }

  private var language: some View {
    SettingsCard(icon: "character.book.closed", title: L("settings.language.heading"), description: L("settings.language.description")) {
      LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
        ForEach(AppLanguage.allCases) { language in
          choice(selected: app.language == language, title: L("settings.languageNames.\(language.rawValue)"),
                 subtitle: L("settings.languages.\(language.rawValue)")) { app.setLanguage(language) }
        }
      }
      Text(L("settings.language.note")).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
    }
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
