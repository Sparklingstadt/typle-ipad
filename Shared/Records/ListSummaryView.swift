import SwiftUI
import TypleCore

/// Above the practice history of one list: how it is going, and the way back to practising it
/// (src/components/Records/ListSummary.tsx). Modes are never compared, so each mode with records has its best.
struct ListSummaryView: View {
  @Environment(AppModel.self) private var app
  var list: WordList

  var body: some View {
    let bests = PracticeMode.allCases.compactMap { mode in listBest(list, mode: mode).map { (mode: mode, record: $0) } }
    HStack(spacing: 24) {
      VStack(alignment: .leading, spacing: 4) {
        PracticeNameText(list: list).font(.system(size: 16, weight: .bold)).fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)
        Text([L("records.summary.words", list.words.count), L("records.summary.runs", list.records.count),
              lastPracticed(list.records).map { L("records.summary.last", Format.day($0)) }].compactMap { $0 }.joined(separator: " · "))
          .font(.system(size: 13)).monospacedDigit().foregroundStyle(Palette.mutedForeground)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      VStack(alignment: .trailing, spacing: 8) {
        ForEach(bests, id: \.mode) { best in
          VStack(alignment: .trailing, spacing: 0) {
            HStack(spacing: 4) {
              Image(systemName: "trophy").font(.system(size: 10)).foregroundStyle(Palette.amber)
              Text(L("records.summary.best", L("rankings.mode.\(best.mode.rawValue)")))
            }
            .font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
              SecondsText(seconds: best.record.time, size: 18, weight: .bold)
              Text(formatAccuracy(best.record.accuracy)).font(.system(size: 14)).monospacedDigit()
              Text(parseDate(best.record.date).map { Format.day($0) } ?? "").font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
            }
          }
          .accessibilityElement(children: .combine)
        }
      }
      .fixedSize()
      HStack(spacing: 8) {
        Button(L("records.summary.rankings")) { app.showRankings(listId: list.id) }.buttonStyle(.typle(.outline))
        Button { app.practice(listId: list.id) } label: { Label(L("records.summary.practice"), systemImage: "keyboard") }.buttonStyle(.typle())
      }
      .fixedSize()
    }
    .padding(20)
    .card()
  }
}
