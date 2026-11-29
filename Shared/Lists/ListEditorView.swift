import SwiftUI
import TypleCore
import UniformTypeIdentifiers

/// Creating or editing a list, as a page like /create and /edit?list=<id> (src/components/WordListEditor.tsx). An empty
/// 入力する文字 means the same as the word shown, and whitespace in words is kept, since it can be meant to be typed.
/// A new list chooses no pack: it goes to `packId` (a pack's 「リストを追加」) while that is a pack of one's own, or starts a
/// pack of its own named after it. An edited list can move to another pack of one's own, or to a new one.
struct ListEditorView: View {
  @Environment(AppModel.self) private var app
  let listId: String?
  /// The pack a new list is added to (`/create?pack=<id>`).
  var packId: String? = nil

  private typealias Row = ListEditorRow
  private typealias Field = ListEditorField

  @State private var name = ""
  /// The pack chosen, or nil for a new pack named after the list.
  @State private var chosenPack: String?
  /// The level, such as 初級: one at most, empty for none.
  @State private var level = ""
  @State private var savedPack: String?
  @State private var savedLevel = ""
  /// A refused save of the name or level, shown on its field until the name, pack or level change.
  @State private var failure: (key: String, name: String, pack: String?, level: String)?
  @State private var rows: [Row] = []
  @State private var saved: (String, [Word])?
  /// The Handwriting mark being edited, and as it was when loaded or saved.
  @State private var writing: WritingMark?
  @State private var savedWriting: WritingMark?
  @State private var errorMessage: String?
  @State private var nameError: String?
  @State private var rowErrors: [UUID: String] = [:]
  @State private var importing = false
  @State private var imported: [Word]?
  @State private var saving = false
  @State private var confirmDiscard = false
  @State private var loaded = false
  /// The id of a new list, kept however many times saving is retried.
  @State private var draftId = randomId()
  @FocusState private var focus: Field?

  private var original: WordList? { listId.flatMap { id in app.lists.first { $0.id == id } } }
  private var originalPack: WordPack? { original.flatMap { list in app.packs.first { $0.id == list.packId } } }
  private var words: [Word] { rows.map(\.word) }
  private var changed: Bool {
    saved.map { $0.0 != name || $0.1 != words || savedWriting != writing || savedPack != chosenPack || savedLevel != level } ?? false
  }
  /// The pack a list moving away leaves without lists, which is then deleted.
  private var lonePack: WordPack? { original.flatMap { loneListPack(app.library, $0.packId) } }
  private var leavingLonePack: Bool { lonePack != nil && chosenPack != original?.packId }
  private var failureShown: String? {
    guard let failure, failure.name == name, failure.pack == chosenPack else { return nil }
    return failure.key
  }
  private var duplicateName: Bool { failureShown == "listNameDuplicate" }
  private var levelError: String? {
    guard let key = failureShown, key == "levelsConflict" || key == "tooManyLevels", failure?.level == level else { return nil }
    return errorText(TypleError(key))
  }

  var body: some View {
    VStack(spacing: 0) {
      if listId != nil && original == nil && loaded {
        PageScroll {
          ScreenNotice(text: L("wordLists.page.notFound"), link: (L("wordLists.page.title"), { app.navigate(.lists) }))
        }
      } else if let pack = originalPack, pack.isFollowed {
        // The lists of a followed pack are not edited: the notice replaces the editor, with the way back.
        PageScroll {
          ScreenNotice(text: errorText(TypleError("packFollowed")), link: (L("wordLists.page.title"), { app.navigate(.packs(pack: pack.id, list: nil)) }))
        }
      } else {
        editor
      }
    }
    .onAppear(perform: load)
    .fileImporter(isPresented: $importing, allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .plainText]) { readFile($0) }
    .confirmationDialog(L("wordLists.import.existing"), isPresented: Binding(get: { imported != nil }, set: { if !$0 { imported = nil } }),
                        titleVisibility: .visible, presenting: imported) { words in
      Button(L("wordLists.import.add", words.count)) { add(words, replacing: false) }
      Button(L("wordLists.import.replaceWith", words.count), role: .destructive) { add(words, replacing: true) }
    } message: { words in
      Text(L("wordLists.import.appendHint", rows.filter(\.filled).count, words.count))
    }
    .confirmationDialog(L("wordLists.editor.discardTitle"), isPresented: $confirmDiscard, titleVisibility: .visible) {
      Button(L("wordLists.editor.discard"), role: .destructive) { app.navigate(.lists) }
      Button(L("wordLists.editor.keepEditing"), role: .cancel) {}
    } message: {
      Text(L("wordLists.editor.discardDescription"))
    }
  }

  private var editor: some View {
    PageScroll {
      Button { leave() } label: {
        HStack(spacing: 6) { Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold)); Text(L("wordLists.editor.back")) }
          .font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
      }
      .buttonStyle(.plain)
      PageHeader(title: original == nil ? L("wordLists.page.createTitle") : L("wordLists.page.editTitle"), description: description)
      if let errorMessage {
        Label(errorMessage, systemImage: "exclamationmark.triangle").font(.system(size: 14)).foregroundStyle(Palette.destructive)
          .padding(14).frame(maxWidth: .infinity, alignment: .leading)
          .callout(.destructive)
      }
      basicsCard
      wordsCard
      if let original, !original.records.isEmpty, original.words.count != words.count, currentRecordCount(original) > 0 {
        Text(L("wordLists.editor.recount", original.words.count, words.count, currentRecordCount(original)))
          .font(.system(size: 13)).foregroundStyle(Palette.amber)
          .padding(14).frame(maxWidth: .infinity, alignment: .leading)
          .callout(.warning)
      }
      footer
    }
  }

  private var description: String {
    guard let original else { return L("wordLists.editor.description") }
    let practice = original.records.isEmpty ? L("wordLists.row.notPracticed")
      : L("wordLists.row.practiced", original.records.count, Format.day(listOverviews([original])[0].lastPracticed.map { Date(timeIntervalSince1970: $0 / 1000) } ?? Date()))
    return L("wordLists.page.editDescription", original.words.count, practice)
  }

  /// WordListBasics: where the list goes, its name, its level and whether it is for Handwriting.
  private var basicsCard: some View {
    VStack(alignment: .leading, spacing: 8) {
      if original == nil, let chosenPack, let pack = app.ownPacks.first(where: { $0.id == chosenPack }) {
        Text(L("wordLists.editor.addingTo", pack.name)).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground).padding(.bottom, 8)
      }
      if original != nil { packField }
      label(L("wordLists.editor.name"), required: true)
      TextField("", text: $name)
        .font(.system(size: 14))
        .plainInput()
        .focused($focus, equals: .name)
        .padding(.horizontal, 12)
        .frame(height: 44)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.md))
        .outlined(radius: Radius.md, color: nameError == nil && !duplicateName ? Palette.input : Palette.destructive)
        .submitLabel(.next)
        .onSubmit { focus = rows.first.map { .display($0.id) } }
        .accessibilityLabel(L("wordLists.editor.name"))
      if let nameError {
        FieldErrorText(text: nameError)
      } else if duplicateName {
        FieldErrorText(text: errorText(TypleError("listNameDuplicate")))
      }
      Text(L("wordLists.editor.nameHelp")).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
      // LevelFields: one optional level.
      label(L("wordLists.editor.levels"), required: false).padding(.top, 8)
      InputBox(placeholder: L("wordLists.editor.levelPlaceholder"), text: Binding(get: { level }, set: { level = String($0.prefix(maxLevel)) }),
               invalid: levelError != nil)
        .accessibilityLabel(L("wordLists.editor.levels"))
      if let levelError { FieldErrorText(text: levelError) }
      Text(L("wordLists.editor.levelsHelp")).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
      WritingMarkCard(writing: $writing, embedded: true).padding(.top, 8)
    }
    .padding(24)
    .card()
  }

  /// The pack of an edited list: the packs of one's own, or a new pack named after the list.
  @ViewBuilder
  private var packField: some View {
    label(L("wordLists.editor.pack"), required: false)
    Menu {
      Picker(L("wordLists.editor.pack"), selection: $chosenPack) {
        ForEach(app.ownPacks) { pack in Text(pack.name).tag(String?.some(pack.id)) }
        Text(L("wordLists.editor.newPack")).tag(String?.none)
      }
      .menuPicker()
    } label: {
      HStack {
        Text(chosenPack.flatMap { id in app.ownPacks.first { $0.id == id }?.name } ?? L("wordLists.editor.newPack"))
          .foregroundStyle(Palette.foreground).lineLimit(1)
        Spacer()
        Image(systemName: "chevron.up.chevron.down").font(.system(size: 11)).foregroundStyle(Palette.mutedForeground)
      }
      .font(.system(size: 14))
      .padding(.horizontal, 12)
      .frame(maxWidth: .infinity, minHeight: 44)
      .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.md))
      .outlined(radius: Radius.md, color: Palette.input)
      .contentShape(Rectangle())
    }
    .plainMenu()
    .frame(maxWidth: .infinity)
    .accessibilityLabel(L("wordLists.editor.pack"))
    if leavingLonePack, let lonePack {
      Label(L("wordLists.editor.packWillBeDeleted", lonePack.name), systemImage: "info.circle")
        .labelStyle(TightLabelStyle())
        .font(.system(size: 13))
        .foregroundStyle(Palette.amber)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.amberSoft, in: RoundedRectangle(cornerRadius: Radius.lg))
    }
    Text(L("wordLists.editor.packHelp")).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground).padding(.bottom, 8)
  }

  private func label(_ text: String, required: Bool) -> some View {
    HStack(spacing: 2) {
      Text(text).font(.system(size: 14, weight: .semibold))
      if required { Text("*").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.destructive) }
    }
  }

  private var wordsCard: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 10) {
        Text(L("wordLists.editor.words")).font(.system(size: 16, weight: .bold))
        CountBadge(text: "\(rows.count) / \(maxWords.formatted())")
        Spacer()
        Button { importing = true } label: { Label(L("wordLists.import.open"), systemImage: "square.and.arrow.up") }
          .buttonStyle(.typle(.outline, size: .sm))
      }
      .padding(.horizontal, 24)
      .padding(.vertical, 16)
      WordTableHeader()
      ForEach($rows) { $row in
        let index = rows.firstIndex { $0.id == row.id } ?? 0
        if index > 0 { Hairline() }
        WordRowView(row: $row, index: index, count: rows.count, error: rowErrors[row.id], focus: $focus,
                    onSubmit: next(after:), onMove: move, onRemove: remove) { id in
          guard let from = rows.firstIndex(where: { $0.id == id }) else { return false }
          move(from, to: index)
          return true
        }
      }
      Hairline()
      VStack(alignment: .leading, spacing: 12) {
        Button { addRow() } label: {
          Label(L("wordLists.editor.addWord"), systemImage: "plus")
            .font(.system(size: 14))
            .labelStyle(TightLabelStyle())
            .foregroundStyle(Palette.mutedForeground)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .overlay(RoundedRectangle(cornerRadius: Radius.lg).strokeBorder(Palette.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(rows.count >= maxWords)
        WordEditorHints()
      }
      .padding(.horizontal, 24)
      .padding(.vertical, 16)
    }
    .card()
  }

  private var footer: some View {
    ListEditorFooter(changed: changed, wordCount: rows.filter(\.filled).count, saving: saving, onCancel: leave, onSave: save)
  }

  // MARK: Actions

  private func load() {
    guard !loaded else { return }
    loaded = true
    // A pack that is gone, or followed, is not offered: the list then starts a pack of its own.
    let wanted = original?.packId ?? packId
    chosenPack = app.ownPacks.contains { $0.id == wanted } ? wanted : nil
    if let original {
      name = original.name
      rows = original.words.map(Row.init(editing:))
      writing = original.writing
      level = original.levels?.first ?? ""
    } else {
      rows = [Row.empty]
      focus = .name
    }
    saved = (name, words)
    savedWriting = writing
    savedPack = chosenPack
    savedLevel = level
  }

  private func leave() {
    if changed { confirmDiscard = true } else { app.navigate(.lists) }
  }

  private func addRow() {
    let row = Row.empty
    rows.append(row)
    focus = .display(row.id)
  }

  private func next(after field: Field) {
    switch field {
    case .name: focus = rows.first.map { .display($0.id) }
    case .display(let id): focus = .input(id)
    case .input(let id): focus = .annotation(id)
    case .annotation(let id):
      guard let index = rows.firstIndex(where: { $0.id == id }) else { return }
      if index + 1 < rows.count { focus = .display(rows[index + 1].id) } else if rows.count < maxWords { addRow() }
    }
  }

  private func move(_ from: Int, to: Int) {
    guard rows.indices.contains(from), rows.indices.contains(to), from != to else { return }
    let row = rows.remove(at: from)
    rows.insert(row, at: to)
  }

  private func remove(_ index: Int) {
    guard rows.indices.contains(index) else { return }
    rows.remove(at: index)
    if rows.isEmpty { rows = [Row.empty] }
  }

  private func readFile(_ result: Result<URL, Error>) {
    errorMessage = nil
    do {
      let url = try result.get()
      guard let format = WordFileFormat(fileName: url.lastPathComponent) else { throw TypleError("importFileType") }
      let access = url.startAccessingSecurityScopedResource()
      defer { if access { url.stopAccessingSecurityScopedResource() } }
      let words = try parseWordData(try Data(contentsOf: url), format: format)
      if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { name = url.deletingPathExtension().lastPathComponent }
      if rows.contains(where: \.filled) { imported = words } else { add(words, replacing: true) }
    } catch {
      errorMessage = errorText(error)
    }
  }

  private func add(_ words: [Word], replacing: Bool) {
    let kept = replacing ? [] : rows.filter(\.filled)
    guard kept.count + words.count <= maxWords else {
      errorMessage = errorText(TypleError("importTooManyRows"))
      return
    }
    rows = kept + words.map(Row.init(editing:))
    imported = nil
  }

  private func save() {
    errorMessage = nil
    failure = nil
    nameError = nil
    rowErrors = [:]
    // Every row is checked and saved, as in the web app: an empty row has no word shown, so it must be filled in or
    // deleted.
    for problem in draftProblems(name: name, words: rows.map { ($0.id, $0.word) }) {
      switch problem {
      case .name: nameError = errorText(TypleError("listNameRequired"))
      case .display(let id): rowErrors[id] = L("wordLists.editor.displayRequired")
      case .input(let id): rowErrors[id] = L("wordLists.editor.inputBlank")
      }
    }
    guard rowErrors.isEmpty, nameError == nil else {
      errorMessage = L("wordLists.editor.errorCount", rowErrors.count + (nameError == nil ? 0 : 1))
      return
    }
    // The category and tags are the pack's, so the list carries none.
    let list = WordList(id: original?.id ?? draftId, name: name, words: rows.map(\.saved),
                        records: original?.records ?? [], createdAt: original?.createdAt ?? isoString(Date()),
                        levels: level.trimmed.isEmpty ? nil : [level], writing: writing)
    let editing = original != nil
    let pack = chosenPack
    saving = true
    Task {
      do {
        var target: String?
        try await app.updateLibrary { library in
          let next = try saveListInPack(library, list, packId: pack, editing: editing)
          target = next.lists.first { $0.id == list.id }?.packId
          return next
        }
        saved = (name, words)
        savedWriting = writing
        savedPack = chosenPack
        savedLevel = level
        // The list's pack, possibly a new one, is opened so the row is there to return to.
        if editing {
          app.notify(L("wordLists.page.updated", name.trimmed))
          app.navigate(.packs(pack: target, list: list.id))
        } else {
          app.notify(L("wordLists.page.created", name.trimmed))
          app.navigate(.packs(pack: target, list: nil))
        }
      } catch {
        let key = (error as? TypleError)?.key
        if let key, ["listNameDuplicate", "levelsConflict", "tooManyLevels"].contains(key) {
          failure = (key, name, chosenPack, level)
          if key == "listNameDuplicate" { focus = .name }
        } else {
          errorMessage = errorText(error)
        }
      }
      saving = false
    }
  }
}
