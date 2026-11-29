import SwiftUI
import TypleCore
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// The web app's layout (src/app/layout.tsx): a 56pt top bar, and below it the sidebar beside the page when the
/// window is at least 1280pt wide, or a drawer opened from the menu button when it is narrower.
struct RootView: View {
  @Environment(AppModel.self) private var app
  @Environment(\.colorScheme) private var systemScheme
  @State private var drawerOpen = false

  var body: some View {
    GeometryReader { proxy in
      let wide = proxy.size.width >= 1280
      VStack(spacing: 0) {
        TopBar(showsMenu: !wide, onMenu: { withAnimation(.easeOut(duration: 0.2)) { drawerOpen = true } })
        HStack(spacing: 0) {
          if wide {
            ScrollView { NavList(onNavigate: {}).padding(12) }
              .frame(width: 240)
              .background(Palette.background)
              .hairline(.trailing)
          }
          page.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
      }
      .overlay(alignment: .leading) {
        if drawerOpen && !wide {
          ZStack(alignment: .leading) {
            Color.black.opacity(0.5).ignoresSafeArea()
              .onTapGesture { closeDrawer() }
              .accessibilityLabel(L("nav.closeMenu"))
              .accessibilityAddTraits(.isButton)
            Drawer(onClose: closeDrawer)
              .frame(width: 288)
              .transition(.move(edge: .leading))
          }
        }
      }
    }
    .overlay(alignment: .bottom) { ToastView() }
    .background(Palette.background)
    .tint(Palette.primary)
    .foregroundStyle(Palette.foreground)
    .environment(\.locale, app.language.locale)
    .preferredColorScheme(app.appearance == .system ? nil : app.appearance == .dark ? .dark : .light)
    // Text comes from the chosen language's bundle, so the whole tree is rebuilt when it changes.
    .id(app.language)
  }

  private func closeDrawer() {
    withAnimation(.easeOut(duration: 0.2)) { drawerOpen = false }
  }

  @ViewBuilder
  private var page: some View {
    if app.route == .general {
      // Settings stay reachable when the data cannot be read, to switch where it is kept.
      GeneralSettingsView()
    } else if app.route == .input {
      InputSettingsView()
    } else if app.document == nil {
      if let error = app.loadError {
        PageScroll {
          VStack(alignment: .leading, spacing: 12) {
            Label(L("errors.loadFailed"), systemImage: "exclamationmark.triangle").font(.headline).foregroundStyle(Palette.destructive)
            Text(error).font(.system(size: 14))
            HStack {
              Button(L("common.retry")) { Task { await app.reload() } }.buttonStyle(.typle())
              Button(L("nav.links.general")) { app.navigate(.general) }.buttonStyle(.typle(.outline))
            }
          }
          .padding(24)
          .card()
        }
      } else {
        LoadingPage(route: app.route).frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    } else {
      switch app.route {
      case .home: HomeView()
      case .welcome: WelcomeTourView()
      case .practice: PracticeView()
      case .records: RecordsView()
      case .rankings: RankingsView()
      case .packs(let pack, let list): PacksView(highlightPack: pack, highlightList: list)
      case .words(let listId): WordsView(listId: listId)
      case .newList(let pack): ListEditorView(listId: nil, packId: pack).id(pack ?? "")
      case .editList(let id): ListEditorView(listId: id).id(id)
      case .createPack: PackEditorView(packId: nil)
      case .editPack(let id): PackEditorView(packId: id).id(id)
      case .catalog: CatalogView()
      case .interests: InterestsView()
      case .general: GeneralSettingsView()
      case .input: InputSettingsView()
      case .devices: DevicesView()
      }
    }
  }
}

/// A save's confirmation at the bottom of the window, gone after 4 s (the web app's SaveNotification). Read out when it
/// appears.
private struct ToastView: View {
  @Environment(AppModel.self) private var app

  var body: some View {
    ZStack {
      if let toast = app.toast {
        Label(toast.text, systemImage: "checkmark.circle.fill")
          .labelStyle(TightLabelStyle())
          .font(.system(size: 14, weight: .medium))
          .foregroundStyle(Palette.foreground)
          .padding(.horizontal, 16)
          .padding(.vertical, 12)
          .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.lg))
          .outlined(radius: Radius.lg)
          .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
          .padding(.bottom, 24)
          .padding(.horizontal, 24)
          .transition(.move(edge: .bottom).combined(with: .opacity))
          .id(toast.id)
          .onTapGesture { app.dismissToast(toast) }
          .task(id: toast.id) {
            announce(toast.text)
            try? await Task.sleep(for: .seconds(4))
            withAnimation(.easeOut(duration: 0.2)) { app.dismissToast(toast) }
          }
      }
    }
    .animation(.easeOut(duration: 0.2), value: app.toast)
  }

  private func announce(_ text: String) {
    #if os(macOS)
    NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    #else
    UIAccessibility.post(notification: .announcement, argument: text)
    #endif
  }
}
