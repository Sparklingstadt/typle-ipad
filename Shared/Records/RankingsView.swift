import SwiftUI
import TypleCore

/// Each list's personal best (src/components/Rankings/RankingsView.tsx): the lists by pack, and for a chosen list its
/// figures, time trend and top records. Rank 1 is the best every other screen shows. On a wide page the lists and one
/// of them are side by side; on a narrow one a list opens in place of them.
struct RankingsView: View {
  @Environment(AppModel.self) private var app
  @State private var order = RankOrder.accuracy
  @State private var sort = ListSort.recent
  @State private var device: String?
  @State private var width: CGFloat = 0

  /// Wide enough for the lists (320pt) beside the table of the top records.
  private var wide: Bool { width >= 1040 }

  var body: some View {
    PageScroll(maxWidth: 1088) {
      PageHeader(title: L("rankings.title"), description: L("rankings.intro"))
      if app.lists.allSatisfy(\.records.isEmpty) { empty } else { content }
    }
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
  }

  @ViewBuilder
  private var content: some View {
    let devices = deviceOptions(app.lists.flatMap(\.records))
    let packs = sortPackRankings(packRankings(app.packs, app.lists.map { listRanking($0, device: device, order: order, mode: app.rankingsMode) }),
                                 sort: sort, locale: Localization.locale)
    let requested = app.lists.first { $0.id == app.rankingsList }
    // On a wide page something is always open.
    let selected = requested ?? (wide ? defaultRanking(packs)?.list : nil)
    // Normal, recall and Handwriting runs are ranked apart, as /rankings?mode= does.
    SegmentedPills(options: PracticeMode.allCases.map { ($0, L("rankings.mode.\($0.rawValue)")) },
                   selection: Binding(get: { app.rankingsMode }, set: { app.rankingsMode = $0 }))
      .fixedSize()
      .accessibilityLabel(L("rankings.mode.label"))
    filters(devices)
    if wide {
      HStack(alignment: .top, spacing: 24) {
        RankingListView(packs: packs, selectedId: selected?.id, filtered: device != nil, sort: $sort, onChoose: { app.rankingsList = $0 })
          .frame(width: 320)
        if let selected { detail(selected, devices, onBack: nil) }
      }
    } else if let selected {
      detail(selected, devices, onBack: { app.rankingsList = nil })
    } else {
      RankingListView(packs: packs, selectedId: nil, filtered: device != nil, sort: $sort, onChoose: { app.rankingsList = $0 })
    }
  }

  private func detail(_ list: WordList, _ devices: [DeviceOption], onBack: (() -> Void)?) -> some View {
    RankingDetailView(list: list, device: device, deviceName: deviceName(device, devices), order: order, mode: app.rankingsMode,
                      onBack: onBack, onShowAllDevices: { device = nil })
      // "Show all" and "include other word counts" start closed for each list.
      .id(list.id)
      .frame(maxWidth: .infinity, alignment: .topLeading)
  }

  private func filters(_ devices: [DeviceOption]) -> some View {
    HStack(spacing: 10) {
      Menu {
        Picker(L("rankings.filter.device"), selection: Binding(get: { device }, set: choose(device:))) {
          Text(L("rankings.filter.allDevices")).tag(String?.none)
          ForEach(devices, id: \.value) { option in Text(deviceName(option.value, devices)).tag(String?.some(option.value)) }
        }
        .menuPicker()
      } label: {
        FilterLabel(name: L("rankings.filter.device"), value: device == nil ? L("records.filterMenu.all") : deviceName(device, devices))
      }
      .plainMenu()
      SegmentedPills(options: [(RankOrder.accuracy, L("rankings.order.accuracy")), (RankOrder.speed, L("rankings.order.speed"))], selection: $order)
      HStack(spacing: 4) {
        Image(systemName: "info.circle").font(.system(size: 11))
        Text(L(order == .accuracy ? "rankings.orderNotes.accuracy" : "rankings.orderNotes.speed"))
      }
      .font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
    }
  }

  /// A device's name; one deleted since says so, as its records stay.
  private func deviceName(_ value: String?, _ devices: [DeviceOption]) -> String {
    guard let value else { return "" }
    let name = Format.recordDevice(devices.first { $0.value == value }?.device)
    return value == noDevice || deviceExists(app.devices, id: value) ? name : L("rankings.filter.deleted", name)
  }

  /// On a wide page a list without runs of the chosen mode on the new device is closed, so that one with runs opens.
  private func choose(device next: String?) {
    if wide, let list = app.lists.first(where: { $0.id == app.rankingsList }),
       !recordsOfMode(list.records, app.rankingsMode).contains(where: { matchesDevice($0, next) }) {
      app.rankingsList = nil
    }
    device = next
  }

  private var empty: some View {
    VStack(spacing: 12) {
      IconTile(systemName: "trophy")
      Text(L("rankings.empty.title")).font(.system(size: 16, weight: .semibold))
      Text(L("rankings.empty.description")).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
        .multilineTextAlignment(.center).frame(maxWidth: 448)
      HStack(spacing: 8) {
        Button { app.navigate(.practice) } label: { Label(L("rankings.empty.practice"), systemImage: "keyboard") }.buttonStyle(.typle(.primary, size: .lg))
        Button { app.navigate(.createPack) } label: { Label(L("rankings.empty.create"), systemImage: "plus") }.buttonStyle(.typle(.outline, size: .lg))
      }
    }
    .emptyBox()
  }
}

extension View {
  /// The dashed box of a page or part with nothing to show yet (EmptyState).
  func emptyBox() -> some View {
    frame(maxWidth: .infinity)
      .padding(40)
      .overlay(RoundedRectangle(cornerRadius: Radius.xl).strokeBorder(Palette.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
  }
}
