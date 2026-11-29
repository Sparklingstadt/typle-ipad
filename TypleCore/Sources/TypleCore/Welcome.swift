import Foundation

// The first-visit tour (src/lib/welcome.ts in typle-r, v2.61.0 and v2.65.0): pick interests (Interests.swift), follow an
// entry pack for each, start practice.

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
      if let catalogId = welcomePackIds[child.id], interests.contains(child.id), !wanted.contains(catalogId) { wanted.append(catalogId) }
    }
  }
  return wanted.compactMap { catalogId in official.first { $0.catalogId == catalogId } }
}

public func hasChildInterest(_ interests: [String]) -> Bool {
  interestOptions.contains { option in option.children.contains { interests.contains($0.id) } }
}

/// The tour shows parents as headings: picking a child picks its parent, and dropping the last child drops the parent.
/// (toggleInterest, for the interests screen, wants the parent picked first.)
public func toggleWelcomeInterest(_ interests: [String], _ childId: String) -> [String] {
  guard let option = interestOptions.first(where: { $0.children.contains { $0.id == childId } }) else { return interests }
  if !interests.contains(childId) { return normalizeInterests(interests + [option.id, childId]) }
  let rest = interests.filter { $0 != childId }
  let keepsChild = option.children.contains { rest.contains($0.id) }
  return normalizeInterests(keepsChild ? rest : rest.filter { $0 != option.id })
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
/// A device that has saved nothing follows them (startingLibrary), for someone who closed the tour.
public let starterCatalogIds = ["pack-english-basic-words", "pack-0b27f311-38aa-40aa-9c29-ea17e374e1fe", "pack-chinese-hsk5-words-1"]

public func starterPacks(official: [OfficialPack] = officialPacks()) -> [OfficialPack] {
  starterCatalogIds.compactMap { catalogId in official.first { $0.catalogId == catalogId } }
}

/// The library after following the chosen official packs at the end, in the order given; a pack the library follows
/// already stays as it is.
public func followOfficialPacks(_ library: Library, _ entries: [OfficialPack], official: [OfficialPack] = officialPacks(), now: Date = Date(),
                                newId: @escaping () -> String = randomId) throws -> Library {
  try applyCatalogChoices(library, official: official, entries.map { CatalogChoice(catalogId: $0.catalogId, follow: true) },
                          ids: { followIds($0, packId: newId()) }, now: now)
}

/// Whether the tour is shown: nothing saved on this device yet, and the tour not closed (shouldWelcome).
public func shouldWelcome(revision: Int?, dismissed: Bool) -> Bool {
  revision == 0 && !dismissed
}
