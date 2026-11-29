import Foundation

// Packs as the lists and practice screens show them (src/lib/packOverview.ts, packPractice.ts and practiceView.ts in
// typle-r): with their lists, counts and last practice, found by a search and sorted.

public struct PackOverview: Identifiable, Sendable {
  public var pack: WordPack
  /// The lists inside, in the shape screens use (viewLists), in saved order.
  public var lists: [ListOverview]
  /// Place in the library's packs (saved order).
  public var position: Int
  public var wordCount: Int
  public var practiceCount: Int
  public var practicedListCount: Int
  /// Milliseconds since 1970.
  public var lastPracticed: Double?
  public var id: String { pack.id }
}

public func packOverviews(_ library: Library) -> [PackOverview] {
  let overviews = listOverviews(viewLists(library))
  return library.packs.enumerated().map { position, pack in
    let lists = overviews.filter { $0.list.packId == pack.id }
    return PackOverview(pack: pack, lists: lists, position: position,
                        wordCount: lists.reduce(0) { $0 + $1.list.words.count },
                        practiceCount: lists.reduce(0) { $0 + $1.practiceCount },
                        practicedListCount: lists.filter { $0.practiceCount > 0 }.count,
                        lastPracticed: lists.compactMap(\.lastPracticed).max())
  }
}

/// Finds by the pack name, category and tags, and the names and words of the lists inside, without case.
public func matchesPackQuery(_ item: PackOverview, _ query: String) -> Bool {
  let needle = query.trimmed.lowercased()
  return needle.isEmpty || item.pack.name.lowercased().contains(needle) || item.lists.contains { matchesQuery($0.list, query) }
}

/// The lists inside that the list name or a word found, so the screen can open the pack to show them.
public func matchingListIds(_ item: PackOverview, _ query: String) -> [String] {
  let needle = query.trimmed.lowercased()
  if needle.isEmpty { return [] }
  return item.lists.filter { overview in
    overview.list.name.lowercased().contains(needle) ||
      overview.list.words.contains { $0.display.lowercased().contains(needle) || $0.input.lowercased().contains(needle) }
  }.map(\.list.id)
}

/// Newest first for `added`. Packs without a record come after the practised ones for `practiced`.
public func sortPacks(_ items: [PackOverview], order: ListOrder, locale: Locale = .current) -> [PackOverview] {
  items.stableSorted { a, b in
    switch order {
    case .name:
      let result = a.pack.name.compare(b.pack.name, options: [.numeric], range: nil, locale: locale)
      return result != .orderedSame ? result == .orderedAscending : b.position < a.position
    case .words:
      return a.wordCount != b.wordCount ? a.wordCount > b.wordCount : b.position < a.position
    case .practiced:
      let x = a.lastPracticed ?? -.infinity, y = b.lastPracticed ?? -.infinity
      return x != y ? x > y : b.position < a.position
    case .added:
      return b.position < a.position
    }
  }
}

/// The lists of a pack the screen shows for a search: those a search found by their name or words, or all of them when
/// it found the pack by its name or labels.
public func visibleListRows(_ item: PackOverview, _ query: String) -> [ListOverview] {
  let found = Set(matchingListIds(item, query))
  let needle = query.trimmed.lowercased()
  let byName = !needle.isEmpty && item.pack.name.lowercased().contains(needle)
  return !found.isEmpty && !byName ? item.lists.filter { found.contains($0.list.id) } : item.lists
}

/// Packs by most recent practice (newest first). Packs never practised come last, in saved order.
public func packsByRecentPractice(_ items: [PackOverview]) -> [PackOverview] {
  items.stableSorted { a, b in
    switch (a.lastPracticed, b.lastPracticed) {
    case let (x?, y?): return x != y ? x > y : a.position < b.position
    case (nil, nil): return a.position < b.position
    case (nil, _): return false
    case (_, nil): return true
    }
  }
}

/// What a pack offers to practise: lists with levels first, then lists without, each in saved order.
public func packChoices(_ item: PackOverview) -> [WordList] {
  let lists = item.lists.map(\.list)
  let hasLevels = { (list: WordList) in !(list.levels ?? []).isEmpty }
  return lists.filter(hasLevels) + lists.filter { !hasLevels($0) }
}

/// The packs of `category` (nil for every category) that `query` finds, in the order given.
public func matchingPacks(_ items: [PackOverview], category: String?, query: String) -> [PackOverview] {
  items.filter { matchesFilter(category: $0.pack.category, tags: $0.pack.tags, ListFilter(category: category)) && matchesPackQuery($0, query) }
}

/// A category or tag in use, with how many packs (or lists) have it.
public struct LabelCount: Equatable, Sendable {
  public var name: String
  public var count: Int

  public init(name: String, count: Int) {
    self.name = name
    self.count = count
  }
}

/// The categories and tags in use (listLabels in src/lib/listOverview.ts): each name once, ignoring case, as first
/// written, sorted by name with numbers in order; and how many have no category.
public struct Labels: Equatable, Sendable {
  public var categories: [LabelCount]
  public var tags: [LabelCount]
  public var uncategorized: Int
}

public func listLabels(_ items: [(category: String?, tags: [String]?)], locale: Locale = .current) -> Labels {
  func count(_ values: [String]) -> [LabelCount] {
    var found: [LabelCount] = []
    var index: [String: Int] = [:]
    for value in values {
      let name = value.trimmed
      if name.isEmpty { continue }
      let key = name.lowercased()
      if let at = index[key] { found[at].count += 1 } else {
        index[key] = found.count
        found.append(LabelCount(name: name, count: 1))
      }
    }
    return found.stableSorted { $0.name.compare($1.name, options: [.numeric], range: nil, locale: locale) == .orderedAscending }
  }
  return Labels(categories: count(items.map { $0.category ?? "" }), tags: count(items.flatMap { $0.tags ?? [] }),
                uncategorized: items.filter { ($0.category ?? "").trimmed.isEmpty }.count)
}

/// The labels of the packs, which the pack list filters by and the pack editor offers.
public func packLabels(_ packs: [WordPack], locale: Locale = .current) -> Labels {
  listLabels(packs.map { ($0.category, $0.tags) }, locale: locale)
}
