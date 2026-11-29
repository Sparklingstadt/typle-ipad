import Foundation

// The changes the app's current screens make to a library, on the lists they see (viewLists): each is put back into
// packs (applyListChange) and settled. The pack screens of the web app use packEditing.ts (PackEditing.swift) instead.

private func refuseFollowedList(_ library: Library, _ list: WordList?) throws {
  guard let packId = list?.packId else { return }
  if library.packs.first(where: { $0.id == packId })?.isFollowed == true { throw TypleError("packFollowed") }
}

/// Saves a new or edited list as the list editor gives it, with its pack's labels: a new list gets a pack of its own,
/// named after it, and an edited list stays in its pack (whose name follows the list's when it holds only that list).
/// A list of a followed pack is refused (packFollowed).
public func saveViewList(_ library: Library, _ list: WordList, editing: Bool) throws -> Library {
  let existing = library.lists.first { $0.id == list.id }
  if editing && existing == nil { throw TypleError("listDeleted") }
  try refuseFollowedList(library, existing ?? list)
  guard existing != nil else {
    // A new list is checked only against the lists of the pack it is saved to; without one it starts its own pack, which
    // takes the labels it was given.
    var next = try saveListInPack(library, list, packId: list.packId, editing: false)
    if list.packId == nil, let packId = next.lists.first(where: { $0.id == list.id })?.packId,
       let index = next.packs.firstIndex(where: { $0.id == packId }) {
      let labels = labelsOf(category: list.category, tags: list.tags)
      next.packs[index].category = labels.category
      next.packs[index].tags = labels.tags
    }
    return try settle(next)
  }
  let lists = try saveList(viewLists(library), list, editing: editing)
  return try settle(applyListChange(library, lists))
}

/// Deletes a list with its records; a pack left without lists goes too. A list of a followed pack goes only with its
/// pack (deletePack), which unfollows it.
public func deleteListInLibrary(_ library: Library, id: String) throws -> Library {
  guard let list = library.lists.first(where: { $0.id == id }) else { return library }
  try refuseFollowedList(library, list)
  return try settle(Library(packs: library.packs, lists: library.lists.filter { $0.id != id }))
}

/// Copies a list into its own pack, at the end of it (duplicateList); the copy is returned as the screens see it.
public func duplicateListInLibrary(_ library: Library, id: String, copyId: String, suffix: (Int) -> String, now: Date = Date()) throws -> (library: Library, copy: WordList) {
  let views = viewLists(library)
  if let source = library.lists.first(where: { $0.id == id }) { try refuseFollowedList(library, source) }
  let result = try duplicateList(views, id: id, copyId: copyId, suffix: suffix, now: now)
  let next = try settle(applyListChange(library, result.lists))
  return (next, viewLists(next).first { $0.id == copyId } ?? result.copy)
}

/// Adds a finished run to a list's records.
public func addRecord(_ library: Library, listId: String, record: StoredRecord) throws -> Library {
  var next = library
  next.lists = try addRecord(library.lists, listId: listId, record: record)
  return next
}
