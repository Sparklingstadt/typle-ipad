import Foundation

// The first-visit tour (src/lib/welcome.ts and src/lib/interests.ts in typle-r, v2.61.0 and v2.65.0): pick interests,
// choose an entry pack for each, start practice. On this device a pack is not followed: its lists are copied into the
// device's lists, as the starting lists always were.

/// An interest a person can pick (INTEREST_OPTIONS), in the order shown: a parent (語学・プログラミング) and its children.
public struct InterestOption: Sendable {
  public var id: String
  public var children: [String]
}

public let interestOptions: [InterestOption] = [
  InterestOption(id: "language", children: ["zh", "ru", "ko", "en", "es", "fr", "de", "cs", "ja"].map { "language/\($0)" }),
  InterestOption(id: "programming", children: ["go", "kotlin", "java", "typescript", "php", "ruby", "sql", "linux", "vim", "test",
                                               "node", "shell", "cloud"].map { "programming/\($0)" }),
]

/// Child interest id -> the catalog pack that is easiest to start with (WELCOME_PACKS).
public let welcomePackIds: [String: String] = [
  "language/zh": "pack-chinese-basics",
  "language/ru": "pack-russian-basic-words",
  "language/ko": "pack-korean-basics",
  "language/en": "pack-english-basic-words",
  "language/es": "pack-spanish-basics",
  "language/fr": "pack-french-basics",
  "language/de": "pack-german-basics",
  "language/cs": "pack-czech-basics",
  "language/ja": "pack-japanese-romaji-beginner",
  "programming/go": "pack-go-syntax-beginner",
  "programming/kotlin": "pack-kotlin-syntax-beginner-1",
  "programming/java": "pack-java-syntax-beginner",
  "programming/typescript": "pack-typescript-syntax-beginner",
  "programming/php": "pack-php-syntax-beginner",
  "programming/ruby": "pack-rails-methods-beginner",
  "programming/sql": "pack-postgresql-syntax-beginner",
  "programming/linux": "pack-0b27f311-38aa-40aa-9c29-ea17e374e1fe",
  "programming/vim": "pack-vim-beginner",
  "programming/test": "pack-jest-syntax-beginner",
  "programming/node": "pack-express-methods-beginner",
  // zsh, not Linux, so that it does not overlap with programming/linux
  "programming/shell": "pack-8f3cf116-1f9f-4579-a071-e600094b104d",
  "programming/cloud": "pack-ef974a4b-3c7a-4eeb-9979-6721a0a1c81a",
]

/// The name of each language in its own script, shown on the tour's keys above the translated name.
public let nativeLanguageNames: [String: String] = [
  "language/zh": "中文", "language/ru": "Русский", "language/ko": "한국어", "language/en": "English", "language/es": "Español",
  "language/fr": "Français", "language/de": "Deutsch", "language/cs": "Čeština", "language/ja": "日本語",
]

/// The packs for the chosen child interests, in the order of the options, without duplicates.
public func welcomePacks(_ interests: [String], official: [OfficialPack] = officialPacks()) -> [OfficialPack] {
  var wanted: [String] = []
  for option in interestOptions {
    for child in option.children {
      if let catalogId = welcomePackIds[child], interests.contains(child), !wanted.contains(catalogId) { wanted.append(catalogId) }
    }
  }
  return wanted.compactMap { catalogId in official.first { $0.catalogId == catalogId } }
}

public func hasChildInterest(_ interests: [String]) -> Bool {
  interestOptions.contains { option in option.children.contains { interests.contains($0) } }
}

/// The tour shows parents as headings: picking a child picks its parent, and dropping the last child drops the parent.
/// The result is in the order of the options, as normalizeInterests keeps them.
public func toggleWelcomeInterest(_ interests: [String], _ childId: String) -> [String] {
  guard let option = interestOptions.first(where: { $0.children.contains(childId) }) else { return interests }
  var next = Set(interests)
  if next.contains(childId) {
    next.remove(childId)
    if !option.children.contains(where: { next.contains($0) }) { next.remove(option.id) }
  } else {
    next.insert(childId)
    next.insert(option.id)
  }
  return interestOptions.flatMap { [$0.id] + $0.children }.filter { next.contains($0) }
}

/// Checks after the interests changed: packs that stay keep their check, new packs come checked.
public func carryChecks(_ previous: Set<String>, before: [String], after: [String]) -> Set<String> {
  Set(after.filter { !before.contains($0) || previous.contains($0) })
}

/// How much of the input the tour's typing demo has typed after `elapsed` milliseconds, by code point.
public func demoProgress(_ input: String, elapsed: Double, perCharacter: Double) -> String {
  let count = min(input.unicodeScalars.count, max(0, Int((elapsed / perCharacter).rounded(.down))))
  return String(String.UnicodeScalarView(input.unicodeScalars.prefix(count)))
}

/// The official packs offered to someone with no pack yet (STARTER_CATALOG_IDS in src/lib/packs/starters.ts): a language
/// pack and a programming pack for beginners, and one for learners of Chinese, the language most official packs are for.
/// They are this device's lists until its first save, for someone who closed the tour.
public let starterCatalogIds = ["pack-english-basic-words", "pack-0b27f311-38aa-40aa-9c29-ea17e374e1fe", "pack-chinese-hsk5-words-1"]

public func starterPacks(official: [OfficialPack] = officialPacks()) -> [OfficialPack] {
  starterCatalogIds.compactMap { catalogId in official.first { $0.catalogId == catalogId } }
}

/// The lists of official packs as this device keeps them: the official list ids, with their pack's category and tags.
public func officialLists(_ entries: [OfficialPack] = officialPacks()) -> [WordList] {
  entries.flatMap { entry in
    entry.lists.map { item in
      WordList(id: item.id, name: item.name, words: item.words, createdAt: item.createdAt,
               category: entry.pack.category, tags: entry.pack.tags, levels: (item.levels ?? []).isEmpty ? nil : item.levels,
               writing: item.writing)
    }
  }
}

/// The lists after adding the lists of the chosen packs at the end; a list the device has already (by id) stays as it is.
public func addOfficialLists(_ lists: [WordList], _ entries: [OfficialPack]) -> [WordList] {
  let ids = Set(lists.map(\.id))
  return lists + officialLists(entries).filter { !ids.contains($0.id) }
}

/// Whether the tour is shown: nothing saved on this device yet, and the tour not closed (shouldWelcome).
public func shouldWelcome(revision: Int?, dismissed: Bool) -> Bool {
  revision == 0 && !dismissed
}
