import SwiftUI
import TypleCore

/// The lists of the best records, by pack (src/components/Rankings/RankingList.tsx). Packs without a record are grouped
/// below, so they can still be opened and practised: a pack of one list shows that list, a pack of several is one
/// button that opens its first list. `packs` arrive sorted.
struct RankingListView: View {
  var packs: [PackRanking]
  var selectedId: String?
  /// Whether the records are of one device only.
  var filtered: Bool
  @Binding var sort: ListSort
  var onChoose: (String) -> Void
  @State private var query = ""

  private typealias Match = (item: PackRanking, rows: [ListRanking])

  var body: some View {
    // The lists that match, per pack; a pack stays when any of its lists does.
    let matches: [Match] = packs.compactMap { item in
      let rows = matchingRankings(item, query)
      return rows.isEmpty ? nil : (item, rows)
    }
    let practised = matches.filter { $0.item.practiceCount > 0 }
    let unpractised = matches.filter { $0.item.practiceCount == 0 }
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 12) {
        SearchField(prompt: L("rankings.list.search"), text: $query)
        sortMenu
      }
      .padding(12)
      Hairline()
      if !practised.isEmpty {
        VStack(alignment: .leading, spacing: 2) {
          ForEach(practised, id: \.item.id) { match in
            if match.item.items.count == 1 {
              row(match.rows[0], grouped: false)
            } else {
              heading(match.item)
              ForEach(match.rows) { row($0, grouped: true) }
            }
          }
        }
        .padding(6)
      }
      if !unpractised.isEmpty {
        if !practised.isEmpty { Hairline() }
        VStack(alignment: .leading, spacing: 2) {
          Text(L(filtered ? "rankings.list.noDeviceRecords" : "rankings.list.noRecords", unpractised.reduce(0) { $0 + $1.rows.count }))
            .font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
            .padding(.horizontal, 10).padding(.top, 6).padding(.bottom, 4)
          ForEach(unpractised, id: \.item.id) { match in
            if match.item.items.count == 1 {
              row(match.rows[0], grouped: false)
            } else {
              emptyRow(id: match.rows[0].id, name: Text(L("rankings.list.packLists", match.item.pack.name, match.item.items.count)),
                       words: match.item.items.reduce(0) { $0 + $1.list.words.count },
                       current: match.item.items.contains { $0.id == selectedId })
            }
          }
        }
        .padding(6)
      }
      if matches.isEmpty {
        VStack(spacing: 8) {
          Text(L("rankings.list.noMatch", query)).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground).multilineTextAlignment(.center)
          Button(L("common.clearSearch")) { query = "" }.buttonStyle(.typle(.ghost, size: .sm))
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 32)
      }
    }
    .card()
  }

  private var sortMenu: some View {
    Menu {
      Picker(L("rankings.list.sortLabel", ""), selection: $sort) {
        ForEach(ListSort.allCases, id: \.self) { sort in Text(L("rankings.list.sorts.\(sort.rawValue)")).tag(sort) }
      }
      .menuPicker()
    } label: {
      HStack(spacing: 4) {
        Text(L("rankings.list.sorts.\(sort.rawValue)"))
        Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
      }
      .font(.system(size: 13)).foregroundStyle(Palette.mutedForeground)
      .fixedSize()
    }
    .plainMenu()
  }

  /// A pack's name with its totals: runs, practised lists, the last practice and the lists whose best is new.
  private func heading(_ item: PackRanking) -> some View {
    let totals = [
      L("rankings.list.runs", item.practiceCount),
      L("rankings.list.packPracticed", item.practicedListCount, item.items.count),
      item.lastPracticed.map { Format.day($0) },
      item.improvedCount > 0 ? L("rankings.list.packImproved", item.improvedCount) : nil,
    ].compactMap { $0 }
    return VStack(alignment: .leading, spacing: 2) {
      Text(item.pack.name).font(.system(size: 14, weight: .medium)).fixedSize(horizontal: false, vertical: true)
      Text(totals.joined(separator: L("rankings.list.packJoin"))).font(.system(size: 12)).monospacedDigit().foregroundStyle(Palette.mutedForeground)
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(.horizontal, 10)
    .padding(.top, 10)
    .padding(.bottom, 4)
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isHeader)
  }

  /// A list with its best, or, in a pack that has records elsewhere, one without any. A `grouped` list is named by its
  /// level, as its pack is above it.
  @ViewBuilder
  private func row(_ ranking: ListRanking, grouped: Bool) -> some View {
    if let best = ranking.best {
      practisedRow(ranking, best: best, grouped: grouped)
    } else {
      emptyRow(id: ranking.id, name: Text(grouped ? levelName(ranking.list) : practiceNameString(ranking.list)),
               words: ranking.list.words.count, current: ranking.id == selectedId)
    }
  }

  private func practisedRow(_ ranking: ListRanking, best: StoredRecord, grouped: Bool) -> some View {
    let current = ranking.id == selectedId
    return Button { onChoose(ranking.id) } label: {
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 3) {
          Group {
            if grouped { Text(levelName(ranking.list)) } else { PracticeNameText(list: ranking.list) }
          }
          .font(.system(size: 14, weight: .medium)).foregroundStyle(Palette.foreground).lineLimit(2).multilineTextAlignment(.leading)
          HStack(spacing: 6) {
            Image(systemName: "trophy").font(.system(size: 11)).foregroundStyle(Palette.amber)
            SecondsText(seconds: best.time, size: 13)
            Text(formatAccuracy(best.accuracy)).font(.system(size: 13)).foregroundStyle(Palette.mutedForeground)
            if ranking.improved {
              HStack(spacing: 2) {
                Image(systemName: "chart.line.uptrend.xyaxis").font(.system(size: 9))
                Text(L("rankings.list.improved"))
              }
              .font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.success)
            }
          }
          .lineLimit(1)
        }
        Spacer(minLength: 0)
        VStack(alignment: .trailing, spacing: 3) {
          Text(ranking.lastPracticed.map { Format.day($0) } ?? "")
          Text(L("rankings.list.runs", ranking.records.count))
        }
        .font(.system(size: 12)).monospacedDigit().foregroundStyle(Palette.mutedForeground)
        .fixedSize()
      }
      .rankingRow(current: current)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(current ? .isSelected : [])
  }

  private func emptyRow(id: String, name: Text, words: Int, current: Bool) -> some View {
    Button { onChoose(id) } label: {
      HStack(spacing: 8) {
        name.font(.system(size: 14)).foregroundStyle(current ? Palette.foreground : Palette.mutedForeground).lineLimit(2).multilineTextAlignment(.leading)
        Spacer(minLength: 0)
        Text(L("rankings.list.words", words)).font(.system(size: 12)).monospacedDigit().foregroundStyle(Palette.mutedForeground).fixedSize()
      }
      .rankingRow(current: current)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(current ? .isSelected : [])
  }
}

private extension View {
  /// A row of the lists, marked at its leading edge when it is the one open.
  func rankingRow(current: Bool) -> some View {
    padding(.horizontal, 10)
      .padding(.vertical, 8)
      .frame(minHeight: 40)
      .background(current ? Palette.muted : .clear, in: RoundedRectangle(cornerRadius: Radius.lg))
      .overlay(alignment: .leading) {
        if current { Capsule().fill(Palette.foreground).frame(width: 3).padding(.vertical, 8) }
      }
      .contentShape(Rectangle())
  }
}
