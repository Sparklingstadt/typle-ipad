import Foundation

// The interests a person picks (src/lib/interests.ts in typle-r): which official packs fit them, and which the tour offers.

/// An interest a person can pick (INTEREST_OPTIONS), in the order shown and saved: a parent, with the category of the
/// official packs it matches, and its children, each with the tag those packs carry.
public struct InterestOption: Sendable {
  public struct Child: Sendable {
    public var id: String
    public var tag: String
  }

  public var id: String
  public var category: String
  public var children: [Child]
}

private func children(_ parent: String, _ items: [(String, String)]) -> [InterestOption.Child] {
  items.map { InterestOption.Child(id: "\(parent)/\($0.0)", tag: $0.1) }
}

public let interestOptions: [InterestOption] = [
  InterestOption(id: "language", category: "語学", children: children("language", [
    ("zh", "中国語"), ("ru", "ロシア語"), ("ko", "韓国語"), ("en", "英語"), ("es", "スペイン語"), ("fr", "フランス語"), ("de", "ドイツ語"),
    ("cs", "チェコ語"), ("ja", "日本語"),
  ])),
  InterestOption(id: "programming", category: "プログラミング", children: children("programming", [
    ("go", "Go"), ("kotlin", "Kotlin"), ("java", "Java"), ("typescript", "TypeScript"), ("php", "PHP"), ("ruby", "Ruby"), ("sql", "SQL"),
    ("linux", "Linux"), ("vim", "Vim"), ("test", "テスト"), ("node", "Node.js"), ("shell", "シェル"), ("cloud", "クラウド"),
  ])),
]

public let maxInterests = 50
public let maxInterestLength = 50

private let knownInterests = interestOptions.flatMap { [$0.id] + $0.children.map(\.id) }
private let knownInterestIds = Set(knownInterests)

/// The interests of someone who has saved none: every option, so that every official pack fits (DEFAULT_INTERESTS).
public let defaultInterests: [String] = knownInterests

/// Reads saved interests: absent (nil) is the default; anything but distinct, non-empty, short strings is corrupted.
public func decodeInterests(_ value: [String]?) throws -> [String] {
  guard let value else { return defaultInterests }
  if value.count > maxInterests || value.contains(where: { $0.isEmpty || $0.jsLength > maxInterestLength }) || Set(value).count != value.count {
    throw TypleError("savedDataCorrupted")
  }
  return value
}

/// Known ids in the order of the options, then unknown ids in their own order; each once.
public func normalizeInterests(_ interests: [String]) -> [String] {
  let chosen = Set(interests)
  var unknown: [String] = []
  for id in interests where !knownInterestIds.contains(id) && !unknown.contains(id) { unknown.append(id) }
  return knownInterests.filter { chosen.contains($0) } + unknown
}

/// Picks or drops an interest. Dropping a parent drops its children; a child can be picked only under a picked parent.
public func toggleInterest(_ interests: [String], _ id: String) -> [String] {
  if let parent = interestOptions.first(where: { $0.id == id }) {
    if !interests.contains(id) { return normalizeInterests(interests + [id]) }
    let childIds = Set(parent.children.map(\.id))
    return normalizeInterests(interests.filter { $0 != id && !childIds.contains($0) })
  }
  if let owner = interestOptions.first(where: { $0.children.contains { $0.id == id } }), !interests.contains(owner.id) {
    return normalizeInterests(interests)
  }
  return normalizeInterests(interests.contains(id) ? interests.filter { $0 != id } : interests + [id])
}

/// Whether a pack fits the interests. Empty interests fit no pack.
public func matchesInterests(category: String?, tags: [String]?, _ interests: [String]) -> Bool {
  let category = nameKey(category ?? "")
  let tags = Set((tags ?? []).map(nameKey))
  return interestOptions.contains { option in
    guard interests.contains(option.id), nameKey(option.category) == category else { return false }
    let chosen = option.children.filter { interests.contains($0.id) }
    return chosen.isEmpty || chosen.contains { tags.contains(nameKey($0.tag)) }
  }
}

public func matchesInterests(_ pack: WordPack, _ interests: [String]) -> Bool {
  matchesInterests(category: pack.category, tags: pack.tags, interests)
}
