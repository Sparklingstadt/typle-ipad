import SwiftUI
import TypleCore

/// How often a list or pack has been practised and when last, such as 練習 3回 · 最終 今日 (usePracticeText).
func practiceText(count: Int, lastPracticed: Double?, now: Date) -> String {
  guard let lastPracticed else { return L("wordLists.row.notPracticed") }
  return L("wordLists.row.practiced", count, Format.day(Date(timeIntervalSince1970: lastPracticed / 1000), now: now))
}

/// The two columns of a row on the right: the word count, and the practice with its clock.
private struct RowStats: View {
  var wordCount: String
  var usage: String

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(wordCount).font(.system(size: 13, weight: .medium))
      HStack(spacing: 6) {
        Image(systemName: "clock.arrow.circlepath").font(.system(size: 11))
        Text(usage).lineLimit(1)
      }
      .font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
    }
    .monospacedDigit()
    .frame(width: 176, alignment: .leading)
  }
}

/// The 「…」 button that opens a row's menu.
private struct MoreButton<Items: View>: View {
  var label: String
  @ViewBuilder var items: Items

  var body: some View {
    Menu { items } label: {
      Image(systemName: "ellipsis").font(.system(size: 15)).foregroundStyle(Palette.mutedForeground)
        .frame(width: 40, height: 40).contentShape(Rectangle())
    }
    .plainMenu()
    .accessibilityLabel(label)
    .help(L("wordLists.row.moreActions"))
  }
}

/// A pack as one row that opens to show its lists (src/components/WordLists/PackRow.tsx). 練習 opens the list of the
/// pack practised last, or its first. `onAddList` and `onCopy` are nil when no more lists can be saved.
struct PackRowView<Lists: View>: View {
  @Environment(AppModel.self) private var app
  var item: PackOverview
  var now: Date
  var open: Bool
  var highlight: Bool
  var disabled: Bool
  /// A followed official pack: no editing actions, and フォロー解除 in the place of 削除.
  var followed: Bool
  var onToggle: () -> Void
  var onEditPack: () -> Void
  var onAddList: (() -> Void)?
  var onCopy: (() -> Void)?
  var export: PackExport?
  var onDelete: () -> Void
  @ViewBuilder var lists: Lists

  private var practiceId: String? {
    let latest = item.lists.filter { $0.lastPracticed != nil }.max { ($0.lastPracticed ?? 0) < ($1.lastPracticed ?? 0) }
    return (latest ?? item.lists.first)?.list.id
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 20) {
        VStack(alignment: .leading, spacing: 2) {
          WrapLayout(spacing: 8, lineSpacing: 4) {
            Button(action: onToggle) {
              HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.mutedForeground)
                  .rotationEffect(.degrees(open ? 90 : 0))
                Text(item.pack.name).font(.system(size: 16, weight: .medium)).foregroundStyle(Palette.foreground)
                  .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
              }
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            LabelChips(category: item.pack.category, tags: item.pack.tags)
            if followed { TextBadge(text: L("wordLists.follow.badge")) }
          }
          Text(item.lists.count > 1 ? "\(L("wordLists.pack.lists", item.lists.count)) · \(L("wordLists.pack.practiced", item.practicedListCount, item.lists.count))"
               : L("wordLists.pack.lists", item.lists.count))
            .font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
            .padding(.leading, 18)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        RowStats(wordCount: L("wordLists.pack.wordCount", item.wordCount),
                 usage: practiceText(count: item.practiceCount, lastPracticed: item.lastPracticed, now: now))
        MoreButton(label: L("wordLists.pack.moreFor", item.pack.name)) { menu }
      }
      .padding(.leading, 20)
      .padding(.trailing, 12)
      .padding(.vertical, 14)
      .rowHighlight(highlight)
      if open {
        VStack(spacing: 0) { lists }
          .hairline(.top)
          .hairline(.leading)
          .padding(.leading, 24)
          .accessibilityElement(children: .contain)
          .accessibilityLabel(L("wordLists.pack.listsOf", item.pack.name))
      }
    }
  }

  @ViewBuilder
  private var menu: some View {
    if let practiceId {
      Button { app.practice(listId: practiceId) } label: { Label(L("wordLists.pack.practice"), systemImage: "keyboard") }
    }
    if !followed {
      Button(action: onEditPack) { Label(L("wordLists.pack.edit"), systemImage: "pencil") }.disabled(disabled)
      if let onAddList {
        Button(action: onAddList) { Label(L("wordLists.pack.addList"), systemImage: "text.badge.plus") }.disabled(disabled)
      }
    }
    if let onCopy {
      Button(action: onCopy) { Label(L("wordLists.pack.copy"), systemImage: "plus.square.on.square") }.disabled(disabled)
    }
    if let export { PackExportButton(export: export, title: L("wordLists.pack.export")) }
    Divider()
    if followed {
      Button(role: .destructive, action: onDelete) { Label(L("wordLists.follow.unfollow"), systemImage: "person.badge.minus") }.disabled(disabled)
    } else {
      Button(role: .destructive, action: onDelete) { Label(L("wordLists.pack.delete"), systemImage: "trash") }.disabled(disabled)
    }
  }
}

/// One list inside a pack (src/components/WordLists/ListRow.tsx): its words and use, with 練習 and 編集 up front and the
/// rest in the menu. A list of a followed pack is practised and exported, not edited, copied or deleted.
struct ListRowView: View {
  @Environment(AppModel.self) private var app
  var item: ListOverview
  var now: Date
  var highlight: Bool
  var disabled: Bool
  var canCopy: Bool
  var readOnly: Bool
  var onEdit: () -> Void
  var onCopy: () -> Void
  var onDelete: () -> Void

  var body: some View {
    let list = item.list
    let words = list.words.prefix(6).map { $0.display.trimmed }.joined(separator: L("wordLists.row.separator"))
    let rest = max(0, list.words.count - 6)
    HStack(spacing: 20) {
      VStack(alignment: .leading, spacing: 2) {
        Text(list.name).font(.system(size: 15, weight: .medium)).fixedSize(horizontal: false, vertical: true)
        Text(rest > 0 ? L("wordLists.row.more", words, rest) : words)
          .font(.system(size: 14)).foregroundStyle(Palette.mutedForeground).lineLimit(1)
          .accessibilityLabel("\(L("wordLists.row.examples")) \(words)")
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      RowStats(wordCount: L("wordLists.row.wordCount", list.words.count),
               usage: practiceText(count: item.practiceCount, lastPracticed: item.lastPracticed, now: now))
      HStack(spacing: 4) {
        Button { app.practice(listId: list.id) } label: { Label(L("wordLists.row.practice"), systemImage: "keyboard") }
          .buttonStyle(.typle(.ghost, size: .lg))
          .foregroundStyle(Palette.mutedForeground)
          .accessibilityLabel(L("wordLists.row.practiceList", list.name))
        if !readOnly {
          Button(action: onEdit) { Label(L("wordLists.row.edit"), systemImage: "pencil") }
            .buttonStyle(.typle(.outline, size: .lg))
            .disabled(disabled)
            .accessibilityLabel(L("wordLists.row.editList", list.name))
        }
        MoreButton(label: L("wordLists.row.moreFor", list.name)) { menu }
      }
    }
    .padding(.leading, 20)
    .padding(.trailing, 12)
    .padding(.vertical, 14)
    .rowHighlight(highlight)
  }

  @ViewBuilder
  private var menu: some View {
    if item.practiceCount > 0 {
      Button { app.showRankings(listId: item.list.id) } label: { Label(L("wordLists.row.rankings"), systemImage: "trophy") }
      Button { app.showRecords(listId: item.list.id) } label: {
        Label("\(L("wordLists.row.records"))  \(L("wordLists.row.recordCount", item.practiceCount))", systemImage: "clock.arrow.circlepath")
      }
      Divider()
    }
    CsvExportButton(list: item.list, title: L("wordLists.row.export"))
    if !readOnly {
      Button(action: onCopy) { Label(L("wordLists.row.copy"), systemImage: "plus.square.on.square") }.disabled(disabled || !canCopy)
      Divider()
      Button(role: .destructive, action: onDelete) { Label(L("wordLists.row.delete"), systemImage: "trash") }.disabled(disabled)
    }
  }
}
