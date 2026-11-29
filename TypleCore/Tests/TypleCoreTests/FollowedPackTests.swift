import XCTest
@testable import TypleCore

/// typle-r's tests/followedPacks.test.cjs (with the fixtures of tests/fixtures/follow), packCatalog.test.cjs and
/// interests.test.cjs.
final class FollowedPackTests: XCTestCase {
  private let now = parseDate("2026-10-26T00:00:00Z")!
  private let nowText = "2026-10-26T00:00:00.000Z"

  func testFixtures() throws {
    let names = try fixtureNames("follow")
    XCTAssertEqual(names.count, 8)
    for name in names {
      let fixture = try JSONDecoder().decode(JSONValue.self, from: fixtureData("follow", name)).object!
      guard case .array(let entries)? = fixture["official"] else { return XCTFail(name) }
      let official = try entries.map(officialPack)
      let input = try library(fixture["library"])
      let expected = try library(fixture["expected"])
      let once = followOfficial(normalizeLibrary(lists: input.lists, packs: input.packs), official: official)
      XCTAssertEqual(once, Library(packs: expected.packs ?? [], lists: expected.lists), name)
      // Applying it again changes nothing.
      XCTAssertEqual(followOfficial(once, official: official), once, name)
      XCTAssertNoThrow(try validateLibrary(once), name)
    }
  }

  private let official: [OfficialPack] = {
    let json = #"""
    [{"catalogId":"go","version":1,"pack":{"id":"go","name":"Go","description":"Go tools","origin":{"catalogId":"go","version":1},"createdAt":"2026-01-01T00:00:00.000Z"},
      "lists":[{"id":"b","name":"Beta","packId":"go","words":[{"display":"b","input":"b","annotation":""}],"records":[],"createdAt":"2026-01-01T00:00:00.000Z"},
               {"id":"a","name":"Alpha","levels":["基本"],"packId":"go","words":[{"display":"a","input":"a","annotation":""}],"records":[],"createdAt":"2026-01-01T00:00:00.000Z"}]}]
    """#
    return try! JSONDecoder().decode([OfficialPack].self, from: Data(json.utf8))
  }()
  private let ids = NewPackIds(pack: "new-pack", lists: ["new-b", "new-a"])

  func testFollowPackAddsTheOfficialPackAtTheEnd() throws {
    let result = try followPack(.empty, official: official, catalogId: "go", ids: ids, now: now)
    XCTAssertEqual(result.packs.count, 1)
    XCTAssertEqual(result.packs[0].origin, PackOrigin(catalogId: "go", version: 1, followed: true))
    XCTAssertEqual([result.packs[0].id, result.packs[0].name, result.packs[0].description, result.packs[0].createdAt], ["new-pack", "Go", "Go tools", nowText])
    XCTAssertEqual(result.lists.map { [$0.id, $0.origin?.listId ?? "", $0.packId ?? "", $0.name] },
                   [["new-b", "b", "new-pack", "Beta"], ["new-a", "a", "new-pack", "Alpha"]])
    XCTAssertEqual(result.lists[1].levels, ["基本"])
    XCTAssertTrue(result.lists.allSatisfy { $0.records.isEmpty && $0.createdAt == nowText })
    XCTAssertTrue(isFollowed(result.packs[0]))
    XCTAssertNoThrow(try validateLibrary(result))
    XCTAssertEqual(followOfficial(result, official: official), result)
    // Without ids given, the lists are `<pack id>:<official list id>`.
    let named = try followPack(.empty, official: official, catalogId: "go", now: now, newId: { "f" })
    XCTAssertEqual(named.lists.map(\.id), ["f:b", "f:a"])
  }

  func testAFollowedListTakesTheHandwritingMarkOfItsOfficialList() throws {
    var marked = official
    marked[0].lists[0].writing = WritingMark(language: .zhHans)
    let result = try followPack(.empty, official: marked, catalogId: "go", ids: ids, now: now)
    XCTAssertEqual(result.lists.map(\.writing), [WritingMark(language: .zhHans), nil])
    XCTAssertEqual(followOfficial(result, official: marked), result)
    var stale = result
    stale.lists = result.lists.map { item in var item = item; item.writing = WritingMark(language: .en); return item }
    XCTAssertEqual(followOfficial(stale, official: marked), result)
  }

  func testFollowPackNumbersATakenNameAndRefusesAnUnknownPack() throws {
    let result = try followPack(Library(packs: [WordPack(id: "mine", name: "go", createdAt: stamp)], lists: [list("l", "L", "mine")]),
                                official: official, catalogId: "go", ids: ids, now: now)
    XCTAssertEqual(result.packs.map(\.name), ["go", "Go（2）"])
    XCTAssertEqual(result.lists[0].id, "l")
    XCTAssertNoThrow(try validateLibrary(result))
    XCTAssertEqual(thrownKey { try followPack(.empty, official: self.official, catalogId: "rust", ids: self.ids, now: self.now) }, "packDeleted")
  }

  func testFollowedPacksAreSavedWithoutTheirWords() throws {
    let entry = officialPacks()[0]
    let library = try followPack(Library(packs: [pack("p", "P")], lists: [list("mine", "Mine", "p", words: words("a"))]), catalogId: entry.catalogId,
                                 ids: NewPackIds(pack: "f", lists: entry.lists.indices.map { "f-\($0)" }))
    let slim = withoutFollowedWords(library)
    for item in slim.lists { XCTAssertEqual(item.words.isEmpty, item.packId == "f", item.id) }
    XCTAssertEqual(followOfficial(slim), followOfficial(library))
  }

  // tests/packCatalog.test.cjs
  func testFollowOfficialPacksOfTheCatalog() throws {
    let entries = officialPacks()
    XCTAssertEqual(entries.count, 80)
    let first = entries[0], second = entries[1], third = entries[2]
    func idsFor(_ entry: OfficialPack, _ prefix: String) -> NewPackIds { NewPackIds(pack: prefix, lists: entry.lists.indices.map { "\(prefix)-\($0)" }) }
    XCTAssertTrue(catalogEntries(.empty).allSatisfy { !$0.followed })
    var lib = try followPack(.empty, catalogId: second.catalogId, ids: idsFor(second, "f2"), now: now)
    let followed = Dictionary(uniqueKeysWithValues: catalogEntries(lib).map { ($0.entry.catalogId, $0.followed) })
    XCTAssertEqual([followed[first.catalogId], followed[second.catalogId], followed[third.catalogId]], [false, true, false])
    XCTAssertEqual(catalogEntries(lib).map(\.entry.catalogId), entries.map(\.catalogId))
    lib = try deletePack(lib, packId: "f2")
    XCTAssertTrue(catalogEntries(lib).allSatisfy { !$0.followed })

    // The pack comes last, followed, with the official lists and no records.
    let next = try followPack(.empty, catalogId: first.catalogId, ids: idsFor(first, "back"), now: now)
    XCTAssertNoThrow(try validateLibrary(next))
    XCTAssertEqual(next.packs.last, WordPack(id: "back", name: first.pack.name, createdAt: nowText, description: first.pack.description, category: first.pack.category,
                                             tags: first.pack.tags, origin: PackOrigin(catalogId: first.catalogId, version: 1)))
    XCTAssertEqual(next.lists.map(\.id), idsFor(first, "back").lists)
    for (n, item) in next.lists.enumerated() {
      let source = first.lists[n]
      XCTAssertEqual(item.name, source.name)
      XCTAssertEqual(item.levels, source.levels)
      XCTAssertEqual(item.words, source.words)
      XCTAssertEqual(item.origin, ListOrigin(listId: source.id))
    }
    // A second follow of the same pack is numbered; a full library of own lists still has room; the follow limit has none.
    XCTAssertEqual(try followPack(next, catalogId: first.catalogId, ids: idsFor(first, "again"), now: now).packs.last?.name, "\(first.pack.name)（2）")
    let filler = Library(packs: next.packs + [pack("f", "Filler")], lists: next.lists + (0..<maxLists).map { list("f\($0)", "F\($0)", "f", words: words("a")) })
    XCTAssertEqual(try followPack(filler, catalogId: first.catalogId, ids: idsFor(first, "room"), now: now).packs.last?.id, "room")
    let many = Library(packs: next.packs + (0..<(maxFollowedPacks - 1)).map { pack("p\($0)", "P\($0)", origin: PackOrigin(catalogId: "c\($0)", version: 1)) }, lists: next.lists)
    XCTAssertEqual(thrownKey { try followPack(many, catalogId: first.catalogId, ids: idsFor(first, "over"), now: self.now) }, "followLimit")
  }

  func testApplyCatalogChoices() throws {
    let entries = officialPacks()
    let first = entries[0], second = entries[1], third = entries[2]
    func idsFor(_ entry: OfficialPack, _ prefix: String) -> NewPackIds { NewPackIds(pack: prefix, lists: entry.lists.indices.map { "\(prefix)-\($0)" }) }
    var lib = try followPack(.empty, catalogId: first.catalogId, ids: idsFor(first, "a"), now: now)
    lib = try followPack(lib, catalogId: third.catalogId, ids: idsFor(third, "c"), now: now)
    lib.packs.append(pack("own", "Own"))
    lib.lists.append(list("own-l", "Own list", "own", words: words("a")))
    let choices = [CatalogChoice(catalogId: first.catalogId, follow: true), CatalogChoice(catalogId: second.catalogId, follow: true),
                   CatalogChoice(catalogId: third.catalogId, follow: false)]
    let next = try applyCatalogChoices(lib, choices, ids: { idsFor($0, "n-\($0.catalogId)") }, now: now)
    XCTAssertNoThrow(try validateLibrary(next))
    let followed = Dictionary(uniqueKeysWithValues: catalogEntries(next).map { ($0.entry.catalogId, $0.followed) })
    XCTAssertEqual([followed[first.catalogId], followed[second.catalogId], followed[third.catalogId]], [true, true, false])
    XCTAssertEqual(next.packs.map(\.id), ["a", "own", "n-\(second.catalogId)"])
    XCTAssertTrue(next.lists.allSatisfy { $0.packId != "c" })
    XCTAssertEqual(try applyCatalogChoices(next, [choices[1], choices[2]], ids: { idsFor($0, "x-\($0.catalogId)") }, now: now), next)
    XCTAssertEqual(try applyCatalogChoices(.empty, [], now: now), .empty)
  }

  // tests/interests.test.cjs
  func testInterestOptionsFollowTheSpecTable() {
    XCTAssertEqual(interestOptions.map { "\($0.id) \($0.category)" }, ["language 語学", "programming プログラミング"])
    XCTAssertEqual(interestOptions[0].children.map(\.id), ["zh", "ru", "ko", "en", "es", "fr", "de", "cs", "ja"].map { "language/\($0)" })
    XCTAssertEqual(interestOptions[1].children.map(\.tag), ["Go", "Kotlin", "Java", "TypeScript", "PHP", "Ruby", "SQL", "Linux", "Vim", "テスト", "Node.js", "シェル", "クラウド"])
  }

  func testMatchesInterests() {
    XCTAssertTrue(matchesInterests(category: "語学", tags: ["中国語"], ["language"]))
    XCTAssertFalse(matchesInterests(category: "プログラミング", tags: ["Go"], ["language"]))
    XCTAssertTrue(matchesInterests(category: " 語学 ", tags: nil, ["language"]))
    let both = ["language", "language/zh"]
    XCTAssertTrue(matchesInterests(category: "語学", tags: ["中国語"], both))
    XCTAssertFalse(matchesInterests(category: "語学", tags: nil, both))
    XCTAssertFalse(matchesInterests(category: "語学", tags: ["ロシア語"], both))
    XCTAssertFalse(matchesInterests(category: "プログラミング", tags: ["中国語"], both))
    XCTAssertTrue(matchesInterests(category: "プログラミング", tags: ["go"], ["programming", "programming/go"]))
    XCTAssertTrue(matchesInterests(category: "プログラミング", tags: [" GO "], ["programming", "programming/go"]))
    XCTAssertTrue(matchesInterests(category: "プログラミング", tags: ["Go"], ["language", "programming"]))
    XCTAssertFalse(matchesInterests(category: "プログラミング", tags: ["Go"], []))
    XCTAssertFalse(matchesInterests(category: "プログラミング", tags: ["Go"], ["x/y"]))
    XCTAssertFalse(matchesInterests(category: nil, tags: nil, ["language"]))
  }

  func testToggleAndNormalizeInterests() {
    XCTAssertEqual(toggleInterest([], "language"), ["language"])
    XCTAssertEqual(toggleInterest(["language"], "language/ru"), ["language", "language/ru"])
    XCTAssertEqual(toggleInterest(["language", "language/ru"], "language/ru"), ["language"])
    XCTAssertEqual(toggleInterest(["language"], "language"), [])
    XCTAssertEqual(toggleInterest(["language", "language/ru", "programming"], "language"), ["programming"])
    XCTAssertEqual(toggleInterest([], "language/ru"), [])
    XCTAssertEqual(toggleInterest(["programming"], "language/ru"), ["programming"])
    XCTAssertEqual(toggleInterest(["x/y"], "language"), ["language", "x/y"])
    XCTAssertEqual(toggleInterest(["language", "x/y"], "language"), ["x/y"])
    XCTAssertEqual(toggleInterest(["programming", "x/y"], "language"), ["language", "programming", "x/y"])
    XCTAssertEqual(normalizeInterests(["programming/go", "z", "language/ru", "language", "programming", "a", "z", "language"]),
                   ["language", "language/ru", "programming", "programming/go", "z", "a"])
  }

  func testDecodeInterests() throws {
    XCTAssertEqual(try decodeInterests(nil), defaultInterests)
    XCTAssertEqual(try decodeInterests([]), [])
    XCTAssertEqual(try decodeInterests(["language", "x"]), ["language", "x"])
    XCTAssertEqual(try decodeInterests((0..<50).map { "i\($0)" }).count, 50)
    XCTAssertEqual(try decodeInterests([String(repeating: "a", count: 50)]).count, 1)
    for bad in [(0..<51).map { "i\($0)" }, [String(repeating: "a", count: 51)], ["a", "a"], [""]] {
      XCTAssertEqual(thrownKey { try decodeInterests(bad) }, "savedDataCorrupted")
    }
  }

  func testTheDefaultInterestsAreEveryOptionAndEveryOfficialPackFitsThem() throws {
    XCTAssertEqual(defaultInterests, interestOptions.flatMap { [$0.id] + $0.children.map(\.id) })
    let url = try XCTUnwrap(Bundle.module.url(forResource: "default-interests", withExtension: "json", subdirectory: "Fixtures"))
    XCTAssertEqual(defaultInterests, try JSONDecoder().decode([String].self, from: Data(contentsOf: url)))
    for entry in officialPacks() {
      XCTAssertTrue(matchesInterests(category: entry.pack.category, tags: entry.pack.tags, defaultInterests), entry.pack.name)
    }
  }
}
