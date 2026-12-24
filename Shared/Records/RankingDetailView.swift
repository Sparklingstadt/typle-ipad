import SwiftUI
import TypleCore

/// One list's rankings (src/components/Rankings/RankingDetail.tsx): its figures, the time trend and the top records, in
/// the chosen order. Runs at another word count than the list has now are left out until asked for.
struct RankingDetailView: View {
  @Environment(AppModel.self) private var app
  var list: WordList
  var device: String?
  var deviceName: String
  var order: RankOrder
  var mode: PracticeMode
  /// Goes back to the lists; nil while they are beside this.
  var onBack: (() -> Void)?
  var onShowAllDevices: () -> Void
  /// Rank the runs at other word counts too.
  @State private var includeOthers = false
  /// Every ranked record instead of the top ones.
  @State private var showAll = false

  var body: some View {
    let ranking = listRanking(list, device: device, order: order, includeOthers: includeOthers, mode: mode)
    // The counts and the empty state follow the chosen mode, on every device.
    let modeRecords = recordsOfMode(list.records, mode)
    VStack(alignment: .leading, spacing: 24) {
      if let onBack {
        Button(action: onBack) {
          HStack(spacing: 6) { Image(systemName: "arrow.left").font(.system(size: 12)); Text(L("rankings.detail.back")) }
            .font(.system(size: 13, weight: .medium))
        }
        .buttonStyle(.plain)
      }
      heading(modeRecords)
      if let best = ranking.best {
        figures(ranking, best: best)
        trend(ranking)
        top(ranking)
        if !ranking.others.isEmpty { otherWordCounts(ranking) }
      } else {
        empty(modeRecords)
      }
    }
    .padding(24)
    .card()
  }

  private func heading(_ records: [StoredRecord]) -> some View {
    HStack(alignment: .top) {
      VStack(alignment: .leading, spacing: 6) {
        PracticeNameText(list: list).font(.system(size: 22, weight: .bold)).fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)
        Text([L("rankings.detail.words", list.words.count), L("rankings.detail.records", records.count),
              lastPracticed(records).map { L("rankings.detail.lastPracticed", Format.day($0)) }].compactMap { $0 }.joined(separator: "  ·  "))
          .font(.system(size: 13)).foregroundStyle(Palette.mutedForeground)
      }
      Spacer()
      if !records.isEmpty {
        Button { app.showRecords(listId: list.id) } label: {
          HStack(spacing: 6) { Text(L("rankings.detail.viewRecords")); Image(systemName: "arrow.right").font(.system(size: 11)) }
        }
        .buttonStyle(.typle(.ghost))
        .fixedSize()
      }
      practiceButton(.primary)
    }
  }

  private func practiceButton(_ variant: TypleButtonStyle.Variant) -> some View {
    Button { app.practice(listId: list.id) } label: { Label(L("rankings.detail.practice"), systemImage: "keyboard") }
      .buttonStyle(.typle(variant))
      .fixedSize()
  }

  /// No ranked record: the list has none of the mode, or only on other devices.
  private func empty(_ records: [StoredRecord]) -> some View {
    let elsewhere = device != nil && !records.isEmpty
    return VStack(spacing: 12) {
      IconTile(systemName: "trophy")
      VStack(spacing: 4) {
        Text(elsewhere ? L("rankings.detail.noDeviceRecords.title", deviceName) : L("rankings.detail.notPractised.title"))
          .font(.system(size: 16, weight: .semibold))
        Text(elsewhere ? L("rankings.detail.noDeviceRecords.description", records.count) : L("rankings.detail.notPractised.description"))
          .font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
      }
      .multilineTextAlignment(.center)
      if elsewhere {
        Button(L("rankings.detail.noDeviceRecords.showAll"), action: onShowAllDevices).buttonStyle(.typle(.outline))
      } else {
        practiceButton(.outline)
      }
    }
    .emptyBox()
  }

  // MARK: Figures and trend

  private func figures(_ ranking: ListRanking, best: StoredRecord) -> some View {
    let stats = rankingStats(ranking.ranked)
    let gap = (stats.recentTime ?? best.time) - best.time
    return HStack(spacing: 12) {
      figure(L("rankings.detail.stats.best"),
             note: L("rankings.detail.stats.bestNote", best.accuracy.map { formatAccuracy($0) } ?? L("rankings.detail.stats.noAccuracy"),
                     parseDate(best.date).map { Format.day($0) } ?? ""), highlight: true) {
        SecondsText(seconds: best.time, size: 24, weight: .medium)
      }
      figure(L("rankings.detail.stats.recentAverage", stats.recentCount),
             note: gap > 0.005 ? L("rankings.detail.stats.gap", Format.seconds(gap)) : L("rankings.detail.stats.sameAsBest")) {
        SecondsText(seconds: stats.recentTime ?? best.time, size: 24, weight: .medium)
      }
      figure(L("rankings.detail.stats.accuracy"), note: L("rankings.detail.stats.recent", stats.recentCount)) {
        ValueWithUnit(value: stats.recentAccuracy.map { String(format: "%.1f", $0) } ?? "—", unit: stats.recentAccuracy == nil ? "" : "%", size: 24)
      }
      figure(L("rankings.detail.stats.runs"),
             note: ranking.fallback || includeOthers ? L("rankings.detail.stats.allWordCounts") : L("rankings.detail.stats.atCount", list.words.count)) {
        ValueWithUnit(value: "\(ranking.ranked.count)", unit: L("rankings.detail.stats.runsUnit"), size: 24)
      }
    }
    .fixedSize(horizontal: false, vertical: true)
  }

  private func figure<Value: View>(_ term: String, note: String, highlight: Bool = false, @ViewBuilder value: () -> Value) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 4) {
        if highlight { Image(systemName: "trophy").font(.system(size: 11)).foregroundStyle(Palette.amber) }
        Text(term)
      }
      .font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
      value().minimumScaleFactor(0.6).lineLimit(1)
      Text(note).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground).fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .padding(14)
    .background(highlight ? Palette.amberSoft.opacity(0.35) : Palette.card, in: RoundedRectangle(cornerRadius: Radius.xl))
    .outlined(color: highlight ? Palette.amberBorder : Palette.border)
    .accessibilityElement(children: .combine)
  }

  private func trend(_ ranking: ListRanking) -> some View {
    let points = rankingStats(ranking.ranked).points
    return VStack(alignment: .leading, spacing: 10) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Text(L("rankings.detail.trend.title")).font(.system(size: 14, weight: .bold))
        Text(L("rankings.detail.trend.recent", points.count)).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
      }
      if points.count > 1 {
        TrendChart(points: points.map { TrendPoint(date: $0.date, value: $0.value) }, scale: speedScale(points.map { $0.value }))
          .padding(14)
          .callout(.muted)
      } else {
        Text(L("rankings.detail.trend.needTwo")).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
          .padding(14).frame(maxWidth: .infinity, alignment: .leading)
          .callout(.muted)
      }
    }
  }

  // MARK: The top records

  private func top(_ ranking: ListRanking) -> some View {
    let shown = showAll ? ranking.ranked : Array(ranking.ranked.prefix(rankingTop))
    return VStack(alignment: .leading, spacing: 4) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Text(L("rankings.detail.top.title")).font(.system(size: 14, weight: .bold))
        Text(L(order == .accuracy ? "rankings.detail.top.accuracy" : "rankings.detail.top.speed") + (device == nil ? "" : " · \(deviceName)"))
          .font(.system(size: 14)).foregroundStyle(Palette.mutedForeground).lineLimit(1)
        Spacer()
        Text(L("rankings.detail.top.shown", shown.count, ranking.ranked.count)).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground).fixedSize()
      }
      HStack(spacing: 12) {
        Text(L("rankings.detail.columns.rank")).frame(width: 36, alignment: .leading)
        Text(L("records.columns.duration")).frame(width: 130, alignment: .leading)
        Text(L("records.columns.accuracy")).frame(width: 60, alignment: .leading)
        Text(L("records.columns.mistakes")).frame(width: 46, alignment: .leading)
        Text(L("rankings.detail.columns.device")).frame(maxWidth: .infinity, alignment: .leading)
        Text(L("rankings.detail.columns.date")).frame(width: 110, alignment: .trailing)
      }
      .font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
      .padding(.horizontal, 8).padding(.vertical, 8)
      .hairline(.bottom)
      ForEach(shown.indices, id: \.self) { index in row(shown[index], rank: index + 1) }
      if ranking.ranked.count > rankingTop {
        Button(showAll ? L("rankings.detail.top.showTop", rankingTop) : L("rankings.detail.top.showAll", ranking.ranked.count)) { showAll.toggle() }
          .buttonStyle(.typle(.ghost, size: .sm))
      }
      if ranking.ranked.contains(where: { $0.accuracy == nil }) {
        Text(L("rankings.detail.top.oldAccuracy")).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
          .fixedSize(horizontal: false, vertical: true).padding(.top, 4)
      }
    }
  }

  private func row(_ record: StoredRecord, rank: Int) -> some View {
    let today = parseDate(record.date).map { dayKind($0) == .today } ?? false
    let removed = record.device.map { !deviceExists(app.devices, id: $0.id) } ?? false
    return HStack(spacing: 12) {
      RankBadge(rank: rank).frame(width: 36, alignment: .leading)
      HStack(spacing: 6) {
        SecondsText(seconds: record.time)
        if record.wordCount != list.words.count {
          Text(record.wordCount.map { L("rankings.detail.top.words", $0) } ?? L("rankings.detail.top.unknownWords"))
            .font(.system(size: 11)).foregroundStyle(Palette.mutedForeground).lineLimit(1)
            .padding(.horizontal, 4)
            .outlined(radius: 4)
        }
      }
      .frame(width: 130, alignment: .leading)
      Text(formatAccuracy(record.accuracy)).font(.system(size: 14)).monospacedDigit().frame(width: 60, alignment: .leading)
      Text(record.mistakes.map(String.init) ?? "—").font(.system(size: 14)).foregroundStyle(Palette.mutedForeground).frame(width: 46, alignment: .leading)
      HStack(spacing: 6) {
        Text(record.device == nil ? "—" : Format.device(record.device)).font(.system(size: 14)).lineLimit(1)
        // A deleted device lives on in its records.
        if removed { Text(L("rankings.detail.top.deleted")).font(.system(size: 11)).foregroundStyle(Palette.mutedForeground).fixedSize() }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      Text(Format.date(record.date)).font(.system(size: 13, weight: today ? .medium : .regular)).lineLimit(1)
        .foregroundStyle(today ? Palette.success : Palette.mutedForeground).frame(width: 110, alignment: .trailing)
    }
    .padding(.horizontal, 8)
    .frame(height: 44)
    .background(rank == 1 ? Palette.amberSoft.opacity(0.4) : .clear)
    .accessibilityElement(children: .combine)
  }

  // MARK: Other word counts

  /// Runs at another word count are not comparable by time, so they are explained rather than silently mixed in.
  private func otherWordCounts(_ ranking: ListRanking) -> some View {
    let detail = ranking.otherCounts.map { item in
      item.wordCount.map { L("rankings.detail.others.words", $0, item.count) } ?? L("rankings.detail.others.old", item.count)
    }.joined(separator: L("rankings.detail.others.separator"))
    return HStack(alignment: .top, spacing: 10) {
      Image(systemName: "clock.arrow.circlepath").font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
      Group {
        if ranking.fallback {
          Text(L("rankings.detail.others.fallback", list.words.count, detail))
        } else if includeOthers {
          Text(L("rankings.detail.others.included", detail))
        } else {
          Text(L("rankings.detail.others.excluded", ranking.others.count)).fontWeight(.medium).foregroundStyle(Palette.foreground)
            + Text(L("rankings.detail.others.excludedNote", detail))
        }
      }
      .foregroundStyle(Palette.mutedForeground)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      if !ranking.fallback {
        Button(L(includeOthers ? "rankings.detail.others.exclude" : "rankings.detail.others.include")) { includeOthers.toggle() }
          .buttonStyle(.typle(.outline, size: .sm))
          .fixedSize()
      }
    }
    .font(.system(size: 13))
    .padding(.horizontal, 14)
    .padding(.vertical, 12)
    .callout(.muted)
  }
}
