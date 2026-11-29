import Foundation

/// What a device that has saved nothing starts with: the starter packs (starterPacks) followed, until the first save
/// keeps them. Following every official pack would not change the size of a save (their words are not saved), but the
/// tour (Welcome.swift) offers the packs a person chooses instead.
public func startingLibrary(official: [OfficialPack] = officialPacks(), now: Date = Date(), newId: () -> String = randomId) -> Library {
  var library = Library.empty
  for entry in starterPacks(official: official) {
    // The starter packs fit in an empty library, so following them cannot fail.
    if let next = try? followPack(library, official: official, catalogId: entry.catalogId, now: now, newId: newId) { library = next }
  }
  return library
}

/// The local workspace file, in the shape of the web app's browser storage (`typle-r:guest-workspace:v1`, see
/// src/lib/storage/guest.ts): `{version: 1, accountId, revision, lists, packs, devices, interests}`. The lists of followed
/// packs are saved without their words, which the catalog puts back when the file is read.
public struct WorkspaceFile: Equatable, Sendable {
  public var accountId: String
  public var revision: Int
  public var document: WorkspaceDocument

  public init(accountId: String, revision: Int, document: WorkspaceDocument) {
    self.accountId = accountId
    self.revision = revision
    self.document = document
  }

  public var lists: [WordList] { document.lists }
  public var packs: [WordPack] { document.packs }
  public var devices: [PracticeDevice] { document.devices }
  public var interests: [String] { document.interests }
}

/// A saved workspace may hold up to 1 MiB of lists and packs, like an account.
public let maxWorkspaceBytes = 1024 * 1024

private struct WorkspaceBody: Codable {
  var version: Int
  var accountId: String
  var revision: Int
  var lists: [WordList]
  /// Nil in a file saved before packs (v0.67.0 and before), which migrateLists converts.
  var packs: [WordPack]?
  var devices: [PracticeDevice]
  /// Nil when none were saved: the default, every interest.
  var interests: [String]?
}

private struct LibraryBody: Encodable {
  var lists: [WordList]
  var packs: [WordPack]
}

/// Reads the workspace file. A file saved before packs is converted (migrateLists); followed packs are brought in line
/// with the catalog (followOfficial), which puts back the words of their lists.
public func decodeWorkspaceFile(_ data: Data, accountId: String, official: [OfficialPack] = officialPacks(), now: Date = Date(),
                                newId: () -> String = randomId) throws -> WorkspaceFile {
  let body: WorkspaceBody
  do { body = try JSONDecoder().decode(WorkspaceBody.self, from: data) } catch { throw TypleError("savedDataUnreadable") }
  guard body.version == 1, body.accountId == accountId, body.revision >= 0 else { throw TypleError("savedDataUnreadable") }
  let devices = try decodeDevices(body.devices)
  let interests = try decodeInterests(body.interests)
  let library: Library
  if let packs = body.packs {
    library = followOfficial(normalizeLibrary(lists: body.lists, packs: packs), official: official)
  } else {
    library = migrateLists(body.lists, official: official, now: now, newId: newId)
  }
  try validateLists(library.lists)
  return WorkspaceFile(accountId: accountId, revision: body.revision,
                       document: WorkspaceDocument(library: library, devices: devices, interests: interests))
}

public func encodeWorkspaceFile(_ file: WorkspaceFile) throws -> Data {
  try validateLists(file.lists)
  try validateLibrary(file.document.library)
  _ = try decodeDevices(file.devices)
  let saved = withoutFollowedWords(file.document.library)
  let encoder = JSONEncoder()
  encoder.outputFormatting = [.withoutEscapingSlashes]
  if try encoder.encode(LibraryBody(lists: saved.lists, packs: saved.packs)).count > maxWorkspaceBytes { throw TypleError("guestQuotaExceeded") }
  return try encoder.encode(WorkspaceBody(version: 1, accountId: file.accountId, revision: file.revision, lists: saved.lists, packs: saved.packs,
                                          devices: file.devices, interests: file.interests))
}

/// Converts the lists of a file saved before packs, when this device copied official lists into its own lists:
/// - The lists whose id is that of an official list, with the official list's name and words, become the lists of their
///   official pack, followed (one pack for each
///   official pack, where its first list was). Each keeps its records, weak review and createdAt under the id
///   `<pack id>:<official list id>`, as followPack makes it; the other lists of the pack come from the catalog, as
///   following a pack brings every list of it. Their words, names and levels are the catalog's.
/// - Every other list gets a pack of its own, named after it, with its category and tags (repairLibrary). So does a copy
///   of an official list whose name or words (display, input, annotation, input_type) were edited, which keeps its words;
///   the other lists of that official pack may still be followed, and repairLibrary tells apart the names of the packs.
/// Records, devices and settings are kept.
public func migrateLists(_ lists: [WordList], official: [OfficialPack] = officialPacks(), now: Date = Date(),
                         newId: () -> String = randomId) -> Library {
  var entryOf: [String: OfficialPack] = [:]
  var itemOf: [String: OfficialPack.List] = [:]
  for entry in official {
    for item in entry.lists where entryOf[item.id] == nil {
      entryOf[item.id] = entry
      itemOf[item.id] = item
    }
  }
  var packs: [WordPack] = []
  var followed: [String: String] = [:]
  // A pack of its own is never given the id of an official pack, which followOfficial would take for an old copy.
  var packIds = Set(official.map(\.catalogId))
  let created = isoString(now)
  let placed = lists.map { list -> WordList in
    var moved = withoutLabels(list)
    moved.origin = nil
    // A copy whose words or name were edited on this device would lose the edits if it followed the catalog: it stays a
    // list of its own, with its records.
    if let entry = entryOf[list.id], let item = itemOf[list.id], !isEditedCopy(list, of: item) {
      let packId: String
      if let id = followed[entry.catalogId] {
        packId = id
      } else {
        packId = newId()
        followed[entry.catalogId] = packId
        packIds.insert(packId)
        packs.append(WordPack(id: packId, name: entry.pack.name, createdAt: created, origin: PackOrigin(catalogId: entry.catalogId, version: entry.version)))
      }
      moved.id = "\(packId):\(list.id)"
      moved.packId = packId
      moved.origin = ListOrigin(listId: list.id)
      return moved
    }
    // A pack of its own, in the place of the list, with the labels the list had.
    var id = "pack-\(list.id)"
    var n = 2
    while packIds.contains(id) {
      id = "pack-\(list.id)-\(n)"
      n += 1
    }
    packIds.insert(id)
    let labels = labelsOf(category: list.category, tags: list.tags)
    packs.append(WordPack(id: id, name: list.name.trimmed, createdAt: list.createdAt, category: labels.category, tags: labels.tags))
    moved.packId = id
    return moved
  }
  return followOfficial(repairLibrary(Library(packs: packs, lists: placed)), official: official)
}

/// Whether a list saved before packs differs from the official list it was copied from, by its name or by the display,
/// input, annotation or input_type of a word.
func isEditedCopy(_ list: WordList, of item: OfficialPack.List) -> Bool {
  list.name != item.name || list.words != item.words
}
