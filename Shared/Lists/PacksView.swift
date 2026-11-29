import SwiftUI
import TypleCore
import UniformTypeIdentifiers

/// 単語パック (src/app/(workspace)/edit/page.tsx and components/WordLists/ListManager.tsx): the packs, each opening to its
/// lists, with search, filters, order, and the actions of packs and lists. `highlightPack` and `highlightList` come from
/// the route (`/edit?pack=<id>` and a list just saved): the pack is opened and the row is green for a moment.
struct PacksView: View {
  @Environment(AppModel.self) private var app
  var highlightPack: String?
  var highlightList: String?

  @State private var query = ""
  @State private var order = ListOrder.added
  @State private var filter = ListFilter()
  @State private var pointedPack: String?
  @State private var pointedList: String?
  @State private var error: String?
  @State private var importing = false
  @State private var saving = false
  @State private var deletingList: ListOverview?
  @State private var deletingPack: PackOverview?
  @State private var unfollowing: WordPack?
  @State private var now = Date()

  var body: some View {
    ScrollViewReader { proxy in
      PageScroll {
        PageHeader(title: L("wordLists.page.title"), description: L("wordLists.page.description")) {
          HStack(spacing: 8) {
            Button { app.navigate(.catalog) } label: { Label(L("wordLists.page.catalog"), systemImage: "books.vertical") }
              .buttonStyle(.typle(.outline))
            StorageBadge()
          }
        }
        manager
      }
      .task(id: "\(highlightPack ?? "")|\(highlightList ?? "")") { await point(proxy) }
    }
    .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { importFile($0) }
    .sheet(item: $deletingList) { item in deleteListSheet(item) }
    .sheet(item: $deletingPack) { item in
      DeleteConfirmSheet(title: L("wordLists.delete.packTitle", item.pack.name),
                         description: L("wordLists.delete.packDescription", item.lists.count, item.practiceCount)) {
        await change(L("wordLists.page.packDeleted", item.pack.name)) { try await app.deletePack(id: item.pack.id) }
      }
    }
    .sheet(item: $unfollowing) { pack in UnfollowSheet(pack: pack) }
  }

  // MARK: The manager

  @ViewBuilder
  private var manager: some View {
    let all = packOverviews(app.library)
    let labels = packLabels(app.packs, locale: Localization.locale)
    let narrowed = !query.trimmed.isEmpty || filter.isFiltered
    let shown = sortPacks(all.filter { matchesPackQuery($0, query) && matchesFilter(category: $0.pack.category, tags: $0.pack.tags, filter) },
                          order: order, locale: Localization.locale)
    let full = app.ownListCount >= maxLists
    if app.lists.isEmpty {
      VStack(alignment: .leading, spacing: 12) {
        emptyLists
        if let error { FieldErrorText(text: error) }
      }
    } else {
      VStack(alignment: .leading, spacing: 12) {
        heading(full: full)
        if full { Text(L("wordLists.manager.full", maxLists)).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground) }
        if let error { FieldErrorText(text: error) }
        PackToolbar(query: $query, filter: $filter, order: $order, labels: labels, shownCount: shown.count, totalCount: all.count, narrowed: narrowed)
        if shown.isEmpty {
          noMatch
        } else {
          VStack(spacing: 0) {
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, item in
              if index > 0 { Hairline() }
              packRow(item, open: narrowed || app.openPacks.contains(item.pack.id), full: full)
            }
          }
          .card()
        }
        Text(L("wordLists.manager.csvNote")).font(.system(size: 12)).foregroundStyle(Palette.mutedForeground)
      }
    }
  }

  private func heading(full: Bool) -> some View {
    WrapLayout(spacing: 8, lineSpacing: 8) {
      Text(L("wordLists.manager.heading")).font(.system(size: 16, weight: .bold)).accessibilityAddTraits(.isHeader)
      CountBadge(text: L("wordLists.manager.ownCount", app.ownListCount, maxLists))
        .help(L("wordLists.manager.limitTitle", maxLists, maxFollowedPacks))
      CountBadge(text: L("wordLists.manager.followedCount", app.followedPackCount, maxFollowedPacks))
        .help(L("wordLists.manager.limitTitle", maxLists, maxFollowedPacks))
      Button { importing = true } label: { Label(L("wordLists.manager.importFile"), systemImage: "square.and.arrow.down") }
        .buttonStyle(.typle(.outline))
        .disabled(full || saving)
      Button { app.navigate(.createPack) } label: { Label(L("wordLists.manager.createPack"), systemImage: "plus") }
        .buttonStyle(.typle(.outline))
      Button { app.navigate(.createList) } label: { Label(L("wordLists.manager.createList"), systemImage: "plus") }
        .buttonStyle(.typle(.primary))
        .disabled(full)
    }
    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
  }

  /// EmptyLists: no pack yet, with the ways to start, restoring a pack file included.
  private var emptyLists: some View {
    VStack(spacing: 16) {
      IconTile(systemName: "text.badge.plus", size: 48)
      VStack(spacing: 6) {
        Text(L("wordLists.empty.packTitle")).font(.system(size: 16, weight: .bold))
        Text(L("wordLists.empty.packDescription")).font(.system(size: 14)).foregroundStyle(Palette.mutedForeground)
          .multilineTextAlignment(.center).frame(maxWidth: 440)
      }
      HStack(spacing: 8) {
        Button { app.navigate(.catalog) } label: { Label(L("wordLists.empty.catalogLink"), systemImage: "books.vertical") }
          .buttonStyle(.typle(.primary))
        Button { app.navigate(.createList) } label: { Label(L("wordLists.manager.createList"), systemImage: "plus") }
          .buttonStyle(.typle(.outline))
        Button { importing = true } label: { Label(L("wordLists.manager.importFile"), systemImage: "square.and.arrow.down") }
          .buttonStyle(.typle(.outline))
          .disabled(saving)
      }
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 56)
    .padding(.horizontal, 24)
    .overlay(RoundedRectangle(cornerRadius: Radius.xl).strokeBorder(Palette.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
  }

  private var noMatch: some View {
    VStack(spacing: 12) {
      Text(query.trimmed.isEmpty ? L("wordLists.filter.noMatch") : L("wordLists.manager.noMatch", query.trimmed))
        .font(.system(size: 14)).foregroundStyle(Palette.mutedForeground).multilineTextAlignment(.center)
      Button(filter.isFiltered ? L("wordLists.filter.clearAll") : L("wordLists.manager.clearSearch")) {
        query = ""
        filter = ListFilter()
      }
      .buttonStyle(.typle(.outline))
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 40)
    .overlay(RoundedRectangle(cornerRadius: Radius.xl).strokeBorder(Palette.border, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
  }

  // MARK: Rows

  private func packRow(_ item: PackOverview, open: Bool, full: Bool) -> some View {
    let followed = item.pack.isFollowed
    let rows = visibleListRows(item, query)
    return PackRowView(item: item, now: now, open: open, highlight: pointedPack == item.pack.id, disabled: saving, followed: followed,
                       onToggle: { toggle(item.pack.id, open: open) },
                       onEditPack: { app.navigate(.editPack(item.pack.id)) },
                       onAddList: full ? nil : { app.navigate(.newList(pack: item.pack.id)) },
                       onCopy: app.ownListCount + item.lists.count > maxLists ? nil : { copyPack(item) },
                       export: packExport(item),
                       onDelete: { followed ? (unfollowing = item.pack) : (deletingPack = item) }) {
      ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
        if index > 0 { Hairline() }
        ListRowView(item: row, now: now, highlight: pointedList == row.list.id, disabled: saving, canCopy: !full, readOnly: followed,
                    onEdit: { app.navigate(.editList(row.list.id)) },
                    onCopy: { copyList(row.list) },
                    onDelete: { deletingList = row })
        .id("list-\(row.list.id)")
      }
    }
    .id("pack-\(item.pack.id)")
  }

  private func toggle(_ id: String, open: Bool) {
    if open { app.openPacks.remove(id) } else { app.openPacks.insert(id) }
  }

  private func packExport(_ item: PackOverview) -> PackExport? {
    (try? encodePackFile(app.library, packId: item.pack.id)).map { PackExport(name: item.pack.name, text: $0) }
  }

  private func deleteListSheet(_ item: ListOverview) -> some View {
    let lonePack = loneListPack(app.library, item.list.packId)
    let description = [item.practiceCount > 0 ? L("wordLists.delete.withRecords") : L("wordLists.delete.listOnly"),
                       lonePack.map { L("wordLists.delete.lastInPack", $0.name) }].compactMap { $0 }.joined(separator: " ")
    return DeleteConfirmSheet(title: L("wordLists.delete.title", item.list.name), description: description) {
      await change(L("wordLists.page.deleted", item.list.name)) { try await app.deleteList(id: item.list.id) }
    } details: {
      DeleteListDetails(item: item, now: now)
    }
  }

  // MARK: Pointing at a row

  /// Opens the pack the route names, or the pack of the list it names, scrolls to the row and makes it green for 2.4 s.
  private func point(_ proxy: ScrollViewProxy) async {
    let listPack = highlightList.flatMap { id in app.library.lists.first { $0.id == id }?.packId }
    guard let packId = highlightPack ?? listPack else { return }
    app.openPacks.insert(packId)
    if let listPack { app.openPacks.insert(listPack) }
    pointedPack = highlightList == nil ? packId : nil
    pointedList = highlightList
    try? await Task.sleep(for: .milliseconds(80))
    withAnimation { proxy.scrollTo(highlightList.map { "list-\($0)" } ?? "pack-\(packId)", anchor: .center) }
    try? await Task.sleep(for: .milliseconds(2400))
    pointedPack = nil
    pointedList = nil
  }

  /// Points at a row this page just made or copied: the search and filters are cleared so that it is in view.
  private func show(pack: String? = nil, list: String? = nil) {
    query = ""
    filter = ListFilter()
    app.navigate(.packs(pack: pack, list: list))
  }

  // MARK: Actions

  /// Saves a change and says what it did; returns why it failed, for a sheet to show.
  @discardableResult
  private func change(_ done: String, _ action: () async throws -> Void) async -> String? {
    saving = true
    defer { saving = false }
    do {
      try await action()
      error = nil
      app.notify(done)
      return nil
    } catch {
      return errorText(error)
    }
  }

  private func copyPack(_ item: PackOverview) {
    Task {
      saving = true
      defer { saving = false }
      do {
        let pack = try await app.copyPack(id: item.pack.id)
        error = nil
        app.notify(L("wordLists.page.created", pack.name))
        show(pack: pack.id)
      } catch {
        self.error = errorText(error)
      }
    }
  }

  private func copyList(_ list: WordList) {
    Task {
      saving = true
      defer { saving = false }
      do {
        let copy = try await app.duplicateList(id: list.id)
        error = nil
        app.notify(L("wordLists.page.created", copy.name))
        show(list: copy.id)
      } catch {
        self.error = errorText(error)
      }
    }
  }

  /// A file that cannot be read, is too large or breaks a rule is refused here, and nothing is saved.
  private func importFile(_ result: Result<URL, Error>) {
    error = nil
    Task {
      saving = true
      defer { saving = false }
      do {
        let file = try readPackFile(try result.get())
        let pack = try await app.importPack(file)
        app.notify(L("wordLists.page.created", pack.name))
        show(pack: pack.id)
      } catch let failure as TypleError {
        error = errorText(failure)
      } catch {
        self.error = L("wordLists.import.readFailed")
      }
    }
  }
}

/// What a list to delete holds, and its CSV to keep the words (DeleteListDialog's DeleteDetails).
private struct DeleteListDetails: View {
  var item: ListOverview
  var now: Date

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      VStack(alignment: .leading, spacing: 4) {
        Text(item.list.name).font(.system(size: 14, weight: .medium))
        Text("\(L("wordLists.delete.wordCount", item.list.words.count)) · " + (item.lastPracticed.map {
          L("wordLists.delete.records", item.practiceCount, Format.day(Date(timeIntervalSince1970: $0 / 1000), now: now))
        } ?? L("wordLists.delete.noRecords")))
        .font(.system(size: 13)).monospacedDigit().foregroundStyle(Palette.mutedForeground)
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 12)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Palette.muted.opacity(0.4), in: RoundedRectangle(cornerRadius: Radius.lg))
      .outlined(radius: Radius.lg)
      HStack(spacing: 12) {
        Text(L("wordLists.delete.exportHint")).font(.system(size: 13)).foregroundStyle(Palette.mutedForeground)
          .frame(maxWidth: .infinity, alignment: .leading)
        CsvExportButton(list: item.list, title: L("wordLists.delete.export"))
          .buttonStyle(.typle(.outline, size: .lg))
      }
    }
  }
}

/// Asks before a followed pack is unfollowed, which deletes it with its records (UnfollowDialog).
struct UnfollowSheet: View {
  @Environment(AppModel.self) private var app
  var pack: WordPack
  var onUnfollowed: () -> Void = {}

  var body: some View {
    DeleteConfirmSheet(title: L("wordLists.follow.title", pack.name), description: L("wordLists.follow.description", pack.name),
                       confirmLabel: L("wordLists.follow.confirm"), busyLabel: L("wordLists.follow.confirming")) {
      do {
        try await app.deletePack(id: pack.id)
        app.notify(L("wordLists.follow.done", pack.name))
        onUnfollowed()
        return nil
      } catch {
        return errorText(error)
      }
    }
  }
}

/// Saves a list's words as CSV: the share sheet on the iPad, a save panel on the Mac (as the web app downloads it).
struct CsvExportButton: View {
  var list: WordList
  var title: String

  var body: some View {
    #if os(macOS)
    Button { CsvExport(list: list).save() } label: { Label(title, systemImage: "square.and.arrow.down") }
    #else
    ShareLink(item: CsvExport(list: list), preview: SharePreview(list.name)) { Label(title, systemImage: "square.and.arrow.up") }
    #endif
  }
}

/// Saves a pack file the same way.
struct PackExportButton: View {
  var export: PackExport
  var title: String

  var body: some View {
    #if os(macOS)
    Button { export.save() } label: { Label(title, systemImage: "square.and.arrow.down") }
    #else
    ShareLink(item: export, preview: SharePreview(export.name)) { Label(title, systemImage: "square.and.arrow.up") }
    #endif
  }
}
