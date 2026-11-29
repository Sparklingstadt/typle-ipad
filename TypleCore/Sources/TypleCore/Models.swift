import Foundation

/// An error that names a message under `errors` instead of carrying text, so the app shows it in the reader's
/// language (as AppError does in src/lib/appError.ts). `values` fill `{name}` placeholders in the message.
public struct TypleError: Error, Equatable, Sendable {
  public let key: String
  public let values: [String: String]

  public init(_ key: String, _ values: [String: String] = [:]) {
    self.key = key
    self.values = values
  }
}

public struct Word: Codable, Hashable, Sendable {
  public var display: String
  public var input: String
  public var annotation: String
  /// command, code or word (v0.108.0), kept as saved and left out when the word has none.
  public var inputType: String?

  public init(display: String, input: String, annotation: String = "", inputType: String? = nil) {
    self.display = display
    self.input = input
    self.annotation = annotation
    self.inputType = inputType
  }

  private enum CodingKeys: String, CodingKey {
    case display, input, annotation
    case inputType = "input_type"
  }
}

public struct PracticeDevice: Codable, Hashable, Identifiable, Sendable {
  public var id: String
  public var name: String
  public var layout: String

  public init(id: String, name: String, layout: String = "") {
    self.id = id
    self.name = name
    self.layout = layout
  }
}

/// A practice record as stored. Records from older versions may lack every field but `time` and `date`.
public struct StoredRecord: Codable, Hashable, Sendable {
  public var id: String?
  public var time: Double
  public var date: String
  public var mistakes: Int?
  public var accuracy: Double?
  public var device: PracticeDevice?
  public var wordCount: Int?
  /// How the run was practised, such as "recall" (typle-r). Kept as saved so a save here does not erase it; nil for a
  /// normal run, and then left out of the stored record.
  public var mode: String?
  /// The words that went wrong in the run, most mistakes first (typle-r v2.42.0). Kept as saved so a save here does not
  /// erase it; nil when none did, and then left out of the stored record.
  public var missed: [MissedWord]?

  public init(id: String? = nil, time: Double, date: String, mistakes: Int? = nil, accuracy: Double? = nil,
              device: PracticeDevice? = nil, wordCount: Int? = nil, mode: String? = nil, missed: [MissedWord]? = nil) {
    self.id = id
    self.time = time
    self.date = date
    self.mistakes = mistakes
    self.accuracy = accuracy
    self.device = device
    self.wordCount = wordCount
    self.mode = mode
    self.missed = missed
  }

  /// `"mode": null` is refused, as the web app does: the key is either absent or holds a mode.
  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decodeIfPresent(String.self, forKey: .id)
    time = try container.decode(Double.self, forKey: .time)
    date = try container.decode(String.self, forKey: .date)
    mistakes = try container.decodeIfPresent(Int.self, forKey: .mistakes)
    accuracy = try container.decodeIfPresent(Double.self, forKey: .accuracy)
    device = try container.decodeIfPresent(PracticeDevice.self, forKey: .device)
    wordCount = try container.decodeIfPresent(Int.self, forKey: .wordCount)
    mode = container.contains(.mode) ? try container.decode(String.self, forKey: .mode) : nil
    // A null `missed` is no field, as the web app reads it.
    missed = try container.decodeIfPresent([MissedWord].self, forKey: .missed)
  }
}

/// A word that went wrong in a run, by the characters to type (`input`): the list may be edited or reordered later, so
/// the word is matched by its text, not its place. `count` is its mistakes, at least 1 (a revealed or skipped word with
/// no wrong key counts once).
public struct MissedWord: Codable, Hashable, Sendable {
  public var word: String
  public var count: Int

  public init(word: String, count: Int) {
    self.word = word
    self.count = count
  }

  private enum CodingKeys: String, CodingKey {
    case word, count
  }

  /// Only `word` and `count`, as isMissedWords checks in the web app.
  public init(from decoder: Decoder) throws {
    try refuseOtherKeys(decoder, allowed: ["word", "count"])
    let container = try decoder.container(keyedBy: CodingKeys.self)
    word = try container.decode(String.self, forKey: .word)
    count = try container.decode(Int.self, forKey: .count)
  }
}

/// The last finished practice of a list's weak words alone: when it finished and the words that went wrong in it, nil
/// when none did. It is kept on the list, not as a record, so it counts for no best, ranking or statistic; the weak words
/// start again from it (`weakWords` in Dashboard.swift).
public struct WeakReview: Codable, Hashable, Sendable {
  public var date: String
  public var missed: [MissedWord]?

  public init(date: String, missed: [MissedWord]? = nil) {
    self.date = date
    self.missed = missed
  }

  private enum CodingKeys: String, CodingKey {
    case date, missed
  }

  public init(from decoder: Decoder) throws {
    try refuseOtherKeys(decoder, allowed: ["date", "missed"])
    let container = try decoder.container(keyedBy: CodingKeys.self)
    date = try container.decode(String.self, forKey: .date)
    missed = container.contains(.missed) ? try container.decode([MissedWord].self, forKey: .missed) : nil
  }
}

private struct AnyKey: CodingKey {
  var stringValue: String
  var intValue: Int? { nil }
  init(stringValue: String) { self.stringValue = stringValue }
  init?(intValue: Int) { nil }
}

/// Throws when the object being decoded has a key other than `allowed`.
private func refuseOtherKeys(_ decoder: Decoder, allowed: Set<String>) throws {
  let container = try decoder.container(keyedBy: AnyKey.self)
  if let key = container.allKeys.first(where: { !allowed.contains($0.stringValue) }) {
    throw DecodingError.dataCorruptedError(forKey: key, in: container, debugDescription: "Unknown key")
  }
}

public struct WordList: Codable, Hashable, Identifiable, Sendable {
  public var id: String
  public var name: String
  /// A broad grouping, such as プログラミング, and what the list is about, such as Kotlin (v0.78.0). Both are left out
  /// of the stored list when it has none, as the web app saves them.
  public var category: String?
  public var tags: [String]?
  /// Lists with the same group, such as Linuxコマンド, are one choice in the web app, which then asks for their levels,
  /// such as 基本 then 初級 (v0.79.0). Kept as saved; a copy leaves them out.
  public var group: String?
  public var levels: [String]?
  public var words: [Word]
  public var records: [StoredRecord]
  public var createdAt: String
  /// The word pack the list belongs to (Packs.swift); nil only for a list not yet saved, which then gets a pack of its own.
  public var packId: String?
  /// Set on the lists of a followed official pack: the official list it is kept equal to (src/lib/followedPacks.ts).
  public var origin: ListOrigin?
  /// Set when the author lets the list be practised by handwriting (Typle Handwriting); left out otherwise.
  public var writing: WritingMark?
  /// The last finished practice of the list's weak words alone (see WeakReview); left out until there is one.
  public var weakReview: WeakReview?

  public init(id: String, name: String, words: [Word], records: [StoredRecord] = [], createdAt: String,
              category: String? = nil, tags: [String]? = nil, group: String? = nil, levels: [String]? = nil,
              packId: String? = nil, origin: ListOrigin? = nil, writing: WritingMark? = nil, weakReview: WeakReview? = nil) {
    self.id = id
    self.name = name
    self.category = category
    self.tags = tags
    self.group = group
    self.levels = levels
    self.words = words
    self.records = records
    self.createdAt = createdAt
    self.packId = packId
    self.origin = origin
    self.writing = writing
    self.weakReview = weakReview
  }

  /// A `writing` key must hold a valid mark (null is refused, as isWritingMark does in the web app).
  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    id = try container.decode(String.self, forKey: .id)
    name = try container.decode(String.self, forKey: .name)
    category = try container.decodeIfPresent(String.self, forKey: .category)
    tags = try container.decodeIfPresent([String].self, forKey: .tags)
    group = try container.decodeIfPresent(String.self, forKey: .group)
    levels = try container.decodeIfPresent([String].self, forKey: .levels)
    words = try container.decode([Word].self, forKey: .words)
    records = try container.decode([StoredRecord].self, forKey: .records)
    createdAt = try container.decode(String.self, forKey: .createdAt)
    packId = try container.decodeIfPresent(String.self, forKey: .packId)
    origin = try container.decodeIfPresent(ListOrigin.self, forKey: .origin)
    writing = container.contains(.writing) ? try container.decode(WritingMark.self, forKey: .writing) : nil
    // A weak review of another shape is dropped, as the web app does: losing it only brings the list's weak words back.
    weakReview = (try? container.decodeIfPresent(WeakReview.self, forKey: .weakReview)).flatMap { $0 }.flatMap { isWeakReview($0) ? $0 : nil }
  }

  /// A list of a followed official pack, which only the catalog changes (the web app refuses to edit it).
  public var isFollowed: Bool { origin != nil }
}

public struct ListOrigin: Codable, Hashable, Sendable {
  public var listId: String

  public init(listId: String) {
    self.listId = listId
  }
}

/// What a workspace holds: the library (packs and lists, in the saved shape), the devices and the interests.
public struct WorkspaceDocument: Equatable, Sendable {
  public var packs: [WordPack]
  /// In the saved shape: each list has a packId and no group, category or tags (viewLists gives the screens' shape).
  public var lists: [WordList]
  public var devices: [PracticeDevice]
  /// The interests chosen (Interests.swift); every one until some are saved.
  public var interests: [String]

  public init(library: Library, devices: [PracticeDevice] = [], interests: [String] = defaultInterests) {
    packs = library.packs
    lists = library.lists
    self.devices = devices
    self.interests = interests
  }

  public var library: Library {
    get { Library(packs: packs, lists: lists) }
    set {
      packs = newValue.packs
      lists = newValue.lists
    }
  }
}

/// A new random id in the form of `crypto.randomUUID`, as the web app gives records and lists.
public func randomId() -> String {
  UUID().uuidString.lowercased()
}

extension String {
  /// JavaScript's `trim`.
  var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
  /// JavaScript's `length`, which counts UTF-16 code units.
  var jsLength: Int { utf16.count }
  /// JavaScript's `Array.from`, which splits a string into code points.
  var codePoints: [Unicode.Scalar] { Array(unicodeScalars) }
}

extension Sequence {
  /// Array.prototype.sort is stable; this keeps equal elements in their original order as it does.
  func stableSorted(by areInIncreasingOrder: (Element, Element) -> Bool) -> [Element] {
    enumerated().sorted { a, b in
      if areInIncreasingOrder(a.element, b.element) { return true }
      if areInIncreasingOrder(b.element, a.element) { return false }
      return a.offset < b.offset
    }.map(\.element)
  }
}
