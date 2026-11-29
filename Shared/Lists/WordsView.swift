import SwiftUI
import TypleCore

/// 単語一覧 (src/app/(workspace)/words/page.tsx and components/Words/WordsView.tsx): the words of one list in a table, with
/// the lists to choose from beside it on a wide screen (lg on the web; 900pt here, as on the practice screen) or in a sheet
/// below that. `listId` comes from the route (`/words?list=<id>`); without it, or when it is gone, the first list is shown.
struct WordsView: View {
  @Environment(AppModel.self) private var app
  var listId: String?

  /// The category is shared by the side panel and the sheet, so the lists of a subject stay in view (useListChoosers);
  /// each has its own search.
  @State private var category: String?
  @State private var asideQuery = ""
  @State private var pickerQuery = ""
  @State private var pickerOpen = false

  var body: some View {
    GeometryReader { proxy in
      let wide = proxy.size.width >= 900
      if app.lists.isEmpty {
        PageScroll(maxWidth: 1152) {
          header
          NoWords()
        }
      } else if wide {
        // The side panel stays in place while the words scroll, as the web's sticky aside does.
        VStack(alignment: .leading, spacing: 24) {
          header
          notFound
          HStack(alignment: .top, spacing: 24) {
            aside.frame(width: 320)
            ScrollView { card(wide: true).padding(.bottom, 48) }
              .scrollIndicators(.automatic)
          }
        }
        .frame(maxWidth: 1152, alignment: .leading)
        .padding(.horizontal, 32)
        .padding(.top, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Palette.page)
      } else {
        PageScroll(maxWidth: 1152) {
          header
          notFound
          card(wide: false)
        }
      }
    }
    .sheet(isPresented: $pickerOpen, onDismiss: { pickerQuery = "" }) { picker }
  }

  private var header: some View {
    PageHeader(title: L("wordLists.words.title"), description: L("wordLists.words.description"))
  }

  private var requested: WordList? { listId.flatMap { id in app.lists.first { $0.id == id } } }
  private var list: WordList? { requested ?? app.lists.first }

  @ViewBuilder
  private var notFound: some View {
    if listId != nil && requested == nil { ScreenNotice(text: L("wordLists.page.notFound")) }
  }

  // MARK: Choosing a list

  private var overviews: [PackOverview] { packsByRecentPractice(packOverviews(app.library)) }
  private var labels: Labels { packLabels(app.packs, locale: Localization.locale) }

  private func choose(_ id: String) {
    pickerOpen = false
    pickerQuery = ""
    app.navigate(.words(listId: id))
  }

  private var aside: some View {
    let shown = matchingPacks(overviews, category: category, query: asideQuery)
    return VStack(alignment: .leading, spacing: 4) {
      Text(L("wordLists.words.lists")).font(.system(size: 15, weight: .bold)).padding(.leading, 8).accessibilityAddTraits(.isHeader)
      SearchField(prompt: L("wordLists.words.filter"), text: $asideQuery).frame(height: 36).padding(.horizontal, 4).padding(.top, 4)
      CategorySelect(labels: labels, value: $category).padding(.horizontal, 4).padding(.bottom, 4)
      ScrollViewReader { reader in
        ScrollView {
          if shown.isEmpty {
            noMatch.padding(.horizontal, 8)
          } else {
            WordListOptions(packs: shown, selectedId: list?.id, query: asideQuery) { id in
              asideQuery = ""
              choose(id)
            }
            .padding(.horizontal, 4)
          }
        }
        .frame(maxHeight: 576)
        .fixedSize(horizontal: false, vertical: true)
        // Keeps the chosen list in view inside the panel.
        .onAppear { if let id = list?.id { reader.scrollTo(id, anchor: .center) } }
        .onChange(of: list?.id) { if let id = list?.id { withAnimation { reader.scrollTo(id) } } }
      }
    }
    .padding(12)
    .card()
    .accessibilityElement(children: .contain)
    .accessibilityLabel(L("wordLists.words.lists"))
  }

  private var noMatch: some View {
    Text(L("wordLists.words.noMatch")).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
      .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
  }

  private var picker: some View {
    let shown = matchingPacks(overviews, category: category, query: pickerQuery)
    return VStack(alignment: .leading, spacing: 16) {
      HStack(alignment: .top) {
        VStack(alignment: .leading, spacing: 6) {
          Text(L("wordLists.words.pickerTitle")).font(.system(size: 18, weight: .semibold))
          Text(L("wordLists.words.pickerDescription")).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
        }
        Spacer()
        Button { pickerOpen = false } label: { Image(systemName: "xmark").font(.system(size: 14)) }
          .buttonStyle(.typle(.ghost, size: .icon))
          .accessibilityLabel(L("common.close"))
      }
      SearchField(prompt: L("wordLists.words.filter"), text: $pickerQuery)
      CategorySelect(labels: labels, value: $category, height: 40)
      ScrollViewReader { reader in
        ScrollView {
          if shown.isEmpty {
            noMatch
          } else {
            WordListOptions(packs: shown, selectedId: list?.id, query: pickerQuery, onSelect: choose)
          }
        }
        .onAppear { if let id = list?.id { reader.scrollTo(id, anchor: .center) } }
      }
      .accessibilityLabel(L("wordLists.words.candidates"))
    }
    .padding(24)
    .frame(maxWidth: 448)
    .background(Palette.card)
    .sheetSize(width: 448, height: 600)
    .presentationDetents([.large])
  }

  // MARK: The words

  @ViewBuilder
  private func card(wide: Bool) -> some View {
    if let list {
      VStack(alignment: .leading, spacing: 0) {
        // The buttons sit beside the name, or below it when they do not fit (flex-wrap).
        ViewThatFits(in: .horizontal) {
          HStack(alignment: .top, spacing: 16) {
            about(list).frame(maxWidth: .infinity, alignment: .leading)
            actions(list, wide: wide)
          }
          VStack(alignment: .leading, spacing: 12) {
            about(list)
            actions(list, wide: wide)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .hairline(.bottom)
        WordTable(list: list)
      }
      .card()
    }
  }

  private func about(_ list: WordList) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      PracticeNameText(list: list).font(.system(size: 18, weight: .bold)).fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)
      if !(list.category ?? "").isEmpty || !(list.tags ?? []).isEmpty {
        WrapLayout(spacing: 4, lineSpacing: 4) { LabelChips(category: list.category, tags: list.tags) }
      }
      Text(L("wordLists.words.wordCount", list.words.count)).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
    }
  }

  private func actions(_ list: WordList, wide: Bool) -> some View {
    HStack(spacing: 8) {
      if !wide {
        Button { pickerOpen = true } label: { Label(L("wordLists.words.switch"), systemImage: "chevron.up.chevron.down") }
          .buttonStyle(.typle(.outline, size: .lg))
          .accessibilityLabel(L("wordLists.words.switchList", practiceNameString(list)))
      }
      Button { app.practice(listId: list.id) } label: { Label(L("wordLists.words.practice"), systemImage: "keyboard") }
        .buttonStyle(.typle(.primary, size: .lg))
        .accessibilityLabel(L("wordLists.words.practiceList", practiceNameString(list)))
      // As on the web, a followed list has 編集 too, which shows why it cannot be edited.
      Button { app.navigate(.editList(list.id)) } label: { Label(L("wordLists.words.edit"), systemImage: "pencil") }
        .buttonStyle(.typle(.outline, size: .lg))
        .accessibilityLabel(L("wordLists.words.editList", practiceNameString(list)))
    }
    .fixedSize()
  }
}

/// Two columns at every width: the number, and the text to type with the shown word and the note under it
/// (src/components/Words/WordTable.tsx). The shown word is left out when it is the same as the text to type.
private struct WordTable: View {
  var list: WordList

  var body: some View {
    LazyVStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 8) {
        Text("#").frame(width: 32, alignment: .trailing).accessibilityLabel(L("wordLists.words.number"))
        Text(L("wordLists.editor.input"))
      }
      .font(.system(size: 14, weight: .medium))
      .padding(.horizontal, 24)
      .frame(height: 40)
      .frame(maxWidth: .infinity, alignment: .leading)
      .hairline(.bottom)
      .accessibilityAddTraits(.isHeader)
      ForEach(Array(list.words.enumerated()), id: \.offset) { index, word in
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Text("\(index + 1)").font(.system(size: 14)).monospacedDigit().foregroundStyle(Palette.mutedForeground)
            .frame(width: 32, alignment: .trailing)
          VStack(alignment: .leading, spacing: 4) {
            Text(word.input).font(.system(size: 14, weight: .medium, design: .monospaced))
            if word.display != word.input { Text(word.display).font(.system(size: 14)) }
            if !word.annotation.isEmpty {
              Text(word.annotation).font(.system(size: 13)).foregroundStyle(Palette.mutedForeground)
            }
          }
          .fixedSize(horizontal: false, vertical: true)
          .textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) { if index < list.words.count - 1 { Hairline() } }
        .accessibilityElement(children: .combine)
      }
    }
  }
}

/// NoWords: no list yet, with the way to make a pack.
private struct NoWords: View {
  @Environment(AppModel.self) private var app

  var body: some View {
    VStack(spacing: 16) {
      Image(systemName: "text.badge.plus").font(.system(size: 22)).foregroundStyle(Palette.mutedForeground)
        .frame(width: 48, height: 48).background(Palette.muted, in: Circle())
      VStack(spacing: 6) {
        Text(L("wordLists.empty.title")).font(.system(size: 16, weight: .bold))
        Text(L("wordLists.empty.description")).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
          .multilineTextAlignment(.center).frame(maxWidth: 448)
      }
      Button { app.navigate(.createPack) } label: { Label(L("wordLists.manager.create"), systemImage: "plus") }
        .buttonStyle(.typle(.primary))
    }
    .frame(maxWidth: .infinity)
    .padding(.horizontal, 24)
    .padding(.vertical, 48)
    .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.xl))
    .overlay(RoundedRectangle(cornerRadius: Radius.xl).strokeBorder(Palette.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
  }
}
