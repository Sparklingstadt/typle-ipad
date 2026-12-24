import SwiftUI
import TypleCore

/// Every record, newest first and grouped by day, filtered by pack, list and device (src/components/Records/RecordHistory.tsx).
struct RecordsView: View {
  @Environment(AppModel.self) private var app
  @State private var packFilter: String?
  @State private var listFilter: String?
  @State private var deviceFilter: String?
  /// How many of the filtered records are shown; 「さらに表示」 adds a page.
  @State private var shown = Self.pageSize
  @State private var deleting: RecordRow?
  @State private var status: StatusMessage?

  private static let pageSize = 50

  var body: some View {
    let all = recordRows(app.lists)
    let rows = filterRows(all, pack: packFilter, list: listFilter, device: deviceFilter)
    let selected = app.lists.first { $0.id == listFilter }
    PageScroll {
      PageHeader(title: L("records.title"), description: L("records.intro"))
      if let status { StatusLabel(status: status) }
      if all.isEmpty {
        empty(title: L("records.empty.title"), description: L("records.empty.description")) {
          Button { app.navigate(.practice) } label: { Label(L("records.empty.practice"), systemImage: "keyboard") }.buttonStyle(.typle())
        }
      } else {
        filters(all, count: rows.count)
        if let selected, !selected.records.isEmpty { ListSummaryView(list: selected) }
        if rows.isEmpty { filteredEmpty(selected) } else { history(rows) }
      }
    }
    // Opened from a list's 「練習記録を見る」, like /records?list=<id>.
    .onAppear {
      guard let id = app.recordsList else { return }
      listFilter = id
      app.recordsList = nil
    }
    // Other records start from the first page again.
    .onChange(of: [packFilter, listFilter, deviceFilter]) { shown = Self.pageSize }
    .confirmationDialog(L("records.delete.title"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                        titleVisibility: .visible, presenting: deleting) { row in
      Button(L("common.delete.confirm"), role: .destructive) { delete(row) }
    } message: { row in
      Text(deleteDetails(row))
    }
  }

  // MARK: Filters

  private func filters(_ all: [RecordRow], count: Int) -> some View {
    let packs = packRecordOptions(app.packs, app.lists, selected: packFilter)
    // With a pack chosen the lists are only its lists, named by their level.
    let lists = app.lists.filter { (packFilter == nil || $0.packId == packFilter) && (!$0.records.isEmpty || $0.id == listFilter) }
    let devices = deviceOptions(all.map(\.record))
    let filtered = packFilter != nil || listFilter != nil || deviceFilter != nil
    let listName = { (list: WordList) in packFilter == nil ? practiceNameString(list) : levelName(list) }
    return FlowLayout(spacing: 8, lineSpacing: 8, alignment: .leading) {
      filter(L("records.filter.pack"), all: L("records.filter.allPacks"), selection: Binding(get: { packFilter }, set: choose(pack:)),
             options: packs.map { ($0.pack.id, $0.pack.name, $0.count) })
      filter(L("records.filter.list"), all: L("records.filter.allLists"), selection: $listFilter,
             options: lists.map { ($0.id, listName($0), $0.records.count) })
      filter(L("records.filter.device"), all: L("records.filter.allDevices"), selection: $deviceFilter,
             options: devices.map { ($0.value, Format.recordDevice($0.device), $0.count) })
      if filtered { Button(L("records.filter.clear"), action: clear).buttonStyle(.typle(.ghost)) }
      Text(filtered ? L("records.filter.filteredCount", count, all.count) : L("records.filter.count", all.count))
        .font(.system(size: 14)).monospacedDigit().foregroundStyle(Palette.mutedForeground)
        .padding(.horizontal, 8)
        .frame(height: 36)
    }
  }

  private func filter(_ name: String, all: String, selection: Binding<String?>, options: [(value: String, label: String, count: Int)]) -> some View {
    Menu {
      Picker(name, selection: selection) {
        Text(all).tag(String?.none)
        ForEach(options, id: \.value) { option in
          Text(L("records.filterMenu.option", option.label, option.count)).tag(String?.some(option.value))
        }
      }
      .menuPicker()
    } label: {
      FilterLabel(name: name, value: options.first { $0.value == selection.wrappedValue }?.label ?? L("records.filterMenu.all"))
    }
    .plainMenu()
  }

  /// A list outside the chosen pack is dropped, so that the filters never ask for nothing.
  private func choose(pack: String?) {
    if let pack, app.lists.first(where: { $0.id == listFilter })?.packId != pack { listFilter = nil }
    packFilter = pack
  }

  private func clear() {
    packFilter = nil
    listFilter = nil
    deviceFilter = nil
  }

  // MARK: The records

  private func history(_ rows: [RecordRow]) -> some View {
    let page = Array(rows.prefix(shown))
    let missing = page.contains { $0.record.accuracy == nil || $0.record.wordCount == nil }
    return VStack(alignment: .leading, spacing: 24) {
      VStack(alignment: .leading, spacing: 12) {
        columns
        ForEach(groupByDay(page), id: \.day) { group in
          VStack(alignment: .leading, spacing: 10) {
            HStack {
              Text(dayHeading(group.day)).font(.system(size: 14, weight: .bold))
              Spacer()
              Text(L("records.day.summary", group.rows.count, Format.total(group.seconds))).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
            }
            .padding(.horizontal, 4)
            .padding(.top, 8)
            VStack(spacing: 0) {
              ForEach(group.rows.indices, id: \.self) { index in
                if index > 0 { Hairline() }
                RecordRowView(row: group.rows[index], showList: listFilter == nil, inPack: packFilter != nil) { deleting = group.rows[index] }
              }
            }
            .card()
          }
        }
      }
      if rows.count > shown {
        Button(L("records.more", rows.count - shown)) { shown += Self.pageSize }
          .buttonStyle(.typle(.outline))
          .frame(maxWidth: .infinity)
      }
      Text(L("records.note") + (missing ? L("records.noteMissing") : "")).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  /// When and on what the run was, its result, and what becomes the list's best when it is the best (RecordDeleteDetails).
  private func deleteDetails(_ row: RecordRow) -> String {
    let record = row.record
    let day = parseDate(record.date).map(dayHeading) ?? ""
    var lines = [
      L("records.delete.description", practiceNameString(row.list)),
      "\(day) \(Format.time(record.date)) · \(Format.device(record.device))",
      [Format.duration(record.time), L("records.delete.accuracy", formatAccuracy(record.accuracy)),
       L("records.delete.mistakes", record.mistakes.map(String.init) ?? "—")].joined(separator: " · "),
    ]
    if row.best {
      lines.append(nextBest(row.list, without: record).map { L("records.delete.bestNext", Format.duration($0.time), formatAccuracy($0.accuracy)) }
        ?? L("records.delete.bestLast"))
    }
    return lines.joined(separator: "\n")
  }

  /// 「今日 · 10月20日（火）」 for today and yesterday, the date alone for other days.
  private func dayHeading(_ day: Date) -> String {
    switch dayKind(day) {
    case .today, .yesterday: return L("records.day.heading", Format.day(day), Format.dateWithWeekday(day))
    case .thisYear, .otherYear: return Format.dateWithWeekday(day)
    }
  }

  private var columns: some View {
    HStack(spacing: 16) {
      Text(L("records.columns.time")).frame(width: 52, alignment: .leading)
      Text(L(listFilter == nil ? "records.columns.listDevice" : "records.columns.deviceWords")).frame(maxWidth: .infinity, alignment: .leading)
      Text(L("records.columns.duration")).frame(width: 90, alignment: .trailing)
      Text(L("records.columns.accuracy")).frame(width: 70, alignment: .trailing)
      Text(L("records.columns.perWord")).frame(width: 84, alignment: .trailing)
      Text(L("records.columns.mistakes")).frame(width: 44, alignment: .trailing)
      Color.clear.frame(width: 32, height: 1)
    }
    .font(.system(size: 12))
    .foregroundStyle(Palette.mutedForeground)
    .padding(.horizontal, 20)
  }

  /// The filters leave nothing: the chosen list was never practised, or other filters are too narrow.
  private func filteredEmpty(_ list: WordList?) -> some View {
    let unpractised = list.flatMap { $0.records.isEmpty ? $0 : nil }
    return empty(title: unpractised.map { L("records.filteredEmpty.listTitle", practiceNameString($0)) } ?? L("records.filteredEmpty.title"),
                 description: L(unpractised == nil ? "records.filteredEmpty.description" : "records.filteredEmpty.listDescription")) {
      HStack(spacing: 8) {
        if let list {
          Button { app.practice(listId: list.id) } label: { Label(L("records.filteredEmpty.practiceList"), systemImage: "keyboard") }.buttonStyle(.typle())
        }
        Button(L("records.filter.clear"), action: clear).buttonStyle(.typle(.outline))
      }
    }
  }

  private func empty<Actions: View>(title: String, description: String, @ViewBuilder actions: () -> Actions) -> some View {
    VStack(spacing: 12) {
      IconTile(systemName: "clock.arrow.circlepath")
      Text(title).font(.system(size: 16, weight: .semibold))
      Text(description).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
      actions()
    }
    .multilineTextAlignment(.center)
    .emptyBox()
  }

  private func delete(_ row: RecordRow) {
    Task {
      status = await .of {
        try await app.deleteRecord(row.record, listId: row.list.id)
        return L("records.delete.done", practiceNameString(row.list), Format.date(row.record.date))
      }
    }
  }
}
