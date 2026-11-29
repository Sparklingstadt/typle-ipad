import SwiftUI
import TypleCore

/// A list's name as the web's PracticeName shows it: a list in a pack reads 「pack › list」 with the pack name muted.
struct PracticeNameText: View {
  var list: WordList

  var body: some View {
    if let pack = list.group {
      let parts = L("common.packList", "\u{1}", "\u{2}").components(separatedBy: "\u{1}")
      // The separator and the word order come from the text; the names are put back in their places.
      parts.enumerated().reduce(Text("")) { text, part in
        let rest = part.element.replacingOccurrences(of: "\u{2}", with: levelName(list))
        return part.offset == 0 ? text + Text(rest) : text + Text(pack).fontWeight(.regular).foregroundStyle(Palette.mutedForeground) + Text(rest)
      }
    } else {
      Text(list.name)
    }
  }
}

/// The name of a list among the lists of its pack: its level, or its name without one (levelName).
func levelName(_ list: WordList) -> String {
  let levels = list.levels ?? []
  return levels.isEmpty ? list.name : levels.joined(separator: "・")
}

/// The list's name as plain text, for accessibility labels (usePracticeName).
func practiceNameString(_ list: WordList) -> String {
  guard let pack = list.group else { return list.name }
  return L("common.packList", pack, levelName(list))
}

/// Narrows the lists to choose from down to one category (src/components/Practice/CategorySelect.tsx): nil is every
/// list and "" those without one. Left out while no pack has a category.
struct CategorySelect: View {
  var labels: Labels
  @Binding var value: String?
  var height: CGFloat = 36

  var body: some View {
    if !labels.categories.isEmpty || value != nil {
      Menu {
        Picker(L("wordLists.filter.category"), selection: $value) {
          Text(L("wordLists.filter.allCategories")).tag(String?.none)
          ForEach(labels.categories, id: \.name) { item in
            Text(L("wordLists.filter.option", item.name, item.count)).tag(String?.some(item.name))
          }
          if let value, !value.isEmpty, !labels.categories.contains(where: { $0.name == value }) {
            Text(value).tag(String?.some(value))
          }
          if labels.uncategorized > 0 {
            Text(L("wordLists.filter.option", L("wordLists.filter.noCategory"), labels.uncategorized)).tag(String?.some(""))
          }
        }
        .menuPicker()
      } label: {
        HStack(spacing: 6) {
          Image(systemName: "folder").font(.system(size: 13)).foregroundStyle(Palette.mutedForeground)
          Text(text).lineLimit(1).foregroundStyle(Palette.foreground)
          Spacer(minLength: 0)
          Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(Palette.mutedForeground)
        }
        .font(.system(size: 14))
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: height)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.lg))
        .outlined(radius: Radius.lg, color: value != nil ? Palette.primary.opacity(0.6) : Palette.input)
        .contentShape(Rectangle())
      }
      .menuStyle(.button)
      .buttonStyle(.plain)
      .menuIndicator(.hidden)
      .accessibilityLabel(L("wordLists.filter.categoryCurrent", text))
    }
  }

  private var text: String {
    guard let value else { return L("wordLists.filter.allCategories") }
    return value.isEmpty ? L("wordLists.filter.noCategory") : value
  }
}

/// The packs to choose a list from, in the order given (src/components/Practice/WordListOptions.tsx). A pack of one list
/// is that list's option; a pack of several is one option, which opens to have its lists chosen by level (the lists with
/// levels first, then those without). `query` is the search the packs were found by: a pack found by one of its lists
/// opens to show which. Each option has the id of its list, or of the pack's chosen list, to scroll to.
struct WordListOptions: View {
  var packs: [PackOverview]
  var selectedId: String?
  var query = ""
  var onSelect: (String) -> Void

  var body: some View {
    VStack(spacing: 4) {
      ForEach(packs) { item in
        let lists = packChoices(item)
        if lists.count >= 2 {
          let current = lists.first { $0.id == selectedId }
          // Picking a list elsewhere starts the pack again from that list.
          PackOption(item: item, lists: lists, selectedId: selectedId, matches: matchingListIds(item, query), onSelect: onSelect)
            .id("\(item.pack.id):\(current?.id ?? "")")
        } else if let list = lists.first {
          let selected = list.id == selectedId
          Button { onSelect(list.id) } label: {
            HStack(spacing: 12) {
              OptionRadio(selected: selected)
              VStack(alignment: .leading, spacing: 2) {
                PracticeNameText(list: list).font(.system(size: 14, weight: .medium)).lineLimit(2).multilineTextAlignment(.leading)
                OptionLabels(item: item)
                Text(optionSummary(list)).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
              }
              Spacer(minLength: 0)
            }
            .optionRow(highlighted: selected)
          }
          .buttonStyle(.plain)
          .accessibilityLabel(L(selected ? "practice.options.selected" : "practice.options.select", practiceNameString(list)))
          .accessibilityValue(optionSummary(list))
          .accessibilityAddTraits(selected ? .isSelected : [])
          .id(list.id)
        }
      }
    }
  }
}

/// The words of a list and its best in normal practice, or that it has none.
func optionSummary(_ list: WordList) -> String {
  if let best = listBest(list, mode: .normal) { return L("practice.options.withBest", list.words.count, Format.seconds(best.time)) }
  return L("practice.options.noRecord", list.words.count)
}

private struct OptionRadio: View {
  var selected: Bool
  var body: some View {
    ZStack {
      Circle().strokeBorder(selected ? Palette.primary : Palette.border, lineWidth: 2)
      if selected {
        Circle().fill(Palette.primary)
        Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Palette.primaryForeground)
      }
    }
    .frame(width: 18, height: 18)
    .accessibilityHidden(true)
  }
}

private struct OptionLabels: View {
  var item: PackOverview
  var body: some View {
    if !(item.pack.category ?? "").isEmpty || !(item.pack.tags ?? []).isEmpty {
      WrapLayout(spacing: 4, lineSpacing: 4) { LabelChips(category: item.pack.category, tags: item.pack.tags) }
        .padding(.vertical, 2)
    }
  }
}

private extension View {
  func optionRow(highlighted: Bool) -> some View {
    padding(.horizontal, 12)
      .padding(.vertical, 8)
      .frame(minHeight: 56)
      .background(highlighted ? Palette.muted : .clear, in: RoundedRectangle(cornerRadius: Radius.lg))
      .contentShape(Rectangle())
  }
}

/// A pack of several lists (PackOption): it starts open when it holds the chosen list or the search found its lists.
/// A list has one level at most, so its lists are chosen in one step.
private struct PackOption: View {
  var item: PackOverview
  var lists: [WordList]
  var selectedId: String?
  /// The lists the search found by their name or a word.
  var matches: [String]
  var onSelect: (String) -> Void
  @State private var open: Bool?

  var body: some View {
    let current = lists.first { $0.id == selectedId }
    let anyLevels = lists.contains { !($0.levels ?? []).isEmpty }
    let isOpen = open ?? (current != nil || !matches.isEmpty)
    let summary = current.map { L("practice.options.groupSelected", levelName($0), optionSummary($0)) }
      ?? L(anyLevels ? "practice.options.groupLists" : "practice.options.groupListsPlain", lists.count)
    VStack(alignment: .leading, spacing: 0) {
      Button { open = !isOpen } label: {
        HStack(spacing: 12) {
          OptionRadio(selected: current != nil)
          VStack(alignment: .leading, spacing: 2) {
            Text(item.pack.name).font(.system(size: 14, weight: .medium)).lineLimit(2).multilineTextAlignment(.leading)
            OptionLabels(item: item)
            Text(summary).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
          }
          Spacer(minLength: 0)
          Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.mutedForeground)
            .rotationEffect(.degrees(isOpen ? 180 : 0))
        }
        .optionRow(highlighted: current != nil)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(item.pack.name)
      .accessibilityValue(summary)
      .accessibilityHint(L(anyLevels ? "practice.options.levels" : "practice.options.listsOf", item.pack.name))
      if isOpen {
        VStack(alignment: .leading, spacing: 2) {
          ForEach(lists) { list in level(list) }
          if current == nil {
            Text(L(anyLevels ? "practice.options.chooseLevel" : "practice.options.chooseList")).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
              .padding(.top, 6)
          }
        }
        .padding(.leading, 34)
        .padding(.trailing, 12)
        .padding(.top, 4)
        .padding(.bottom, 10)
      }
    }
    .onChange(of: matches) { if !matches.isEmpty { open = true } }
  }

  private func level(_ list: WordList) -> some View {
    let pressed = list.id == selectedId
    // A choice that leads to a list the search found is marked.
    let match = matches.contains(list.id)
    return Button { onSelect(list.id) } label: {
      HStack(spacing: 8) {
        Text(levelName(list)).frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
        Text(optionSummary(list)).font(.system(size: 12)).monospacedDigit()
          .foregroundStyle(pressed ? Palette.primaryForeground.opacity(0.8) : Palette.mutedForeground)
      }
      .font(.system(size: 13, weight: match && !pressed ? .medium : .regular))
      .foregroundStyle(pressed ? Palette.primaryForeground : match ? Palette.primary : Palette.foreground)
      .padding(.horizontal, 8)
      .padding(.vertical, 6)
      .frame(minHeight: 36)
      .background(pressed ? Palette.primary : match ? Palette.primary.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: Radius.md))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(levelName(list))
    .accessibilityValue(match ? "\(optionSummary(list)), \(L("practice.options.match"))" : optionSummary(list))
    .accessibilityAddTraits(pressed ? .isSelected : [])
    .id(list.id)
  }
}
