import Foundation

// Word packs (src/lib/wordPacks.ts in typle-r): every list belongs to one pack, and a pack holds one list or more.
// Lists are saved without their pack's labels (group, category, tags); viewLists puts them back for the screens.

public let maxPackName = 200
public let maxPackDescription = 500

/// Any JSON value, so that a pack is saved with every field it was read with, those Typle does not know included.
public enum JSONValue: Codable, Hashable, Sendable {
  case null
  case bool(Bool)
  case number(Double)
  case string(String)
  case array([JSONValue])
  case object([String: JSONValue])

  public init(from decoder: Decoder) throws {
    let container = try decoder.singleValueContainer()
    if container.decodeNil() { self = .null }
    else if let value = try? container.decode(Bool.self) { self = .bool(value) }
    else if let value = try? container.decode(Double.self) { self = .number(value) }
    else if let value = try? container.decode(String.self) { self = .string(value) }
    else if let value = try? container.decode([JSONValue].self) { self = .array(value) }
    else { self = .object(try container.decode([String: JSONValue].self)) }
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.singleValueContainer()
    switch self {
    case .null: try container.encodeNil()
    case .bool(let value): try container.encode(value)
    case .number(let value): try container.encode(value)
    case .string(let value): try container.encode(value)
    case .array(let value): try container.encode(value)
    case .object(let value): try container.encode(value)
    }
  }

  var string: String? {
    if case .string(let value) = self { return value }
    return nil
  }

  var object: [String: JSONValue]? {
    if case .object(let value) = self { return value }
    return nil
  }
}

/// The official pack a pack came from. Without `followed` it is a copy from before v0.98.0, which followOfficial removes.
public struct PackOrigin: Hashable, Sendable {
  public var catalogId: String
  public var version: Int
  public var followed: Bool

  public init(catalogId: String, version: Int, followed: Bool = true) {
    self.catalogId = catalogId
    self.version = version
    self.followed = followed
  }
}

/// A word pack as saved (WordPack). Fields Typle does not know are kept in `extra`, so that a save does not drop them.
public struct WordPack: Codable, Hashable, Identifiable, Sendable {
  public var id: String
  public var name: String
  public var description: String?
  public var category: String?
  public var tags: [String]?
  public var origin: PackOrigin?
  public var createdAt: String
  public var extra: [String: JSONValue]

  public init(id: String, name: String, createdAt: String, description: String? = nil, category: String? = nil, tags: [String]? = nil,
              origin: PackOrigin? = nil, extra: [String: JSONValue] = [:]) {
    self.id = id
    self.name = name
    self.description = description
    self.category = category
    self.tags = tags
    self.origin = origin
    self.createdAt = createdAt
    self.extra = extra
  }

  private static let known: Set<String> = ["id", "name", "description", "category", "tags", "origin", "createdAt"]

  /// decodePacks: description and tags saved as null, and origin.followed saved as null, are no fields; any other field
  /// of another type is refused.
  public init(from decoder: Decoder) throws {
    let fields = try [String: JSONValue](from: decoder)
    func corrupted() -> DecodingError { .dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid pack")) }
    func optionalString(_ key: String, nullable: Bool) throws -> String? {
      switch fields[key] {
      case nil: return nil
      case .null? where nullable: return nil
      case .string(let value)?: return value
      default: throw corrupted()
      }
    }
    guard let id = fields["id"]?.string, !id.isEmpty, let name = fields["name"]?.string, let createdAt = fields["createdAt"]?.string else {
      throw corrupted()
    }
    self.id = id
    self.name = name
    self.createdAt = createdAt
    description = try optionalString("description", nullable: true)
    category = try optionalString("category", nullable: false)
    switch fields["tags"] {
    case nil, .null?: tags = nil
    case .array(let values)?:
      tags = try values.map { value in guard let tag = value.string else { throw corrupted() }; return tag }
    default: throw corrupted()
    }
    switch fields["origin"] {
    case nil: origin = nil
    case .object(let value)?:
      guard let catalogId = value["catalogId"]?.string, case .number(let version)? = value["version"], version.rounded() == version,
            abs(version) < 1e15 else { throw corrupted() }
      let followed: Bool
      switch value["followed"] {
      case nil, .null?: followed = false
      case .bool(true)?: followed = true
      default: throw corrupted()
      }
      origin = PackOrigin(catalogId: catalogId, version: Int(version), followed: followed)
    default: throw corrupted()
    }
    extra = fields.filter { !Self.known.contains($0.key) }
  }

  public func encode(to encoder: Encoder) throws {
    var fields = extra
    fields["id"] = .string(id)
    fields["name"] = .string(name)
    fields["createdAt"] = .string(createdAt)
    if let description { fields["description"] = .string(description) }
    if let category { fields["category"] = .string(category) }
    if let tags { fields["tags"] = .array(tags.map { .string($0) }) }
    if let origin {
      var value: [String: JSONValue] = ["catalogId": .string(origin.catalogId), "version": .number(Double(origin.version))]
      if origin.followed { value["followed"] = .bool(true) }
      fields["origin"] = .object(value)
    }
    try fields.encode(to: encoder)
  }

  /// A pack of a followed official pack, which only the catalog changes (isFollowed in src/lib/followedPacks.ts).
  public var isFollowed: Bool { origin?.followed == true }
}

/// The saved shape: lists have a packId and no group, category or tags.
public struct Library: Equatable, Sendable {
  public var packs: [WordPack]
  public var lists: [WordList]

  public init(packs: [WordPack] = [], lists: [WordList] = []) {
    self.packs = packs
    self.lists = lists
  }

  public static let empty = Library()
}

public func nameKey(_ name: String) -> String { name.trimmed.lowercased() }

/// The levels the practice screen picks a list of a pack by: its levels, or its name when it has none.
public func levelPath(_ list: WordList) -> [String] {
  if let levels = list.levels, !levels.isEmpty { return levels }
  return [list.name]
}

/// Whether two paths are equal, or one is the start of the other, which would leave one list out of reach.
public func pathsOverlap(_ a: [String], _ b: [String]) -> Bool {
  let (short, long) = a.count <= b.count ? (a, b) : (b, a)
  return short.enumerated().allSatisfy { $0.element == long[$0.offset] }
}

private let bareCharacters = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "・"))

/// A level without the spaces and ・ at its ends.
private func bare(_ level: String) -> String { level.trimmingCharacters(in: bareCharacters) }

private func joinLevels(_ levels: [String]) -> String? {
  let joined = bare(fit(levels.map(bare).filter { !$0.isEmpty }.joined(separator: "・"), "", limit: maxLevel))
  return joined.isEmpty ? nil : joined
}

/// collapseLevels: several levels saved by an app before v0.97.0 become one, joined with ・; none when none is left.
public func collapseLevels(_ list: WordList) -> WordList {
  guard (list.levels?.count ?? 0) > 1 else { return list }
  var list = list
  list.levels = joinLevels(list.levels!).map { [$0] }
  return list
}

/// The level a list of a pack file gets when it is imported (trimLevels, then collapseLevels), or nil.
public func importedLevel(_ levels: [String]?) -> String? {
  let kept = (levels ?? []).map(\.trimmed).filter { !$0.isEmpty }
  return kept.count > 1 ? joinLevels(kept) : kept.first
}

/// Brings back in reach the lists an older app let overlap: a list whose path equals that of an earlier list of its pack
/// gets （2）, （3）… on its level, or on its name when it has no levels. Several levels are joined into one first.
public func separateLevels(_ library: Library) -> Library {
  let lists = library.lists.map(collapseLevels)
  var names: [String: Set<String>] = [:]
  for list in lists { names[list.packId ?? "", default: []].insert(nameKey(list.name)) }
  var accepted: [String: [[String]]] = [:]
  var result = library
  result.lists = lists.map { list in
    let packId = list.packId ?? ""
    let paths = accepted[packId] ?? []
    let hasLevels = !(list.levels ?? []).isEmpty
    let base = levelPath(list)
    var path = base
    func nameTaken() -> Bool {
      !hasLevels && nameKey(path[0]) != nameKey(list.name) && (names[packId] ?? []).contains(nameKey(path[0]))
    }
    var count = 2
    while paths.contains(where: { pathsOverlap($0, path) }) || nameTaken() {
      path[0] = fit(base[0], "（\(count)）", limit: hasLevels ? maxLevel : maxListName)
      count += 1
    }
    accepted[packId, default: []].append(path)
    if path[0] == base[0] { return list }
    var changed = list
    if hasLevels {
      changed.levels = path
    } else {
      names[packId, default: []].insert(nameKey(path[0]))
      changed.name = path[0]
    }
    return changed
  }
  return result
}

/// A list without the labels that belong to its pack.
func withoutLabels(_ list: WordList) -> WordList {
  var list = list
  list.group = nil
  list.category = nil
  list.tags = nil
  return list
}

/// A group's tags may add up to more than a pack can hold; the first ones stay.
func labelsOf(category: String?, tags: [String]?) -> (category: String?, tags: [String]?) {
  let labels = normalizeLabels(category: category, tags: tags)
  return (labels.category, labels.tags.map { Array($0.prefix(maxTags)) })
}

/// Keeps the rules of ownership for data an older app saved: every list in one pack, no empty packs, no repeated names.
public func repairLibrary(_ library: Library) -> Library {
  var packs = library.packs
  var index: [String: Int] = [:]
  for (position, pack) in packs.enumerated() where index[pack.id] == nil { index[pack.id] = position }
  // A list without a valid pack gets one of its own, or joins the one a former conversion made for it.
  let placed = library.lists.map { list -> WordList in
    if let packId = list.packId, index[packId] != nil { return list }
    let id = "pack-\(list.id)"
    if index[id] == nil {
      packs.append(WordPack(id: id, name: list.name.trimmed, createdAt: list.createdAt))
      index[id] = packs.count - 1
    }
    var list = list
    list.packId = id
    return list
  }
  // Labels an older app left on a list move to the pack only while the pack has none.
  let lists = placed.map { list -> WordList in
    let position = index[list.packId!]!
    if (packs[position].category ?? "").isEmpty && (packs[position].tags ?? []).isEmpty {
      let labels = normalizeLabels(category: list.category, tags: list.tags)
      if let category = labels.category { packs[position].category = category }
      if let tags = labels.tags { packs[position].tags = tags }
    }
    return withoutLabels(list)
  }
  let used = Set(lists.compactMap(\.packId))
  var names = Set<String>()
  let kept = packs.filter { used.contains($0.id) }.map { pack -> WordPack in
    var pack = pack
    pack.name = unique(&names, pack.name.trimmed, limit: maxPackName)
    return pack
  }
  var listNames: [String: Set<String>] = [:]
  let named = lists.map { list -> WordList in
    var list = list
    list.name = unique(&listNames[list.packId!, default: []], list.name.trimmed, limit: maxListName)
    return list
  }
  return separateLevels(Library(packs: kept, lists: named))
}

/// `packs` is nil when none are saved: each list then gets a pack of its own, as any list without one does.
public func normalizeLibrary(lists: [WordList], packs: [WordPack]?) -> Library {
  repairLibrary(Library(packs: packs ?? [], lists: lists))
}

/// Refuses a library that is not in the saved shape (invalidWorkspace), with a list of more than one level
/// (tooManyLevels), or with lists out of reach on the practice screen (levelsConflict).
public func validateLibrary(_ library: Library) throws {
  let invalid = TypleError("invalidWorkspace")
  var ids = Set<String>()
  var names = Set<String>()
  for pack in library.packs {
    let name = nameKey(pack.name)
    if pack.id.isEmpty || ids.contains(pack.id) || name.isEmpty || pack.name.jsLength > maxPackName || names.contains(name) ||
      (pack.description?.jsLength ?? 0) > maxPackDescription || (pack.category?.jsLength ?? 0) > maxCategory ||
      (pack.tags?.count ?? 0) > maxTags || (pack.tags ?? []).contains(where: { $0.jsLength > maxTag }) {
      throw invalid
    }
    ids.insert(pack.id)
    names.insert(name)
  }
  var listNames: [String: Set<String>] = [:]
  for list in library.lists {
    let packId = list.packId ?? ""
    let name = nameKey(list.name)
    if list.packId == nil || !ids.contains(packId) || (listNames[packId] ?? []).contains(name) ||
      list.group != nil || list.category != nil || list.tags != nil {
      throw invalid
    }
    listNames[packId, default: []].insert(name)
  }
  if ids.count != listNames.count { throw invalid }
  var paths: [String: [[String]]] = [:]
  for list in library.lists {
    if (list.levels?.count ?? 0) > maxLevels { throw TypleError("tooManyLevels") }
    let packId = list.packId!
    if (paths[packId] ?? []).contains(where: { pathsOverlap($0, levelPath(list)) }) { throw TypleError("levelsConflict") }
    paths[packId, default: []].append(levelPath(list))
  }
}

/// What screens see: each list carries its pack's category and tags, and a group (the pack name) when the pack holds two
/// or more lists or the list has levels.
public func viewLists(_ library: Library) -> [WordList] {
  let byId = Dictionary(library.packs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
  var counts: [String: Int] = [:]
  for list in library.lists { counts[list.packId ?? "", default: 0] += 1 }
  return library.lists.map { list in
    guard let packId = list.packId, let pack = byId[packId] else { return list }
    var list = list
    if (counts[packId] ?? 0) >= 2 || list.levels != nil { list.group = pack.name }
    if let category = pack.category, !category.isEmpty { list.category = category }
    if let tags = pack.tags { list.tags = tags }
    return list
  }
}

/// Puts a change a screen made to the lists of `viewLists` back into the saved shape: the first list whose labels differ
/// from its pack's gives the pack its labels, and a pack of one list follows that list's rename.
public func applyListChange(_ previous: Library, _ lists: [WordList]) -> Library {
  let before = Dictionary(previous.lists.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
  let packs = previous.packs.map { pack -> WordPack in
    let mine = lists.filter { $0.packId == pack.id }
    let was = labelsOf(category: pack.category, tags: pack.tags)
    var next = pack
    if let changed = mine.map({ labelsOf(category: $0.category, tags: $0.tags) }).first(where: { $0.category != was.category || $0.tags != was.tags }) {
      next.category = changed.category
      next.tags = changed.tags
    }
    let only = previous.lists.filter { $0.packId == pack.id }
    if only.count == 1, mine.count == 1, mine[0].id == only[0].id, let old = before[mine[0].id], nameKey(pack.name) == nameKey(old.name) {
      next.name = mine[0].name
    }
    return next
  }
  let known = Set(packs.map(\.id))
  return repairLibrary(Library(packs: packs, lists: lists.map { list in
    list.packId.map(known.contains) == true ? withoutLabels(list) : list
  }))
}

/// An official pack as the catalog holds it (officialPacks in src/lib/packs/catalog.ts): its lists have no records.
public struct OfficialPack: Decodable, Sendable {
  public struct Pack: Decodable, Sendable {
    public var id: String
    public var name: String
    public var description: String?
    public var category: String?
    public var tags: [String]?
    public var createdAt: String
  }

  public struct List: Decodable, Sendable {
    public var id: String
    public var name: String
    public var levels: [String]?
    /// Set on the official lists that may be practised by handwriting (typle-r v2.40.0 on).
    public var writing: WritingMark?
    public var words: [Word]
    public var createdAt: String
  }

  public var catalogId: String
  public var version: Int
  public var pack: Pack
  public var lists: [List]
}

private let catalog: [OfficialPack] = {
  // catalog.json is made from typle-r's src/lib/packs by scripts/catalog.cjs.
  guard let url = Bundle.module.url(forResource: "catalog", withExtension: "json"), let data = try? Data(contentsOf: url) else {
    fatalError("Missing bundled catalog.json")
  }
  do { return try JSONDecoder().decode([OfficialPack].self, from: data) } catch { fatalError("Unreadable bundled catalog: \(error)") }
}()

public func officialPacks() -> [OfficialPack] { catalog }

/// unique (src/lib/workspaceDocument.ts): wanted, or the first of wanted（2）, wanted（3）… whose lowercase is not taken.
func unique(_ taken: inout Set<String>, _ wanted: String, limit: Int) -> String {
  var value = wanted
  var count = 2
  while taken.contains(value.lowercased()) {
    value = fit(wanted, "（\(count)）", limit: limit)
    count += 1
  }
  taken.insert(value.lowercased())
  return value
}

/// fit (src/lib/workspaceDocument.ts): name and then suffix, the name cut so that the whole stays within limit UTF-16
/// code units, without the spaces the cut leaves at its end. A character of two code units is not split.
func fit(_ name: String, _ suffix: String, limit: Int = maxPackName) -> String {
  var units = Array(name.utf16)
  let keep = limit - suffix.jsLength
  if units.count > keep {
    units = Array(units.prefix(max(keep, 0)))
    if let last = units.last, UTF16.isLeadSurrogate(last) { units.removeLast() }
  }
  let cut = String(decoding: units, as: UTF16.self)
  return String(cut.reversed().drop { $0.isWhitespace }.reversed()) + suffix
}
