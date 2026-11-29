import Foundation

// What the catalog's screens do with the official packs (src/lib/catalogChoices.ts in typle-r).

/// An official pack with whether the library follows it.
public struct CatalogEntry: Sendable {
  public var entry: OfficialPack
  public var followed: Bool
}

/// Each entry of a catalog with `followed`: whether the library has a followed pack from it.
public func catalogEntries(_ library: Library, official: [OfficialPack] = officialPacks()) -> [CatalogEntry] {
  official.map { entry in
    CatalogEntry(entry: entry, followed: library.packs.contains { $0.isFollowed && $0.origin?.catalogId == entry.catalogId })
  }
}

/// A switch of the interests screen: whether the library is to follow that official pack.
public struct CatalogChoice: Equatable, Sendable {
  public var catalogId: String
  public var follow: Bool

  public init(catalogId: String, follow: Bool) {
    self.catalogId = catalogId
    self.follow = follow
  }
}

/// Makes the library follow exactly the chosen official packs among the choices: a pack switched on that is not followed
/// is followed (at the end, in the order of the choices), and a followed pack switched off is unfollowed, which deletes
/// it with its lists and records. `ids` gives the ids of a pack to follow.
public func applyCatalogChoices(_ library: Library, official: [OfficialPack] = officialPacks(), _ choices: [CatalogChoice],
                                ids: (OfficialPack) -> NewPackIds = { followIds($0) }, now: Date = Date()) throws -> Library {
  var next = library
  for choice in choices {
    let followed = next.packs.first { $0.isFollowed && $0.origin?.catalogId == choice.catalogId }
    if choice.follow && followed == nil {
      let entry = official.first { $0.catalogId == choice.catalogId }
      next = try followPack(next, official: official, catalogId: choice.catalogId, ids: entry.map(ids) ?? NewPackIds(pack: "", lists: []), now: now)
    } else if !choice.follow, let followed {
      next = try deletePack(next, packId: followed.id)
    }
  }
  return next
}
