import XCTest
@testable import TypleCore

/// typle-r's tests/wordPacks.test.cjs, with the fixtures of tests/fixtures/packs.
final class WordPackTests: XCTestCase {
  func testFixtures() throws {
    let names = try fixtureNames("packs")
    XCTAssertGreaterThan(names.count, 10)
    for name in names {
      let fixture = try JSONDecoder().decode(JSONValue.self, from: fixtureData("packs", name)).object!
      let input = try library(.object(["lists": fixture["lists"]!, "packs": fixture["packs"] ?? .null]))
      let expected = try library(fixture["expected"])
      let result = normalizeLibrary(lists: input.lists, packs: input.packs)
      XCTAssertEqual(result, Library(packs: expected.packs ?? [], lists: expected.lists), name)
      XCTAssertNoThrow(try validateLibrary(result), name)
      // Applying it again changes nothing.
      XCTAssertEqual(normalizeLibrary(lists: result.lists, packs: result.packs), result, name)
    }
  }

  func testPacksKeepFieldsTypleDoesNotKnowAndRefuseWrongShapes() throws {
    let pack = #"{"id":"p","name":"P","createdAt":"2026-10-01T00:00:00.000Z","future":1}"#
    let decoded = try JSONDecoder().decode([WordPack].self, from: Data("[\(pack)]".utf8))
    XCTAssertEqual(decoded[0].extra, ["future": .number(1)])
    let again = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(decoded[0]))
    XCTAssertEqual(again, try JSONDecoder().decode(JSONValue.self, from: Data(pack.utf8)))
    for bad in [#"{"id":1,"name":"P","createdAt":"x"}"#, #"{"id":"p","name":"P","createdAt":"x","tags":"x"}"#, #"{"id":"","name":"P","createdAt":"x"}"#,
                #"{"id":"p","name":"P","createdAt":"x","category":null}"#, #"{"id":"p","name":"P","createdAt":"x","origin":{"catalogId":"c"}}"#] {
      XCTAssertThrowsError(try JSONDecoder().decode(WordPack.self, from: Data(bad.utf8)), bad)
    }
  }

  func testPackFieldsSavedAsNullAreReadAsLeftOut() throws {
    func read(_ text: String) throws -> WordPack { try JSONDecoder().decode(WordPack.self, from: Data(text.utf8)) }
    let base = #""id":"p","name":"P","createdAt":"2026-09-06""#
    XCTAssertEqual(try read("{\(base),\"description\":null,\"tags\":[\"t\"]}"), try read("{\(base),\"tags\":[\"t\"]}"))
    XCTAssertEqual(try read("{\(base),\"description\":\"d\",\"tags\":null}"), try read("{\(base),\"description\":\"d\"}"))
    XCTAssertEqual(try read("{\(base),\"origin\":{\"catalogId\":\"c\",\"version\":1,\"followed\":null}}").origin,
                   PackOrigin(catalogId: "c", version: 1, followed: false))
    for followed in ["false", "\"yes\"", "1"] {
      XCTAssertThrowsError(try read("{\(base),\"origin\":{\"catalogId\":\"c\",\"version\":1,\"followed\":\(followed)}}"), followed)
    }
    XCTAssertTrue(try read("{\(base),\"origin\":{\"catalogId\":\"c\",\"version\":1,\"followed\":true}}").isFollowed)
  }

  func testValidateLibraryRefusesWhatASaveMustNotContain() throws {
    let one = list("a", "a", "p")
    let p = pack("p", "P")
    XCTAssertNoThrow(try validateLibrary(Library(packs: [p], lists: [one])))
    var labelled = [one, one, one]
    labelled[0].group = "g"
    labelled[1].category = "c"
    labelled[2].tags = ["t"]
    var bare = one
    bare.packId = nil
    let cases: [(String, Library)] = [
      ("a list in a pack that does not exist", Library(packs: [p, pack("q", "Q")], lists: [list("a", "a", "r"), list("b", "b", "q"), list("c", "c", "p")])),
      ("a list without a packId", Library(packs: [p], lists: [one, { var b = bare; b.id = "b"; b.name = "b"; return b }()])),
      ("a pack without lists", Library(packs: [p, pack("q", "Q")], lists: [one])),
      ("two packs with one name", Library(packs: [p, pack("q", " p ")], lists: [one, list("b", "b", "q")])),
      ("two packs with one id", Library(packs: [p, pack("p", "Q")], lists: [one])),
      ("a blank pack name", Library(packs: [pack("p", " ")], lists: [one])),
      ("a pack name over the limit", Library(packs: [pack("p", String(repeating: "n", count: 201))], lists: [one])),
      ("a description over the limit", Library(packs: [pack("p", "P", description: String(repeating: "d", count: 501))], lists: [one])),
      ("a category over the limit", Library(packs: [pack("p", "P", category: String(repeating: "c", count: 51))], lists: [one])),
      ("a tag over the limit", Library(packs: [pack("p", "P", tags: [String(repeating: "t", count: 51)])], lists: [one])),
      ("more tags than the limit", Library(packs: [pack("p", "P", tags: (0..<21).map { "t\($0)" })], lists: [one])),
      ("a list name repeated in a pack", Library(packs: [p], lists: [one, list("b", "A", "p")])),
      ("a list with a group", Library(packs: [p], lists: [labelled[0]])),
      ("a list with a category", Library(packs: [p], lists: [labelled[1]])),
      ("a list with tags", Library(packs: [p], lists: [labelled[2]])),
    ]
    for (reason, library) in cases { XCTAssertEqual(thrownKey { try validateLibrary(library) }, "invalidWorkspace", reason) }
    // Packs have no limit of their own: every pack has a list, so the list limit bounds them.
    XCTAssertNoThrow(try validateLibrary(Library(packs: (0..<151).map { pack("p\($0)", "P\($0)") }, lists: (0..<151).map { list("l\($0)", "l\($0)", "p\($0)") })))
  }

  func testValidateLibraryRefusesOverlappingLevelsAsLevelsConflict() {
    let packs = [pack("p", "P"), pack("q", "Q")]
    let z = list("z", "z", "q")
    XCTAssertEqual(thrownKey { try validateLibrary(Library(packs: packs, lists: [list("a", "a", "p", levels: ["初級"]), list("b", "b", "p", levels: ["初級"]), z])) }, "levelsConflict")
    XCTAssertEqual(thrownKey { try validateLibrary(Library(packs: packs, lists: [list("a", "初級", "p"), list("b", "b", "p", levels: ["初級"]), z])) }, "levelsConflict")
    // Paths are compared as they are, and only within a pack.
    XCTAssertNoThrow(try validateLibrary(Library(packs: packs, lists: [list("a", "a", "p", levels: ["初級"]), list("b", "b", "p", levels: ["初級 "]),
                                                                       list("c", "c", "p", levels: ["中級"]), list("e", "e", "q", levels: ["初級"])])))
  }

  func testValidateLibraryRefusesMoreThanOneLevel() {
    let packs = [pack("p", "P")]
    XCTAssertEqual(thrownKey { try validateLibrary(Library(packs: packs, lists: [list("a", "a", "p", levels: ["基本", "初級"])])) }, "tooManyLevels")
    XCTAssertEqual(thrownKey { try validateLibrary(Library(packs: packs, lists: [list("a", "a", "p", levels: ["基本", "基本"])])) }, "tooManyLevels")
    XCTAssertNoThrow(try validateLibrary(Library(packs: packs, lists: [list("a", "a", "p", levels: ["基本・初級"])])))
  }

  func testSeveralLevelsAreJoinedIntoOneWithinTheLimit() {
    let packs = [pack("p", "P")]
    func levels(_ items: WordList...) -> [[String]?] { normalizeLibrary(lists: items, packs: packs).lists.map(\.levels) }
    let a = String(repeating: "a", count: 50), a48 = String(repeating: "a", count: 48)
    XCTAssertEqual(levels(list("a", "a", "p", levels: ["基本", "初級"])), [["基本・初級"]])
    XCTAssertEqual(levels(list("a", "a", "p", levels: [" 基本 ", "", "基本"])), [["基本・基本"]])
    XCTAssertEqual(levels(list("a", "a", "p", levels: [" ", ""])), [nil])
    XCTAssertEqual(levels(list("a", "a", "p", levels: [a, "b"])), [[a]])
    XCTAssertEqual(levels(list("a", "a", "p", levels: [a48, " b c "])), [["\(a48)・b"]])
    XCTAssertEqual(levels(list("a", "a", "p", levels: [a48, "😀"])), [[a48]])
    XCTAssertEqual(levels(list("a", "a", "p", levels: ["・基本・ ", " ・ ", "初級・"])), [["基本・初級"]])
    XCTAssertEqual(levels(list("a", "a", "p", levels: ["・", " "])), [nil])
    XCTAssertEqual(levels(list("a", "a", "p", levels: [" 基本 "])), [[" 基本 "]])
    XCTAssertEqual(levels(list("a", "a", "p", levels: ["基本・初級"]), list("b", "b", "p", levels: ["基本", "初級"])), [["基本・初級"], ["基本・初級（2）"]])
  }

  func testALevelWithANumberStaysWithinItsLimit() throws {
    let lists = (0..<12).map { list("l\($0)", "l\($0)", "p", levels: [String(repeating: "a", count: 50)]) }
    let result = normalizeLibrary(lists: lists, packs: [pack("p", "P")])
    XCTAssertEqual(result.lists[11].levels?[0], String(repeating: "a", count: 46) + "（12）")
    XCTAssertTrue(result.lists.allSatisfy { ($0.levels?[0].jsLength ?? 0) <= 50 })
    XCTAssertNoThrow(try validateLibrary(result))
  }

  func testMoreListsThanTheLimitConvertToOneListPacks() throws {
    let library = normalizeLibrary(lists: (0..<151).map { list("l\($0)", "l\($0)", nil) }, packs: nil)
    XCTAssertEqual(library.packs.count, 151)
    XCTAssertNoThrow(try validateLibrary(library))
  }

  func testImportedLevel() {
    XCTAssertEqual(importedLevel(["基本", " 初級 "]), "基本・初級")
    XCTAssertEqual(importedLevel([" ・基本 ", ""]), "・基本")
    XCTAssertNil(importedLevel(["", " "]))
    XCTAssertNil(importedLevel(nil))
  }

  private let shared = Library(
    packs: [pack("p", "Linux", category: "プログラミング", tags: ["Linux"]), pack("q", "Solo")],
    lists: [list("a", "a", "p", levels: ["基本"]), list("b", "b", "p"), list("s", "Solo", "q")])

  func testViewListsGivesPackLabelsAndAGroupOnlyInAPackOfTwoOrMore() {
    let view = viewLists(shared)
    XCTAssertEqual([view[0].group, view[0].category, view[0].packId], ["Linux", "プログラミング", "p"])
    XCTAssertEqual(view[0].tags, ["Linux"])
    XCTAssertNil(view[2].group)
    XCTAssertNil(view[2].category)
    XCTAssertNil(view[2].tags)
    XCTAssertNil(shared.lists[0].group)
  }

  func testViewListsGivesAListWithLevelsItsGroupWhenAlone() {
    let solo = Library(packs: [pack("p", "Linux"), pack("q", "Plain")], lists: [list("a", "a", "p", levels: ["基本"]), list("b", "b", "q")])
    let view = viewLists(solo)
    XCTAssertEqual(view[0].group, "Linux")
    XCTAssertNil(view[1].group)
    XCTAssertEqual(applyListChange(solo, view), solo)
  }

  func testApplyListChangePutsEditsBackIntoThePacks() throws {
    let view = viewLists(shared)
    var next = applyListChange(shared, view.map { item in var item = item; if item.id == "b" { item.tags = ["Linux", "zsh"] }; return item })
    XCTAssertEqual(next.packs[0].tags, ["Linux", "zsh"])
    XCTAssertFalse(next.lists.contains { $0.tags != nil || $0.group != nil || $0.category != nil })
    // A new list without a packId gets a pack of its own.
    next = applyListChange(shared, view + [WordList(id: "n", name: "New", words: words("ls"), createdAt: stamp, category: "X")])
    XCTAssertEqual(next.packs.last, WordPack(id: "pack-n", name: "New", createdAt: stamp, category: "X"))
    // A pack of one list follows the list's rename.
    next = applyListChange(shared, view.map { item in var item = item; if item.id == "s" { item.name = "Renamed" }; return item })
    XCTAssertEqual(next.packs[1].name, "Renamed")
    next = applyListChange(shared, view.map { item in var item = item; if item.id == "a" { item.name = "a2" }; return item })
    XCTAssertEqual(next.packs[0].name, "Linux")
    // Deleting the last list deletes the pack.
    next = applyListChange(shared, view.filter { $0.id != "s" })
    XCTAssertEqual(next.packs.map(\.id), ["p"])
    XCTAssertNoThrow(try validateLibrary(next))
  }

  func testApplyListChangeLeavesAnUnchangedViewAndClearsDroppedLabels() throws {
    XCTAssertEqual(applyListChange(shared, viewLists(shared)), shared)
    var next = applyListChange(shared, viewLists(shared).filter { $0.id != "b" }.map { item in
      var item = item
      if item.id == "a" { item.category = " "; item.tags = [] }
      return item
    })
    XCTAssertNil(next.packs[0].category)
    XCTAssertNil(next.packs[0].tags)
    next = applyListChange(shared, viewLists(shared).map { item in
      var item = item
      if item.id == "b" { item.category = nil; item.tags = nil }
      return item
    })
    XCTAssertNil(next.packs[0].category)
    XCTAssertNil(next.packs[0].tags)
    XCTAssertNoThrow(try validateLibrary(next))
  }
}

final class PackLabelTests: XCTestCase {
  func testLabelsCountEachNameOnceIgnoringCaseInNumericOrder() {
    let packs = [pack("a", "A", category: "語学", tags: ["Go", "v10"]), pack("b", "B", category: " 語学 ", tags: ["go", "v9"]),
                 pack("c", "C"), pack("d", "D", category: "")]
    let labels = packLabels(packs, locale: Locale(identifier: "ja"))
    XCTAssertEqual(labels.categories, [LabelCount(name: "語学", count: 2)])
    XCTAssertEqual(labels.tags, [LabelCount(name: "Go", count: 2), LabelCount(name: "v9", count: 1), LabelCount(name: "v10", count: 1)])
    XCTAssertEqual(labels.uncategorized, 2)
  }
}
