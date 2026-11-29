import Foundation

// A pack as a file (`<pack name>.typle-pack.json`, src/lib/packFile.ts in typle-r), to hand to another person. It holds
// no records, ids, dates or origin.

public struct PackFile: Equatable, Sendable {
  public struct Pack: Equatable, Sendable {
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

  public struct List: Equatable, Sendable {
    public var name: String
    public var levels: [String]?
    public var writing: WritingMark?
    public var words: [Word]

    public init(name: String, levels: [String]? = nil, writing: WritingMark? = nil, words: [Word]) {
      self.name = name
      self.levels = levels
      self.writing = writing
      self.words = words
    }
  }

  public var pack: Pack
  public var lists: [List]

  public init(pack: Pack, lists: [List]) {
    self.pack = pack
    self.lists = lists
  }
}

/// The ids of a new pack and of its lists, one for each list in order.
public struct NewPackIds: Equatable, Sendable {
  public var pack: String
  public var lists: [String]

  public init(pack: String, lists: [String]) {
    self.pack = pack
    self.lists = lists
  }

  /// New random ids for a pack of `count` lists.
  public static func random(_ count: Int) -> NewPackIds {
    NewPackIds(pack: randomId(), lists: (0..<count).map { _ in randomId() })
  }
}

private let packFileFormat = "typle-pack"

private func findPack(_ library: Library, _ packId: String) throws -> WordPack {
  guard let pack = library.packs.first(where: { $0.id == packId }) else { throw TypleError("packDeleted") }
  return pack
}

private func nonEmpty(_ value: String?) -> String? { value?.isEmpty == false ? value : nil }
private func nonEmpty(_ value: [String]?) -> [String]? { value?.isEmpty == false ? value : nil }

/// A pack of the library in the shape of a file. Empty optional fields are left out.
public func packFileOf(_ library: Library, packId: String) throws -> PackFile {
  let pack = try findPack(library, packId)
  return PackFile(
    pack: PackFile.Pack(name: pack.name, description: nonEmpty(pack.description), category: nonEmpty(pack.category), tags: nonEmpty(pack.tags)),
    lists: library.lists.filter { $0.packId == packId }.map { list in
      PackFile.List(name: list.name, levels: nonEmpty(list.levels), writing: list.writing, words: list.words)
    })
}

/// JSON with its keys in a given order, written as JSON.stringify(value, null, 2) writes it.
private indirect enum OrderedJSON {
  case string(String)
  case number(Int)
  case array([OrderedJSON])
  case object([(String, OrderedJSON)])

  func write(_ indent: String = "") -> String {
    let inner = indent + "  "
    switch self {
    case .string(let value): return quoted(value)
    case .number(let value): return String(value)
    case .array(let items):
      if items.isEmpty { return "[]" }
      return "[\n" + items.map { inner + $0.write(inner) }.joined(separator: ",\n") + "\n\(indent)]"
    case .object(let fields):
      if fields.isEmpty { return "{}" }
      return "{\n" + fields.map { inner + quoted($0.0) + ": " + $0.1.write(inner) }.joined(separator: ",\n") + "\n\(indent)}"
    }
  }

  private func quoted(_ value: String) -> String {
    var out = "\""
    for scalar in value.unicodeScalars {
      switch scalar {
      case "\"": out += "\\\""
      case "\\": out += "\\\\"
      case "\u{08}": out += "\\b"
      case "\u{0C}": out += "\\f"
      case "\n": out += "\\n"
      case "\r": out += "\\r"
      case "\t": out += "\\t"
      default:
        if scalar.value < 0x20 { out += String(format: "\\u%04x", scalar.value) } else { out.unicodeScalars.append(scalar) }
      }
    }
    return out + "\""
  }
}

/// The file's text: keys in the order of PackFile, two-space indents and a newline at the end, byte for byte as the web
/// app writes it.
public func encodePackFile(_ library: Library, packId: String) throws -> String {
  let file = try packFileOf(library, packId: packId)
  var pack: [(String, OrderedJSON)] = [("name", .string(file.pack.name))]
  if let description = file.pack.description { pack.append(("description", .string(description))) }
  if let category = file.pack.category { pack.append(("category", .string(category))) }
  if let tags = file.pack.tags { pack.append(("tags", .array(tags.map { .string($0) }))) }
  let lists = file.lists.map { list -> OrderedJSON in
    var fields: [(String, OrderedJSON)] = [("name", .string(list.name))]
    if let levels = list.levels { fields.append(("levels", .array(levels.map { .string($0) }))) }
    if let writing = list.writing { fields.append(("writing", .object([("language", .string(writing.language.rawValue))]))) }
    fields.append(("words", .array(list.words.map { word in
      var item: [(String, OrderedJSON)] = [("display", .string(word.display)), ("input", .string(word.input)), ("annotation", .string(word.annotation))]
      if let type = word.inputType { item.append(("input_type", .string(type))) }
      return .object(item)
    })))
    return .object(fields)
  }
  let root = OrderedJSON.object([("format", .string(packFileFormat)), ("version", .number(1)), ("pack", .object(pack)), ("lists", .array(lists))])
  return root.write() + "\n"
}

private let inputTypes: Set<String> = ["command", "code", "word"]

/// Reads a file's text. Only the shape is checked here; the rules of a save are checked when it is imported. Fields Typle
/// does not know are dropped. A file without lists is unreadable, as no pack can be empty.
public func decodePackFile(_ text: String) throws -> PackFile {
  let unreadable = TypleError("packFileUnreadable")
  guard let data = try? JSONDecoder().decode(JSONValue.self, from: Data(text.utf8)), let root = data.object,
        root["format"] == .string(packFileFormat), root["version"] == .number(1), let packValue = root["pack"]?.object,
        case .array(let listValues)? = root["lists"], !listValues.isEmpty else {
    throw unreadable
  }
  // An optional field may be left out or null.
  func optionalString(_ value: JSONValue?) throws -> String? {
    switch value {
    case nil, .null?: return nil
    case .string(let text)?: return text
    default: throw unreadable
    }
  }
  func optionalStrings(_ value: JSONValue?) throws -> [String]? {
    switch value {
    case nil, .null?: return nil
    case .array(let items)?: return try items.map { item in guard let text = item.string else { throw unreadable }; return text }
    default: throw unreadable
    }
  }
  guard let name = packValue["name"]?.string else { throw unreadable }
  let pack = PackFile.Pack(name: name, description: try optionalString(packValue["description"]), category: try optionalString(packValue["category"]),
                           tags: try optionalStrings(packValue["tags"]))
  let lists = try listValues.map { value -> PackFile.List in
    guard let list = value.object, let name = list["name"]?.string, case .array(let wordValues)? = list["words"] else { throw unreadable }
    var writing: WritingMark?
    switch list["writing"] {
    case nil, .null?: writing = nil
    case let mark?:
      guard let mark = try? JSONDecoder().decode(WritingMark.self, from: JSONEncoder().encode(mark)) else { throw unreadable }
      writing = mark
    }
    let words = try wordValues.map { value -> Word in
      guard let word = value.object, let display = word["display"]?.string, let input = word["input"]?.string,
            let annotation = word["annotation"]?.string else { throw unreadable }
      var inputType: String?
      if let type = word["input_type"] {
        guard let text = type.string, inputTypes.contains(text) else { throw unreadable }
        inputType = text
      }
      return Word(display: display, input: input, annotation: annotation, inputType: inputType)
    }
    return PackFile.List(name: name, levels: try optionalStrings(list["levels"]), writing: writing, words: words)
  }
  return PackFile(pack: pack, lists: lists)
}

/// A followed pack takes one of maxFollowedPacks; any other pack's lists take their number of maxLists.
private func checkRoom(_ library: Library, count: Int, followed: Bool = false) throws {
  if followed {
    if followedPackCount(library.packs) >= maxFollowedPacks { throw TypleError("followLimit", ["max": String(maxFollowedPacks)]) }
  } else if ownListCount(library) + count > maxLists {
    throw TypleError("listLimit", ["max": String(maxLists)])
  }
}

/// The limits a save enforces on sizes are checked on the file as it was read.
private func checkSizes(_ file: PackFile) throws {
  let labels = normalizeLabels(category: file.pack.category, tags: file.pack.tags)
  let tooLarge = file.pack.name.jsLength > maxPackName || (file.pack.description?.trimmed.jsLength ?? 0) > maxPackDescription ||
    (labels.category?.jsLength ?? 0) > maxCategory || (labels.tags?.count ?? 0) > maxTags || (labels.tags ?? []).contains { $0.jsLength > maxTag } ||
    file.lists.contains { item in
      let levels = (item.levels ?? []).map(\.trimmed).filter { !$0.isEmpty }
      return item.name.jsLength > maxListName || item.words.count > maxWords || levels.count > maxSavedLevels || levels.contains { $0.jsLength > maxLevel } ||
        item.words.contains { $0.input.jsLength > maxWordField || $0.display.jsLength > maxWordField || $0.annotation.jsLength > maxAnnotation }
    }
  if tooLarge { throw TypleError("invalidPackFile") }
}

/// One list id is needed for each list.
private func checkIds(_ ids: NewPackIds, count: Int) throws {
  if ids.lists.count != count { throw TypleError("invalidWorkspace") }
}

/// The library with the file's pack added at the end, checked as saveListInPack checks a save, but for levels: several
/// levels of a list are joined into one, and levels that overlap are told apart (separateLevels). The name gets （2）,
/// （3）… when a pack has it. Not settled: callers settle the result.
public func addPackFile(_ library: Library, _ file: PackFile, ids: NewPackIds, now: Date, origin: PackOrigin? = nil) throws -> Library {
  if file.lists.isEmpty { throw TypleError("packFileUnreadable") }
  try checkIds(ids, count: file.lists.count)
  let wanted = file.pack.name.trimmed
  if wanted.isEmpty { throw TypleError("packNameRequired") }
  try checkRoom(library, count: file.lists.count, followed: origin?.followed == true)
  try checkSizes(file)
  let createdAt = isoString(now)
  var lists: [WordList] = []
  for (n, item) in file.lists.enumerated() {
    try validateList(WordList(id: "", name: item.name, words: item.words, createdAt: createdAt), others: lists)
    lists.append(WordList(id: ids.lists[n], name: item.name.trimmed, words: item.words, createdAt: createdAt, levels: try trimLevels(item.levels),
                          packId: ids.pack, writing: item.writing))
  }
  var names = Set(library.packs.map { nameKey($0.name) })
  let description = file.pack.description?.trimmed
  let labels = normalizeLabels(category: file.pack.category, tags: file.pack.tags)
  let pack = WordPack(id: ids.pack, name: unique(&names, wanted, limit: maxPackName), createdAt: createdAt,
                      description: description?.isEmpty == false ? description : nil, category: labels.category, tags: labels.tags, origin: origin)
  return Library(packs: library.packs + [pack], lists: library.lists + separateLevels(Library(lists: lists)).lists)
}

/// Adds the file's pack at the end, as a new pack without records. Nothing is added when a list breaks a rule.
public func importPackFile(_ library: Library, _ file: PackFile, ids: NewPackIds, now: Date = Date()) throws -> Library {
  try settle(try addPackFile(library, file, ids: ids, now: now))
}

/// Copies a pack and its lists, without records or origin, right after it. The copy is named as duplicateList names a
/// list: （コピー）, then （コピー2）…; its lists keep their names and come after every other list.
public func copyPack(_ library: Library, packId: String, ids: NewPackIds, suffix: (Int) -> String, now: Date = Date()) throws -> Library {
  let source = try findPack(library, packId)
  let mine = library.lists.filter { $0.packId == packId }
  try checkIds(ids, count: mine.count)
  try checkRoom(library, count: mine.count)
  let createdAt = isoString(now)
  let pack = WordPack(id: ids.pack, name: copyName(library.packs.map(\.name), source.name, suffix: suffix), createdAt: createdAt,
                      description: nonEmpty(source.description), category: nonEmpty(source.category), tags: nonEmpty(source.tags))
  let lists = mine.enumerated().map { n, list in
    WordList(id: ids.lists[n], name: list.name, words: list.words, createdAt: createdAt, levels: nonEmpty(list.levels), packId: ids.pack,
             writing: list.writing)
  }
  let at = (library.packs.firstIndex { $0.id == packId } ?? library.packs.count - 1) + 1
  var packs = library.packs
  packs.insert(pack, at: at)
  return try settle(Library(packs: packs, lists: library.lists + lists))
}
