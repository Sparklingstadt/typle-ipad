import Foundation

// The records of the lists of each pack, for the best records and practice history screens (src/lib/packRecords.ts).

public struct PackRanking: Identifiable, Sendable {
  public var pack: WordPack
  /// The rankings of the lists in the pack, in saved order.
  public var items: [ListRanking]
  public var practiceCount: Int
  /// Lists with at least one record.
  public var practicedListCount: Int
  public var lastPracticed: Date?
  /// Lists whose best set is recent (`improved`).
  public var improvedCount: Int
  public var id: String { pack.id }
}

/// `rankings` has one entry per list, already limited to the chosen device. Packs keep their saved order; packs without
/// lists are left out.
public func packRankings(_ packs: [WordPack], _ rankings: [ListRanking]) -> [PackRanking] {
  packs.compactMap { pack in
    let items = rankings.filter { $0.list.packId == pack.id }
    if items.isEmpty { return nil }
    return PackRanking(pack: pack, items: items,
                       practiceCount: items.reduce(0) { $0 + $1.records.count },
                       practicedListCount: items.filter { !$0.records.isEmpty }.count,
                       lastPracticed: items.compactMap(\.lastPracticed).max(),
                       improvedCount: items.filter(\.improved).count)
  }
}

/// recent: latest practice first (never practised last); name: pack name; count: most runs first, then recent. Ties keep
/// the saved order.
public func sortPackRankings(_ items: [PackRanking], sort: ListSort, locale: Locale = .current) -> [PackRanking] {
  let recent = { (a: PackRanking, b: PackRanking) in
    (a.lastPracticed?.timeIntervalSince1970 ?? 0) > (b.lastPracticed?.timeIntervalSince1970 ?? 0)
  }
  return items.stableSorted { a, b in
    switch sort {
    case .name: return a.pack.name.compare(b.pack.name, options: [], range: nil, locale: locale) == .orderedAscending
    case .count: return a.practiceCount != b.practiceCount ? a.practiceCount > b.practiceCount : recent(a, b)
    case .recent: return recent(a, b)
    }
  }
}

/// Matches the pack name, a list name or the level name shown on the grouped rows, ignoring case. Returns the rankings
/// that match; a pack name matches every list, and so does an empty query.
public func matchingRankings(_ item: PackRanking, _ query: String) -> [ListRanking] {
  let needle = query.trimmed.lowercased()
  let has = { (name: String) in name.lowercased().contains(needle) }
  if needle.isEmpty || has(item.pack.name) { return item.items }
  return item.items.filter { has($0.list.name) || has(levelName($0.list)) }
}

/// The list open beside the lists on a wide screen before one is chosen: the most recently practised one of the first
/// pack with a ranked record, or the first list shown (RankingsView).
public func defaultRanking(_ packs: [PackRanking]) -> ListRanking? {
  guard let first = packs.first(where: { $0.items.contains { !$0.ranked.isEmpty } }) ?? packs.first else { return nil }
  return first.items.filter { !$0.ranked.isEmpty }
    .stableSorted { ($0.lastPracticed ?? .distantPast) > ($1.lastPracticed ?? .distantPast) }.first ?? first.items.first
}

/// The choices of the pack filter on the practice history: packs with records only, in saved order, counting their
/// records. `selected` stays even without records, like the chosen list does.
public func packRecordOptions(_ packs: [WordPack], _ lists: [WordList], selected: String? = nil) -> [(pack: WordPack, count: Int)] {
  packs.compactMap { pack in
    let count = lists.filter { $0.packId == pack.id }.reduce(0) { $0 + $1.records.count }
    return count > 0 || pack.id == selected ? (pack, count) : nil
  }
}

/// The name of a list among the lists of its pack: its level, or its name without one (levelName).
public func levelName(_ list: WordList) -> String {
  let levels = list.levels ?? []
  return levels.isEmpty ? list.name : levels.joined(separator: "・")
}
