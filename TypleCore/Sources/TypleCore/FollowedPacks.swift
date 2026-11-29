import Foundation

// The official packs a library follows (src/lib/followedPacks.ts in typle-r). A followed pack is kept equal to its
// official pack: its lists are saved without their words, which the catalog puts back when the library is read.

public func isFollowed(_ pack: WordPack) -> Bool { pack.isFollowed }

/// The packs a list can be put in: those that are not followed.
public func ownPacks(_ packs: [WordPack]) -> [WordPack] { packs.filter { !$0.isFollowed } }

/// The lists as they are saved: those of a followed pack without their words, which `followOfficial` puts back.
public func withoutFollowedWords(_ library: Library) -> Library {
  let followed = Set(library.packs.filter(\.isFollowed).map(\.id))
  var result = library
  result.lists = library.lists.map { list in
    guard let packId = list.packId, followed.contains(packId), list.origin != nil else { return list }
    var list = list
    list.words = []
    return list
  }
  return result
}

/// Brings a library read from the saved data in line with the catalog, in two steps; applying it again changes nothing.
/// 1. Copies from before v0.98.0 are removed with their lists and records: a pack with an origin that is not followed,
///    and a pack without an origin whose id is a catalog id.
/// 2. Each followed pack is made equal to its official pack (removed when the catalog has none), keeping its id, name,
///    createdAt and the records of the lists it keeps. Its lists take the place of its first list.
public func followOfficial(_ library: Library, official: [OfficialPack] = officialPacks()) -> Library {
  let catalog = Dictionary(official.map { ($0.catalogId, $0) }, uniquingKeysWith: { first, _ in first })
  let kept = library.packs.filter { pack in
    if let origin = pack.origin { return origin.followed && catalog[origin.catalogId] != nil }
    return catalog[pack.id] == nil
  }
  var packs: [WordPack] = []
  var synced: [String: [WordList]] = [:]
  for pack in kept {
    guard pack.isFollowed, let entry = catalog[pack.origin!.catalogId] else {
      packs.append(pack)
      continue
    }
    var pack = pack
    pack.description = entry.pack.description?.isEmpty == false ? entry.pack.description : nil
    pack.category = entry.pack.category?.isEmpty == false ? entry.pack.category : nil
    pack.tags = entry.pack.tags?.isEmpty == false ? entry.pack.tags : nil
    packs.append(pack)
    let mine = library.lists.filter { $0.packId == pack.id }
    synced[pack.id] = entry.lists.map { item in
      var list = mine.first { $0.origin?.listId == item.id } ??
        WordList(id: "\(pack.id):\(item.id)", name: item.name, words: [], createdAt: item.createdAt, packId: pack.id,
                 origin: ListOrigin(listId: item.id))
      list.name = item.name
      list.levels = (item.levels ?? []).isEmpty ? nil : item.levels
      list.writing = item.writing
      list.words = item.words
      return list
    }
  }
  let byId = Dictionary(packs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
  var placed = Set<String>()
  let lists = library.lists.flatMap { list -> [WordList] in
    guard let packId = list.packId, byId[packId] != nil else { return [] }
    guard let items = synced[packId] else { return [list] }
    if placed.contains(packId) { return [] }
    placed.insert(packId)
    return items
  }
  return Library(packs: packs, lists: lists)
}

/// The official pack as a pack file, as followPack adds it.
func packFile(of entry: OfficialPack) -> PackFile {
  PackFile(pack: PackFile.Pack(name: entry.pack.name, description: entry.pack.description?.isEmpty == false ? entry.pack.description : nil,
                               category: entry.pack.category?.isEmpty == false ? entry.pack.category : nil,
                               tags: entry.pack.tags?.isEmpty == false ? entry.pack.tags : nil),
           lists: entry.lists.map { PackFile.List(name: $0.name, levels: ($0.levels ?? []).isEmpty ? nil : $0.levels, writing: $0.writing, words: $0.words) })
}

/// Follows an official pack: it is added at the end as a followed pack (named （2）, （3）… when its name is taken), with
/// its lists in the official order, and the library is then made to follow the catalog. The list ids are
/// `<pack id>:<official list id>`, as the web app makes them.
public func followPack(_ library: Library, official: [OfficialPack] = officialPacks(), catalogId: String, ids: NewPackIds,
                       now: Date = Date()) throws -> Library {
  guard let entry = official.first(where: { $0.catalogId == catalogId }) else { throw TypleError("packDeleted") }
  let added = try addPackFile(library, packFile(of: entry), ids: ids, now: now,
                              origin: PackOrigin(catalogId: entry.catalogId, version: entry.version, followed: true))
  // The new lists come last, in the order of the file, each tied to its official list.
  let first = added.lists.count - entry.lists.count
  var tied = added
  tied.lists = added.lists.enumerated().map { n, list in
    guard n >= first else { return list }
    var list = list
    list.origin = ListOrigin(listId: entry.lists[n - first].id)
    return list
  }
  return followOfficial(tied, official: official)
}

/// The ids of a followed pack: a new pack id, and `<pack id>:<official list id>` for its lists, the ids followOfficial
/// gives the lists the catalog adds later.
public func followIds(_ entry: OfficialPack, packId: String = randomId()) -> NewPackIds {
  NewPackIds(pack: packId, lists: entry.lists.map { "\(packId):\($0.id)" })
}

/// Follows an official pack with a new pack id (followIds).
public func followPack(_ library: Library, official: [OfficialPack] = officialPacks(), catalogId: String, now: Date = Date(),
                       newId: () -> String = randomId) throws -> Library {
  guard let entry = official.first(where: { $0.catalogId == catalogId }) else { throw TypleError("packDeleted") }
  return try followPack(library, official: official, catalogId: catalogId, ids: followIds(entry, packId: newId()), now: now)
}
