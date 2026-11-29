import SwiftUI
import TypleCore

/// パックを作成 (/packs/create) without `packId`, and a pack's page (/packs/edit?pack=<id>) with it
/// (src/components/PackEditor.tsx and the two pages). A pack is made of lists already saved, which move into it; an
/// existing pack's fields and the order of its lists are edited. A followed pack has no form: it is copied or unfollowed.
struct PackEditorView: View {
  @Environment(AppModel.self) private var app
  var packId: String?

  @State private var unfollowing: WordPack?
  @State private var copyError: String?
  @State private var saving = false

  var body: some View {
    if let packId {
      if let pack = app.packs.first(where: { $0.id == packId }) {
        if pack.isFollowed { followed(pack) } else { PackForm(pack: pack).id(pack.id) }
      } else {
        PageScroll { ScreenNotice(text: errorText(TypleError("packDeleted")), link: (L("wordLists.page.title"), { app.navigate(.lists) })) }
      }
    } else if ownLists.isEmpty {
      PageScroll { ScreenNotice(text: L("wordLists.packEditor.noLists"), link: (L("wordLists.packEditor.createList"), { app.navigate(.createList) })) }
    } else {
      PackForm(pack: nil)
    }
  }

  /// The lists a new pack can be made of: the lists of a followed pack are the catalog's and cannot move.
  private var ownLists: [WordList] {
    let own = Set(app.ownPacks.map(\.id))
    return app.lists.filter { $0.packId.map(own.contains) == true }
  }

  /// A followed pack: its name, why it has no form, and the ways on.
  private func followed(_ pack: WordPack) -> some View {
    let mine = app.library.lists.filter { $0.packId == pack.id }.count
    return PageScroll {
      VStack(alignment: .leading, spacing: 16) {
        Text(pack.name).font(.system(size: 26, weight: .bold)).fixedSize(horizontal: false, vertical: true)
        if let copyError { FieldErrorText(text: copyError) }
        ScreenNotice(text: errorText(TypleError("packFollowed")))
        HStack(spacing: 8) {
          Button { app.navigate(.packs(pack: pack.id, list: nil)) } label: { Label(L("wordLists.catalog.back"), systemImage: "arrow.left") }
            .buttonStyle(.typle(.outline))
          Button { copy(pack) } label: { Label(L("wordLists.pack.copy"), systemImage: "plus.square.on.square") }
            .buttonStyle(.typle(.primary))
            .disabled(saving || app.ownListCount + mine > maxLists)
          Button { unfollowing = pack } label: { Label(L("wordLists.follow.unfollow"), systemImage: "person.badge.minus") }
            .buttonStyle(.typle(.destructive))
            .disabled(saving)
        }
      }
    }
    .sheet(item: $unfollowing) { pack in UnfollowSheet(pack: pack) { app.navigate(.lists) } }
  }

  private func copy(_ pack: WordPack) {
    Task {
      saving = true
      defer { saving = false }
      do {
        let copy = try await app.copyPack(id: pack.id)
        app.notify(L("wordLists.page.created", copy.name))
        app.navigate(.packs(pack: copy.id, list: nil))
      } catch {
        copyError = errorText(error)
      }
    }
  }
}

/// The form of PackEditor: the pack's fields, then the lists to make it of (a new pack) or the order of its lists, and
/// the save bar. Leaving with unsaved changes asks first.
private struct PackForm: View {
  @Environment(AppModel.self) private var app
  var pack: WordPack?

  @State private var fields = PackInput(name: "")
  @State private var initialFields = PackInput(name: "")
  @State private var storedOrder: [String] = []
  @State private var initialOrder: [String] = []
  @State private var chosen: [String] = []
  @State private var query = ""
  @State private var saving = false
  @State private var confirmDiscard = false
  @State private var failure: (key: String, name: String)?
  @State private var serverError: String?
  @State private var loaded = false
  /// The new pack's id, kept however many times saving is retried.
  @State private var newPackId = randomId()

  /// When creating, the lists that can be chosen; when editing, the pack's lists in saved order.
  private var lists: [WordList] {
    if let pack { return app.lists.filter { $0.packId == pack.id } }
    let own = Set(app.ownPacks.map(\.id))
    return app.lists.filter { $0.packId.map(own.contains) == true }
  }

  private var order: [String] {
    pack != nil ? reconcileOrder(storedOrder, lists) : lists.map(\.id).filter { chosen.contains($0) }
  }

  private var dirty: Bool {
    !samePackInput(fields, initialFields) || order != (pack != nil ? reconcileOrder(initialOrder, lists) : [])
  }

  private var nameError: String? {
    guard let failure, failure.name == fields.name else { return nil }
    return errorText(TypleError(failure.key))
  }

  var body: some View {
    PageScroll {
      Button { cancel() } label: {
        HStack(spacing: 6) { Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold)); Text(L("wordLists.page.title")) }
          .font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
      }
      .buttonStyle(.plain)
      PageHeader(title: pack == nil ? L("wordLists.packEditor.createTitle") : L("wordLists.packEditor.editTitle"),
                 description: pack == nil ? L("wordLists.packEditor.createDescription") : L("wordLists.packEditor.editDescription"))
      PackFieldsCard(value: $fields, suggestions: packLabels(app.packs, locale: Localization.locale), nameError: nameError)
      if pack == nil {
        PackListChoices(lists: lists, packs: app.packs, chosen: $chosen, query: $query, disabled: saving)
      } else {
        PackListOrder(order: order, lists: lists, saving: saving, onMove: move)
      }
    }
    .safeAreaInset(edge: .bottom) { saveBar }
    .onAppear(perform: load)
    .confirmationDialog(L("wordLists.editor.discardTitle"), isPresented: $confirmDiscard, titleVisibility: .visible) {
      Button(L("wordLists.editor.discard"), role: .destructive) { leave() }
      Button(L("wordLists.editor.keepEditing"), role: .cancel) {}
    } message: {
      Text(L("wordLists.editor.discardDescription"))
    }
  }

  /// The bar that stays at the bottom: whether there are changes, or why saving failed, then キャンセル and 保存.
  private var saveBar: some View {
    HStack(spacing: 12) {
      if let serverError {
        FieldErrorText(text: serverError)
      } else if dirty {
        Circle().fill(Color.orange).frame(width: 8, height: 8)
        Text(L("wordLists.editor.unsaved")).fontWeight(.medium)
      } else {
        Text(L("wordLists.editor.noChanges")).foregroundStyle(Palette.mutedForeground)
      }
      Spacer()
      Button(L("common.form.cancel"), action: cancel).buttonStyle(.typle(.ghost, size: .lg))
      Button(saving ? L("common.form.saving") : L("wordLists.editor.save"), action: save)
        .buttonStyle(.typle(.primary, size: .lg))
        .keyboardShortcut(.return, modifiers: .command)
        .disabled(saving)
    }
    .font(.system(size: 14))
    .padding(.horizontal, 20)
    .padding(.vertical, 12)
    .background(Palette.background.opacity(0.95), in: RoundedRectangle(cornerRadius: Radius.xl))
    .outlined(radius: Radius.xl)
    .shadow(color: .black.opacity(0.08), radius: 10, y: 2)
    .frame(maxWidth: 960)
    .padding(.horizontal, 32)
    .padding(.bottom, 16)
  }

  private func load() {
    guard !loaded else { return }
    loaded = true
    fields = packFieldsOf(pack)
    initialFields = fields
    if pack != nil {
      storedOrder = lists.map(\.id)
      initialOrder = storedOrder
    }
  }

  /// Moves a list to the place `target` of the order shown.
  private func move(_ id: String, _ target: Int) {
    var current = order
    guard !saving, let from = current.firstIndex(of: id), current.indices.contains(target), target != from else { return }
    current.insert(current.remove(at: from), at: target)
    storedOrder = current
  }

  private func cancel() {
    if dirty { confirmDiscard = true } else { leave() }
  }

  private func leave() {
    if let pack { app.navigate(.packs(pack: pack.id, list: nil)) } else { app.navigate(.lists) }
  }

  private func save() {
    guard !saving else { return }
    serverError = nil
    failure = nil
    let fields = fields
    let order = order
    let pack = pack
    let id = newPackId
    saving = true
    Task {
      defer { saving = false }
      do {
        if let pack {
          try await app.updateLibrary { try reorderPackLists(try updatePack($0, packId: pack.id, fields), packId: pack.id, order) }
          app.notify(L("wordLists.packEditor.updated", fields.name.trimmed))
          app.navigate(.packs(pack: pack.id, list: nil))
        } else {
          try await app.updateLibrary { try createPackFromLists($0, fields, listIds: order, packId: id) }
          app.notify(L("wordLists.packEditor.created", fields.name.trimmed))
          app.navigate(.packs(pack: id, list: nil))
        }
      } catch {
        let key = (error as? TypleError)?.key
        if let key, key == "packNameRequired" || key == "packNameDuplicate" {
          failure = (key, fields.name)
        } else {
          serverError = errorText(error)
        }
      }
    }
  }
}

/// True when the two inputs would save the same pack (samePackInput).
private func samePackInput(_ a: PackInput, _ b: PackInput) -> Bool {
  a.name == b.name && (a.description ?? "") == (b.description ?? "") && (a.category ?? "") == (b.category ?? "") && (a.tags ?? []) == (b.tags ?? [])
}

/// PackFields: the name, description, category and tags of a pack. The name's error is found on saving.
private struct PackFieldsCard: View {
  @Binding var value: PackInput
  var suggestions: Labels
  var nameError: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      fieldLabel(L("wordLists.packEditor.name"), required: true)
      InputBox(placeholder: "", text: Binding(get: { value.name }, set: { value.name = String($0.prefix(maxPackName)) }), invalid: nameError != nil, height: 44)
        .accessibilityLabel(L("wordLists.packEditor.name"))
      if let nameError { FieldErrorText(text: nameError) }
      Text(L("wordLists.packEditor.nameHelp")).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
      fieldLabel(L("wordLists.packEditor.descriptionLabel"), required: false).padding(.top, 8)
      TextField(L("wordLists.packEditor.descriptionPlaceholder"),
                text: Binding(get: { value.description ?? "" }, set: { value.description = String($0.prefix(maxPackDescription)) }), axis: .vertical)
        .lineLimit(3...8)
        .font(.system(size: 14))
        .plainInput()
        .padding(12)
        .frame(minHeight: 72, alignment: .topLeading)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.md))
        .outlined(radius: Radius.md, color: Palette.input)
        .accessibilityLabel(L("wordLists.packEditor.descriptionLabel"))
      LabelFields(category: Binding(get: { value.category ?? "" }, set: { value.category = $0 }),
                  tags: Binding(get: { value.tags ?? [] }, set: { value.tags = $0 }), suggestions: suggestions)
        .padding(.top, 8)
    }
    .padding(24)
    .card()
  }
}

private func fieldLabel(_ text: String, required: Bool) -> some View {
  HStack(spacing: 2) {
    Text(text).font(.system(size: 14, weight: .semibold))
    if required { Text("*").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.destructive) }
  }
}

/// The category, typed or chosen from those in use, and the tags, added the same way and shown as chips
/// (src/components/WordLists/LabelFields.tsx). A comma (or 、 and ，) ends a tag, so "Go, CLI" becomes two.
private struct LabelFields: View {
  @Binding var category: String
  @Binding var tags: [String]
  var suggestions: Labels
  @State private var tagDraft = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      fieldLabel(L("wordLists.editor.category"), required: false)
      HStack(spacing: 8) {
        InputBox(placeholder: L("wordLists.editor.categoryPlaceholder"), text: Binding(get: { category }, set: { category = String($0.prefix(maxCategory)) }),
                 height: 44)
          .accessibilityLabel(L("wordLists.editor.category"))
        if !category.isEmpty {
          Button { category = "" } label: { Image(systemName: "xmark") }
            .buttonStyle(.typle(.ghost, size: .iconLg))
            .accessibilityLabel(L("wordLists.editor.clearCategory"))
        }
        if !suggestions.categories.isEmpty {
          Menu {
            ForEach(suggestions.categories, id: \.name) { item in Button(item.name) { category = item.name } }
          } label: { suggestionLabel(L("wordLists.editor.chooseCategory")) }
          .plainMenu()
        }
      }
      Text(L("wordLists.editor.categoryHelp")).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)

      fieldLabel(L("wordLists.editor.tags"), required: false).padding(.top, 8)
      if !tags.isEmpty {
        WrapLayout(spacing: 6, lineSpacing: 6) {
          ForEach(tags, id: \.self) { tag in
            HStack(spacing: 4) {
              Text("#\(tag)").lineLimit(1)
              Button { tags.removeAll { $0 == tag } } label: { Image(systemName: "xmark").font(.system(size: 9, weight: .bold)) }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.mutedForeground)
                .accessibilityLabel(L("wordLists.editor.removeTag", tag))
            }
            .font(.system(size: 13))
            .padding(.leading, 10)
            .padding(.trailing, 8)
            .frame(height: 28)
            .overlay(Capsule().strokeBorder(Palette.border))
          }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("wordLists.editor.tagList"))
      }
      HStack(spacing: 8) {
        InputBox(placeholder: tags.count >= maxTags ? L("wordLists.editor.tagsFull", maxTags) : L("wordLists.editor.tagPlaceholder"),
                 text: Binding(get: { tagDraft }, set: { tagDraft = String($0.prefix(maxTag * 4)) }), height: 44)
          .onSubmit { addTags(tagDraft) }
          .disabled(tags.count >= maxTags)
          .accessibilityLabel(L("wordLists.editor.addTag"))
        Button { addTags(tagDraft) } label: { Image(systemName: "plus") }
          .buttonStyle(.typle(.outline, size: .iconLg))
          .disabled(tagDraft.trimmed.isEmpty || tags.count >= maxTags)
          .accessibilityLabel(L("wordLists.editor.addTag"))
        let offered = suggestions.tags.filter { item in !tags.contains { nameKey($0) == nameKey(item.name) } }
        if !offered.isEmpty {
          Menu {
            ForEach(offered, id: \.name) { item in Button(item.name) { addTags(item.name) } }
          } label: { suggestionLabel(L("wordLists.editor.addTag")) }
          .plainMenu()
          .disabled(tags.count >= maxTags)
        }
      }
      Text(L("wordLists.editor.tagsHelp", maxTags)).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
    }
  }

  private func suggestionLabel(_ text: String) -> some View {
    Image(systemName: "chevron.up.chevron.down").font(.system(size: 13)).foregroundStyle(Palette.mutedForeground)
      .frame(width: 44, height: 44)
      .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.md))
      .outlined(radius: Radius.md, color: Palette.input)
      .accessibilityLabel(text)
  }

  /// The tags with `text` added: its parts, trimmed, unless already there in any case, up to maxTags.
  private func addTags(_ text: String) {
    let parts = text.split(whereSeparator: { ",、，".contains($0) }).map { String(String($0).trimmed.prefix(maxTag)) }
    tags = Array((normalizeLabels(category: nil, tags: tags + parts).tags ?? []).prefix(maxTags))
    tagDraft = ""
  }
}

/// PackListChoices: the lists a new pack is made of, chosen with check boxes. A list's pack is named when the pack holds
/// other lists too, since choosing the list takes it out of that pack.
private struct PackListChoices: View {
  var lists: [WordList]
  var packs: [WordPack]
  @Binding var chosen: [String]
  @Binding var query: String
  var disabled: Bool

  var body: some View {
    let shown = packListChoices(lists, packs, query: query)
    VStack(alignment: .leading, spacing: 12) {
      VStack(alignment: .leading, spacing: 4) {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Text(L("wordLists.packEditor.choose")).font(.system(size: 16, weight: .bold)).accessibilityAddTraits(.isHeader)
          Text(L("wordLists.packEditor.chosen", chosen.count)).font(.system(size: 12)).monospacedDigit().foregroundStyle(Palette.mutedForeground)
        }
        Text(L("wordLists.packEditor.chooseHelp")).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
      }
      SearchField(prompt: L("wordLists.packEditor.chooseFilter"), text: $query)
      if shown.isEmpty {
        Text(L("wordLists.packEditor.noMatch")).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground).padding(.vertical, 8)
      } else {
        ScrollView {
          LazyVStack(spacing: 4) {
            ForEach(shown, id: \.list.id) { choice in row(choice.list, inPack: choice.inPack) }
          }
        }
        .frame(maxHeight: 448)
        .fixedSize(horizontal: false, vertical: shown.count <= 7)
      }
    }
    .padding(24)
    .card()
  }

  private func row(_ list: WordList, inPack: String?) -> some View {
    let checked = chosen.contains(list.id)
    let about = [inPack.map { L("wordLists.packEditor.inPack", $0) },
                 (list.levels ?? []).isEmpty ? nil : L("wordLists.packEditor.levels", list.levels!.joined(separator: "・")),
                 L("wordLists.packEditor.wordCount", list.words.count)].compactMap { $0 }.joined(separator: " · ")
    return Button {
      chosen = checked ? chosen.filter { $0 != list.id } : chosen + [list.id]
    } label: {
      HStack(spacing: 12) {
        Image(systemName: checked ? "checkmark.square.fill" : "square").font(.system(size: 17))
          .foregroundStyle(checked ? Palette.primary : Palette.mutedForeground)
        VStack(alignment: .leading, spacing: 2) {
          Text(list.name).font(.system(size: 14, weight: .medium)).foregroundStyle(Palette.foreground).multilineTextAlignment(.leading)
          Text(about).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground).multilineTextAlignment(.leading)
        }
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 8)
      .frame(minHeight: 48)
      .background(checked ? Palette.muted : .clear, in: RoundedRectangle(cornerRadius: Radius.lg))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(disabled)
    .accessibilityAddTraits(checked ? .isSelected : [])
  }
}

/// PackListOrder: the order of a pack's lists, changed by dragging the handle or with a row's menu.
private struct PackListOrder: View {
  var order: [String]
  var lists: [WordList]
  var saving: Bool
  var onMove: (String, Int) -> Void

  var body: some View {
    let byId = Dictionary(lists.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    VStack(alignment: .leading, spacing: 12) {
      VStack(alignment: .leading, spacing: 4) {
        Text(L("wordLists.packEditor.lists")).font(.system(size: 16, weight: .bold)).accessibilityAddTraits(.isHeader)
        Text(L("wordLists.packEditor.listsHelp")).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
      }
      VStack(spacing: 8) {
        ForEach(Array(order.enumerated()), id: \.element) { index, id in
          if let list = byId[id] { row(list, index: index) }
        }
      }
    }
    .padding(24)
    .card()
  }

  private func row(_ list: WordList, index: Int) -> some View {
    let fixed = saving || order.count < 2
    let levels = (list.levels ?? []).isEmpty ? L("wordLists.packEditor.noLevels") : L("wordLists.packEditor.levels", list.levels!.joined(separator: "・"))
    return HStack(spacing: 12) {
      Image(systemName: "line.3.horizontal").font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
        .frame(width: 32, height: 40).contentShape(Rectangle())
        .draggable(list.id)
        .help(L("wordLists.packEditor.dragTitle"))
        .accessibilityLabel(L("wordLists.packEditor.drag", list.name))
        .disabled(fixed)
      Text("\(index + 1)").font(.system(size: 13)).monospacedDigit().foregroundStyle(Palette.mutedForeground).frame(width: 20)
      VStack(alignment: .leading, spacing: 2) {
        Text(list.name).font(.system(size: 14, weight: .medium)).fixedSize(horizontal: false, vertical: true)
        Text("\(levels) · \(L("wordLists.packEditor.wordCount", list.words.count))").font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      Menu {
        Button(L("wordLists.editor.moveUp")) { onMove(list.id, index - 1) }.disabled(index == 0)
        Button(L("wordLists.editor.moveDown")) { onMove(list.id, index + 1) }.disabled(index == order.count - 1)
        Button(L("wordLists.editor.moveFirst")) { onMove(list.id, 0) }.disabled(index == 0)
        Button(L("wordLists.editor.moveLast")) { onMove(list.id, order.count - 1) }.disabled(index == order.count - 1)
      } label: {
        Image(systemName: "ellipsis").font(.system(size: 15)).foregroundStyle(Palette.mutedForeground)
          .frame(width: 40, height: 40).contentShape(Rectangle())
      }
      .plainMenu()
      .disabled(fixed)
      .accessibilityLabel(L("wordLists.packEditor.listActions", list.name))
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 6)
    .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.lg))
    .outlined(radius: Radius.lg)
    .dropDestination(for: String.self) { items, _ in
      guard let id = items.first, id != list.id, order.contains(id), !fixed else { return false }
      onMove(id, index)
      return true
    }
  }
}
