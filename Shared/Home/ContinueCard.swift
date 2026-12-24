import SwiftUI
import TypleCore

/// The top of the home screen: the list practised last, its first words and one press to practise it again
/// (src/components/Dashboard/ContinueCard.tsx).
struct ContinueCard: View {
  @Environment(AppModel.self) private var app
  var item: ContinueList
  var now: Date

  private let samples = 3

  var body: some View {
    let list = item.list
    let rest = list.words.count - samples
    VStack(alignment: .leading, spacing: 16) {
      Text(L("dashboard.continue.label")).font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.primary)
      VStack(alignment: .leading, spacing: 6) {
        PracticeNameText(list: list).font(.system(size: 24, weight: .bold)).fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)
        Text(meta).font(.system(size: 14)).monospacedDigit().foregroundStyle(Palette.mutedForeground)
          .fixedSize(horizontal: false, vertical: true)
      }
      HStack(spacing: 8) {
        ForEach(Array(list.words.prefix(samples).enumerated()), id: \.offset) { _, word in
          Text(word.display).font(.system(size: 15, design: .monospaced)).lineLimit(1).truncationMode(.tail)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .outlined(radius: Radius.lg)
        }
        if rest > 0 {
          Text(L("dashboard.continue.more", rest)).font(.system(size: 13)).foregroundStyle(Palette.mutedForeground)
            .fixedSize()
        }
      }
      .accessibilityElement(children: .contain)
      .accessibilityLabel(L("dashboard.continue.samples"))
      HStack(spacing: 12) {
        Button { app.practice(listId: list.id) } label: { Label(L("dashboard.practice"), systemImage: "keyboard") }
          .buttonStyle(.typle(.primary, size: .lg))
          .accessibilityLabel(L("dashboard.continue.practiceList", practiceNameString(list)))
        Button(L("dashboard.continue.other")) { app.navigate(.lists) }.buttonStyle(.typle(.ghost, size: .lg))
      }
    }
    .padding(.horizontal, 28)
    .padding(.vertical, 24)
    .frame(maxWidth: .infinity, alignment: .leading)
    .card()
  }

  private var meta: String {
    let words = L("dashboard.continue.meta", item.list.words.count, Format.day(item.lastPracticed, now: now))
    guard let best = item.best else { return words }
    return words + " · " + L("dashboard.continue.best", best.accuracy.map { formatAccuracy($0) } ?? L("dashboard.trends.notRecorded"),
                             Format.seconds(best.time))
  }
}
