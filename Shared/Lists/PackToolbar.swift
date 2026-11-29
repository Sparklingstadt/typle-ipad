import SwiftUI
import TypleCore

/// The search, the category and tag filters, the order and the count above the packs (ListToolbar, LabelFilter and
/// OrderMenu in src/components/WordLists).
struct PackToolbar: View {
  @Binding var query: String
  @Binding var filter: ListFilter
  @Binding var order: ListOrder
  var labels: Labels
  var shownCount: Int
  var totalCount: Int
  var narrowed: Bool

  var body: some View {
    HStack(spacing: 8) {
      WrapLayout(spacing: 8, lineSpacing: 8) {
        SearchField(prompt: L("wordLists.manager.search"), text: $query).frame(width: 300)
        if !labels.categories.isEmpty || filter.category != nil { categoryMenu }
        if !tags.isEmpty { tagMenu }
        orderMenu
        if filter.isFiltered {
          Button(L("wordLists.filter.clear")) { filter = ListFilter() }
            .buttonStyle(.typle(.ghost, size: .lg))
            .foregroundStyle(Palette.mutedForeground)
        }
      }
      Spacer(minLength: 8)
      Text(narrowed ? L("wordLists.manager.countFiltered", shownCount, totalCount) : L("wordLists.manager.count", totalCount))
        .font(.system(size: 14)).monospacedDigit().foregroundStyle(Palette.mutedForeground)
        .fixedSize()
    }
  }

  /// A chosen tag stays in the menu, so it can be unchecked, even when no pack has it any more.
  private var tags: [LabelCount] {
    labels.tags + filter.tags.filter { tag in !labels.tags.contains { nameKey($0.name) == nameKey(tag) } }.map { LabelCount(name: $0, count: 0) }
  }

  private var categoryText: String {
    guard let category = filter.category else { return L("wordLists.filter.allCategories") }
    return category.isEmpty ? L("wordLists.filter.noCategory") : category
  }

  private var categoryMenu: some View {
    Menu {
      Picker(L("wordLists.filter.category"), selection: $filter.category) {
        Text(L("wordLists.filter.allCategories")).tag(String?.none)
        ForEach(labels.categories, id: \.name) { item in
          Text(L("wordLists.filter.option", item.name, item.count)).tag(String?.some(item.name))
        }
        if labels.uncategorized > 0 {
          Text(L("wordLists.filter.option", L("wordLists.filter.noCategory"), labels.uncategorized)).tag(String?.some(""))
        }
      }
      .menuPicker()
    } label: {
      trigger(icon: "folder", text: categoryText, active: filter.category != nil)
    }
    .plainMenu()
    .accessibilityLabel(L("wordLists.filter.categoryCurrent", categoryText))
  }

  private var tagMenu: some View {
    let text = filter.tags.isEmpty ? L("wordLists.filter.allTags") : filter.tags.joined(separator: L("wordLists.filter.separator"))
    return Menu {
      Section(L("wordLists.filter.tagsHint")) {
        ForEach(tags, id: \.name) { tag in
          let checked = filter.tags.contains { nameKey($0) == nameKey(tag.name) }
          Toggle(L("wordLists.filter.option", tag.name, tag.count), isOn: Binding(get: { checked }, set: { on in
            filter.tags = on ? filter.tags + [tag.name] : filter.tags.filter { nameKey($0) != nameKey(tag.name) }
          }))
        }
      }
      if !filter.tags.isEmpty {
        Divider()
        Button(L("wordLists.filter.clearTags")) { filter.tags = [] }
      }
    } label: {
      trigger(icon: "tag", text: text, active: !filter.tags.isEmpty)
    }
    .plainMenu()
    .accessibilityLabel(filter.tags.isEmpty ? L("wordLists.filter.allTags") : L("wordLists.filter.tagsCurrent", text))
  }

  private var orderMenu: some View {
    Menu {
      Picker(L("wordLists.order.label"), selection: $order) {
        ForEach(ListOrder.allCases, id: \.self) { order in Text(L("wordLists.order.\(order.rawValue)")).tag(order) }
      }
      .menuPicker()
    } label: {
      HStack(spacing: 6) {
        Text(L("wordLists.order.label")).foregroundStyle(Palette.mutedForeground)
        Text(L("wordLists.order.\(order.rawValue)")).foregroundStyle(Palette.foreground)
        Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(Palette.mutedForeground)
      }
      .font(.system(size: 14))
      .padding(.horizontal, 12)
      .frame(height: 40)
      .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.lg))
      .outlined(radius: Radius.lg, color: Palette.input)
    }
    .plainMenu()
    .accessibilityLabel(L("wordLists.order.current", L("wordLists.order.\(order.rawValue)")))
  }

  private func trigger(icon: String, text: String, active: Bool) -> some View {
    HStack(spacing: 6) {
      Image(systemName: icon).font(.system(size: 13)).foregroundStyle(Palette.mutedForeground)
      Text(text).lineLimit(1).foregroundStyle(Palette.foreground)
      Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(Palette.mutedForeground)
    }
    .font(.system(size: 14))
    .padding(.horizontal, 12)
    .frame(maxWidth: 240, minHeight: 40)
    .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.lg))
    .outlined(radius: Radius.lg, color: active ? Palette.primary.opacity(0.6) : Palette.input)
  }
}
