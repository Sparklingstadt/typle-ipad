import SwiftUI
import TypleCore

/// The top bar (src/components/Navbar): menu button when narrow, the brand, and on the right where data is saved and
/// the light and dark switch. The web app's login button has no place here since typle-r v2.55.0 (no login for apps).
struct TopBar: View {
  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var scheme
  var showsMenu: Bool
  var onMenu: () -> Void

  var body: some View {
    HStack(spacing: 4) {
      if showsMenu {
        Button(action: onMenu) { Image(systemName: "line.3.horizontal").font(.system(size: 18)) }
          .buttonStyle(.typle(.ghost, size: .iconLg))
          .accessibilityLabel(L("nav.openMenu"))
      }
      Brand { app.navigate(.home) }
      Spacer(minLength: 8)
      StorageBadge()
      Button {
        app.setAppearance(scheme == .dark ? .light : .dark)
      } label: {
        Image(systemName: scheme == .dark ? "moon" : "sun.max").font(.system(size: 18))
      }
      .buttonStyle(.typle(.ghost, size: .iconLg))
      .accessibilityLabel(L("nav.theme.label"))
      .accessibilityValue(L(scheme == .dark ? "nav.theme.toLight" : "nav.theme.toDark"))
    }
    .padding(.horizontal, 12)
    .frame(height: 56)
    .background(Palette.background)
    .hairline(.bottom)
  }
}

/// The black keyboard tile and 「Typle」 (src/components/Navbar/Brand.tsx).
struct Brand: View {
  var action: () -> Void
  var body: some View {
    Button(action: action) {
      HStack(spacing: 10) {
        Image(systemName: "keyboard")
          .font(.system(size: 13, weight: .medium))
          .foregroundStyle(Palette.primaryForeground)
          .frame(width: 28, height: 28)
          .background(Palette.primary, in: RoundedRectangle(cornerRadius: 7))
        Text("Typle").font(.system(size: 18, weight: .bold)).foregroundStyle(Palette.foreground)
      }
      .padding(.horizontal, 4)
      .frame(height: 40)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(L("nav.links.home"))
  }
}
