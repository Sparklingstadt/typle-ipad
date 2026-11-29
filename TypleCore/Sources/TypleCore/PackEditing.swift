import Foundation

// Changes to packs and the lists in them (src/lib/packEditing.ts in typle-r). Every change ends in `settle`: the result
// is repaired, then refused if it is still not a library that can be saved. A followed official pack is the catalog's
// to change: edits to it, or to a list in it, are refused (packFollowed).

/// The pack with the given id when it holds exactly one list: moving or deleting that list deletes the pack.
public func loneListPack(_ library: Library, _ packId: String?) -> WordPack? {
  guard let packId, library.lists.filter({ $0.packId == packId }).count == 1 else { return nil }
  return library.packs.first { $0.id == packId }
}

/// The library with the lists in the saved shape: the screens' lists carry their pack's labels, which are not saved.
public func storedLibrary(_ library: Library) -> Library {
  Library(packs: library.packs, lists: library.lists.map(withoutLabels))
}

/// The fields of a pack a screen edits.
public struct PackInput: Equatable, Sendable {
  public var name: String
  public var description: String?
  public var category: String?
  public var tags: [String]?

  public init(name: String, description: String? = nil, category: String? = nil, tags: [String]? = nil) {
    self.name = name
    self.description = description
    self.category = category
    self.tags = tags
  }
}

public func packFieldsOf(_ pack: WordPack?) -> PackInput {
  PackInput(name: pack?.name ?? "", description: pack?.description ?? "", category: pack?.category ?? "", tags: pack?.tags ?? [])
}

/// Another screen may add or delete a list of the pack while it is edited: the order keeps the ids that still exist, then
/// the new lists.
public func reconcileOrder(_ order: [String], _ lists: [WordList]) -> [String] {
  let ids = Set(lists.map(\.id))
  let kept = order.filter { ids.contains($0) }
  return kept + lists.map(\.id).filter { !kept.contains($0) }
}

/// The lists matching `query` by their own name or their pack's name, without case. A list's pack is named in `inPack`
/// when the pack holds other lists of `lists` too, since choosing the list takes it out of that pack.
public func packListChoices(_ lists: [WordList], _ packs: [WordPack], query: String) -> [(list: WordList, inPack: String?)] {
  let packName = Dictionary(packs.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
  var sizes: [String: Int] = [:]
  for list in lists { sizes[list.packId ?? "", default: 0] += 1 }
  let needle = query.trimmed.lowercased()
  return lists.filter { list in
    needle.isEmpty || list.name.lowercased().contains(needle) || (packName[list.packId ?? ""]?.lowercased().contains(needle) ?? false)
  }.map { list in (list, (sizes[list.packId ?? ""] ?? 0) >= 2 ? packName[list.packId ?? ""] : nil) }
}

/// A pack as saved from the fields of a screen: trimmed, and without a description or labels when they are empty.
private func packFields(_ library: Library, _ fields: PackInput, selfId: String? = nil) throws -> PackInput {
  let name = fields.name.trimmed
  if name.isEmpty { throw TypleError("packNameRequired") }
  if library.packs.contains(where: { $0.id != selfId && nameKey($0.name) == nameKey(name) }) { throw TypleError("packNameDuplicate") }
  let description = fields.description?.trimmed
  let labels = normalizeLabels(category: fields.category, tags: fields.tags)
  return PackInput(name: name, description: description?.isEmpty == false ? description : nil, category: labels.category, tags: labels.tags)
}

/// Levels as normalizeGroup keeps them: trimmed, without empty ones, and nil when none is left. More than a file of an
/// older app could hold, or one longer than maxLevel, is refused.
public func trimLevels(_ levels: [String]?) throws -> [String]? {
  let kept = (levels ?? []).map(\.trimmed).filter { !$0.isEmpty }
  if kept.count > maxSavedLevels || kept.contains(where: { $0.jsLength > maxLevel }) { throw TypleError("invalidWorkspace") }
  return kept.isEmpty ? nil : kept
}

/// Levels as a save keeps them (trimLevels): one at most (tooManyLevels).
public func tidyLevels(_ levels: [String]?) throws -> [String]? {
  if (levels ?? []).filter({ !$0.trimmed.isEmpty }).count > maxLevels { throw TypleError("tooManyLevels") }
  return try trimLevels(levels)
}

@discardableResult
private func requirePack(_ library: Library, _ packId: String) throws -> WordPack {
  guard let pack = library.packs.first(where: { $0.id == packId }) else { throw TypleError("packDeleted") }
  return pack
}

private func refuseFollowed(_ library: Library, _ packId: String?) throws {
  guard let packId else { return }
  if library.packs.first(where: { $0.id == packId })?.isFollowed == true { throw TypleError("packFollowed") }
}

/// Every change ends here: the result is repaired, then refused if it is still not a library that can be saved.
public func settle(_ library: Library) throws -> Library {
  let result = repairLibrary(library)
  try validateLibrary(result)
  return result
}

/// Makes a pack of lists already saved, which move into it in the order given (the pack is added last). A pack the lists
/// leave keeps its other lists; one left with none is dropped.
public func createPackFromLists(_ library: Library, _ fields: PackInput, listIds: [String], packId: String, now: Date = Date()) throws -> Library {
  let saved = try packFields(library, fields)
  var ids: [String] = []
  for id in listIds where !ids.contains(id) { ids.append(id) }
  if ids.isEmpty { throw TypleError("packListsRequired") }
  let moved = try ids.map { id -> WordList in
    guard let list = library.lists.first(where: { $0.id == id }) else { throw TypleError("listDeleted") }
    try refuseFollowed(library, list.packId)
    return list
  }
  for (index, list) in moved.enumerated() {
    let before = Array(moved.prefix(index))
    try validateList(list, others: before)
    if before.contains(where: { pathsOverlap(levelPath($0), levelPath(list)) }) { throw TypleError("levelsConflict") }
  }
  let pack = WordPack(id: packId, name: saved.name, createdAt: isoString(now), description: saved.description, category: saved.category,
                      tags: saved.tags)
  return try settle(Library(packs: library.packs + [pack],
                            lists: library.lists.filter { !ids.contains($0.id) } + moved.map { list in var list = list; list.packId = packId; return list }))
}

public func updatePack(_ library: Library, packId: String, _ fields: PackInput) throws -> Library {
  try requirePack(library, packId)
  try refuseFollowed(library, packId)
  let saved = try packFields(library, fields, selfId: packId)
  var next = library
  next.packs = library.packs.map { pack in
    guard pack.id == packId else { return pack }
    var pack = pack
    pack.name = saved.name
    pack.description = saved.description
    pack.category = saved.category
    pack.tags = saved.tags
    return pack
  }
  return try settle(next)
}

/// `listIds` is the pack's lists in the new order. It may be stale: ids the pack does not hold are dropped, and lists of
/// the pack not given keep their saved order after the given ones.
public func reorderPackLists(_ library: Library, packId: String, _ listIds: [String]) throws -> Library {
  try requirePack(library, packId)
  try refuseFollowed(library, packId)
  let mine = library.lists.filter { $0.packId == packId }
  let byId = Dictionary(mine.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
  var given: [String] = []
  for id in listIds where byId[id] != nil && !given.contains(id) { given.append(id) }
  let order = given + mine.map(\.id).filter { !given.contains($0) }
  var next = 0
  var result = library
  result.lists = library.lists.map { list in
    guard list.packId == packId else { return list }
    defer { next += 1 }
    return byId[order[next]]!
  }
  return try settle(result)
}

/// Deletes a pack with its lists and their records; a followed pack is unfollowed this way.
public func deletePack(_ library: Library, packId: String) throws -> Library {
  try requirePack(library, packId)
  return try settle(Library(packs: library.packs.filter { $0.id != packId }, lists: library.lists.filter { $0.packId != packId }))
}

/// Creates or edits a list in a pack; with no pack (`packId` nil) the list gets a pack of its own, named after it. The
/// list's records and weak review stay as saved; moving puts it right after the last list of the pack it joins.
public func saveListInPack(_ library: Library, _ list: WordList, packId: String?, editing: Bool) throws -> Library {
  if let packId { try requirePack(library, packId) }
  let existing = library.lists.first { $0.id == list.id }
  if editing && existing == nil { throw TypleError("listDeleted") }
  try refuseFollowed(library, packId)
  if editing { try refuseFollowed(library, existing!.packId) }
  if !editing && ownListCount(library) >= maxLists { throw TypleError("listLimit", ["max": String(maxLists)]) }
  let target = packId ?? newPackId(library, listId: list.id)
  var check = list
  check.records = []
  try validateList(check, others: packId == nil ? [] : library.lists.filter { $0.packId == packId && $0.id != list.id })
  var saved = editing ? existing! : WordList(id: list.id, name: list.name, words: [], createdAt: list.createdAt)
  saved.name = list.name.trimmed
  saved.words = list.words
  saved.writing = list.writing
  saved.levels = try tidyLevels(list.levels)
  saved.createdAt = existing?.createdAt ?? list.createdAt
  saved.packId = target
  saved = withoutLabels(saved)
  let packs = packId == nil ? library.packs + [WordPack(id: target, name: saved.name, createdAt: saved.createdAt)] : library.packs
  let others = library.lists.filter { $0.id != list.id }
  if packId != nil && others.contains(where: { $0.packId == target && pathsOverlap(levelPath($0), levelPath(saved)) }) {
    throw TypleError("levelsConflict")
  }
  if !editing { return try settle(Library(packs: packs, lists: others + [saved])) }
  if existing!.packId == target {
    return try settle(Library(packs: packs, lists: library.lists.map { $0.id == list.id ? saved : $0 }))
  }
  let end = others.lastIndex { $0.packId == target }.map { $0 + 1 } ?? 0
  return try settle(Library(packs: packs, lists: Array(others[..<end]) + [saved] + Array(others[end...])))
}

private func newPackId(_ library: Library, listId: String) -> String {
  let taken = Set(library.packs.map(\.id))
  var id = "pack-\(listId)"
  var n = 2
  while taken.contains(id) {
    id = "pack-\(listId)-\(n)"
    n += 1
  }
  return id
}
