import SwiftUI
import TypleCore

/// The home dashboard (src/components/Dashboard/Dashboard.tsx): the list to go on with, this week's summary, lists to practise next, weak
/// words and each list's trend. With no records yet it shows how to start instead, the guide and about pages as cards (typle-r v2.68.0),
/// and the dashboard as it reads with a week of practice, from sample lists (v2.67.0).
struct HomeView: View {
  @Environment(AppModel.self) private var app
  @State private var now = Date()

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 44) {
        if app.lists.contains(where: { !$0.records.isEmpty }) { dashboard } else { welcome }
      }
      .padding(.horizontal, 64)
      .padding(.vertical, 56)
      .frame(maxWidth: 1280, alignment: .leading)
      .card()
      .padding(.horizontal, 48)
      .padding(.vertical, 32)
      .frame(maxWidth: .infinity)
    }
    .background(Palette.page)
  }

  private var welcome: some View {
    VStack(alignment: .leading, spacing: 32) {
      VStack(alignment: .leading, spacing: 16) {
        Text(L("home.welcomeTitle")).font(.system(size: 30, weight: .regular))
        Text(L("home.welcomeDescription")).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
        startButtons()
      }
      helpCards
      preview
    }
  }

  /// The web app's guide and about pages, as cards that open them in the browser (HelpCards).
  private var helpCards: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(L("home.help.title")).font(.system(size: 18)).accessibilityAddTraits(.isHeader)
      LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
        helpCard(L("home.help.guide.title"), L("home.help.guide.text"), icon: "book", path: "guide")
        helpCard(L("home.help.about.title"), L("home.help.about.text"), icon: "info.circle", path: "about")
      }
    }
  }

  private func helpCard(_ title: String, _ text: String, icon: String, path: String) -> some View {
    Link(destination: webAppURL.appendingPathComponent(path)) {
      HStack(spacing: 16) {
        IconTile(systemName: icon)
        VStack(alignment: .leading, spacing: 4) {
          Text(title).font(.system(size: 15, weight: .medium)).foregroundStyle(Palette.foreground)
          Text(text).font(.system(size: 13)).foregroundStyle(Palette.mutedForeground)
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
        Spacer(minLength: 0)
        Image(systemName: "arrow.up.right").font(.system(size: 13)).foregroundStyle(Palette.mutedForeground)
      }
      .padding(16)
      .frame(maxWidth: .infinity, alignment: .leading)
      .card(radius: Radius.xl)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  /// Before the first record, the dashboard drawn from sample lists. It is only to look at: it takes no taps, and
  /// VoiceOver reads its heading and description only.
  private var preview: some View {
    VStack(alignment: .leading, spacing: 16) {
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 8) {
          Text(L("home.preview.title")).font(.system(size: 20))
          Pill(height: 22) { Text(L("home.preview.badge")) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        Text(L("home.preview.text")).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground).fixedSize(horizontal: false, vertical: true)
      }
      VStack(alignment: .leading, spacing: 44) {
        dashboardSections(sampleLists(now: now, weekStart: startOfWeek(now)))
      }
      .padding(24)
      .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Palette.border, style: StrokeStyle(lineWidth: 1, dash: [6, 4])))
      .allowsHitTesting(false)
      .accessibilityHidden(true)
    }
  }

  /// With a list to go on with, its card holds the practice button.
  private func startButtons(practice: Bool = true) -> some View {
    HStack(spacing: 12) {
      if practice {
        Button { app.navigate(.practice) } label: { Label(L("dashboard.practice"), systemImage: "keyboard") }.buttonStyle(.typle(.primary, size: .lg))
      }
      Button { app.navigate(.createList) } label: { Label(L("dashboard.create"), systemImage: "plus") }.buttonStyle(.typle(.outline, size: .lg))
    }
  }

  @ViewBuilder
  private var dashboard: some View {
    VStack(alignment: .leading, spacing: 16) {
      VStack(alignment: .leading, spacing: 8) {
        Text(L("dashboard.title")).font(.system(size: 30, weight: .regular))
        Text(L("dashboard.sourceLocal")).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
      }
      startButtons(practice: continueList(app.lists) == nil)
    }
    dashboardSections(app.lists)
  }

  /// The summary of the records of `lists`: the app's, or the sample's in the preview.
  @ViewBuilder
  private func dashboardSections(_ lists: [WordList]) -> some View {
    let summary = summarize(lists, now: now)
    if let item = continueList(lists) { ContinueCard(item: item, now: now) }
    section(L("dashboard.week.title"), L("dashboard.week.description", Format.dateWithWeekday(summary.weekStart),
                                          Format.dateWithWeekday(Calendar.current.date(byAdding: .day, value: 6, to: summary.weekStart)!))) {
      LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 16) {
        stat(L("dashboard.week.count"), [("\(summary.weekCount)", L("dashboard.week.countUnit"))],
             weekDelta(summary.weekCount, summary.previousWeekCount) { L("dashboard.week.times", Int($0)) })
        stat(L("dashboard.week.streak"), [("\(summary.streak)", L("dashboard.week.streakUnit"))], summary.practicedToday
             ? Delta(icon: "checkmark", good: true, text: L("dashboard.week.practisedToday"))
             : Delta(icon: "keyboard", good: false, text: L("dashboard.week.streakNext", summary.streak + 1)))
        stat(L("dashboard.week.accuracy", summary.accuracy?.recentCount ?? 10),
             summary.accuracy.map { [(String(format: "%.1f", $0.recent), "%")] } ?? [("—", "")],
             summary.accuracy?.change.map { changeDelta($0, lowerIsBetter: false, describe: pointDifference, namedRecent: false) }
               ?? Delta(icon: "minus", good: false, text: L(summary.accuracy == nil ? "dashboard.week.noAccuracy" : "dashboard.week.noComparison")))
        stat(L("dashboard.week.time"), Format.totalParts(summary.weekSeconds),
             weekDelta(Int(summary.weekSeconds.rounded()), Int(summary.previousWeekSeconds.rounded())) { Format.total(Double($0)) })
      }
    }
    section(L("dashboard.next.title"), L("dashboard.next.description", staleDays, Int(lowAccuracy))) {
      nextLists(lists)
    }
    section(L("dashboard.weak.title"), L("dashboard.weak.description", weakRuns)) {
      weakWordLists(lists)
    }
    section(L("dashboard.trends.title"), L("dashboard.trends.description")) {
      LazyVGrid(columns: [GridItem(.flexible(), spacing: 16, alignment: .top), GridItem(.flexible(), spacing: 16, alignment: .top)], alignment: .leading, spacing: 16) {
        ForEach(listTrends(lists)) { trend in TrendCard(trend: trend, now: now) }
      }
    }
  }

  private func section<Content: View>(_ title: String, _ description: String, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      VStack(alignment: .leading, spacing: 4) {
        Text(title).font(.system(size: 20)).accessibilityAddTraits(.isHeader)
        Text(description).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground).fixedSize(horizontal: false, vertical: true)
      }
      content()
    }
  }

  private func stat(_ label: String, _ parts: [(String, String)], _ delta: Delta) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(label).font(.system(size: 13)).foregroundStyle(Palette.mutedForeground)
      HStack(alignment: .firstTextBaseline, spacing: 2) {
        ForEach(parts.indices, id: \.self) { index in
          Text(parts[index].0).font(.system(size: 26, weight: .semibold)).monospacedDigit()
          Text(parts[index].1).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground).padding(.trailing, 4)
        }
      }
      DeltaText(delta: delta)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(16)
    .outlined()
    .accessibilityElement(children: .combine)
  }

  private func nextLists(_ lists: [WordList]) -> some View {
    let items = TypleCore.nextLists(lists, now: now)
    return Group {
      if items.isEmpty {
        Text(L("dashboard.next.allPractised")).font(.system(size: 14)).padding(16).frame(maxWidth: .infinity, alignment: .leading).outlined()
      } else {
        VStack(spacing: 0) {
          ForEach(items.indices, id: \.self) { index in
            if index > 0 { Hairline() }
            nextRow(items[index])
          }
        }
        .outlined()
      }
    }
  }

  private func nextRow(_ item: NextList) -> some View {
    let badge: (String, String) = {
      switch item.reason {
      case .new: return ("sparkles", L("dashboard.next.new"))
      case .stale(let days): return ("clock", L("dashboard.next.stale", days))
      case .accuracy(let accuracy, let count): return ("target", L("dashboard.next.lowAccuracy", count, String(format: "%.1f", accuracy)))
      }
    }()
    return HStack(spacing: 16) {
      VStack(alignment: .leading, spacing: 2) {
        PracticeNameText(list: item.list).font(.system(size: 16, weight: .medium))
        Text(L("dashboard.next.words", item.list.words.count) + " · " + (item.lastPracticed.map { L("dashboard.next.lastPracticed", Format.day($0, now: now)) } ?? L("dashboard.next.noRecords")))
          .font(.system(size: 13)).foregroundStyle(Palette.mutedForeground)
      }
      Spacer(minLength: 0)
      Pill(height: 24) {
        Image(systemName: badge.0).font(.system(size: 10))
        Text(badge.1)
      }
      Button(L("dashboard.next.practice")) { app.practice(listId: item.list.id) }.buttonStyle(.typle(.outline, size: .lg))
    }
    .padding(.horizontal, 20)
    .padding(.vertical, 16)
  }

  /// WeakWords: for each list with weak words, the words missed most in its latest runs and a button that practises
  /// only them (not recorded, as any review).
  @ViewBuilder
  private func weakWordLists(_ lists: [WordList]) -> some View {
    let items = weakLists(lists)
    if items.isEmpty {
      Text(L("dashboard.weak.none")).font(.system(size: 14)).padding(16).frame(maxWidth: .infinity, alignment: .leading).outlined()
    } else {
      VStack(spacing: 16) {
        ForEach(items, id: \.list.id) { item in weakCard(item) }
      }
    }
  }

  private func weakCard(_ item: WeakList) -> some View {
    let shown = 6
    let rest = item.words.count - shown
    return VStack(alignment: .leading, spacing: 12) {
      PracticeNameText(list: item.list).font(.system(size: 16, weight: .medium)).fixedSize(horizontal: false, vertical: true)
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
        ForEach(item.words.prefix(shown), id: \.word.input) { weak in weakWord(weak) }
      }
      .accessibilityElement(children: .contain)
      .accessibilityLabel(L("dashboard.weak.wordsOf", practiceNameString(item.list)))
      if rest > 0 {
        Text(L("dashboard.weak.more", rest)).font(.system(size: 13)).foregroundStyle(Palette.mutedForeground)
      }
      Button { app.practice(listId: item.list.id, review: .weak) } label: {
        Label(L("dashboard.weak.practice", item.words.count), systemImage: "repeat")
      }
      .buttonStyle(.typle(.outline, size: .lg))
      .accessibilityLabel(L("dashboard.weak.practiceList", practiceNameString(item.list), item.words.count))
    }
    .padding(.horizontal, 20)
    .padding(.vertical, 16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .outlined()
  }

  private func weakWord(_ weak: WeakWord) -> some View {
    let word = weak.word
    let meaning = word.annotation.isEmpty ? "" : wordMeaning(display: word.display, annotation: word.annotation)
    return HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 2) {
        Text(word.display == word.input ? word.input : "\(word.display) \(word.input)")
          .font(.system(size: 15, design: .monospaced)).lineLimit(1).truncationMode(.tail)
        if !meaning.isEmpty {
          Text(meaning).font(.system(size: 13)).foregroundStyle(Palette.mutedForeground).lineLimit(1)
        }
      }
      Spacer(minLength: 0)
      Text(L("dashboard.weak.runs", weak.runs)).font(.system(size: 13, weight: .bold)).monospacedDigit().foregroundStyle(Palette.destructive)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .outlined(radius: Radius.lg)
    .accessibilityElement(children: .combine)
  }

  private func weekDelta(_ current: Int, _ previous: Int, format: (Int) -> String) -> Delta {
    if current == previous { return Delta(icon: "minus", good: false, text: L("dashboard.week.sameAsLastWeek")) }
    let more = current > previous
    return Delta(icon: more ? "chart.line.uptrend.xyaxis" : "chart.line.downtrend.xyaxis", good: more,
                 text: L(more ? "dashboard.week.moreThanLastWeek" : "dashboard.week.lessThanLastWeek", format(abs(current - previous))))
  }
}
