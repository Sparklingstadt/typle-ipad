import XCTest
@testable import TypleCore

/// typle-r's tests/packEditing.test.cjs, with packOverview, packPractice and practiceView.
final class PackEditingTests: XCTestCase {
  private func library() -> Library {
    Library(packs: [pack("p", "Linux", category: "プログラミング", tags: ["Linux"]), pack("q", "Go")],
            lists: [list("a", "基本", "p", words: words("ls", "cat"), records: [StoredRecord(time: 5, date: "2026-10-05T00:00:00.000Z")], createdAt: "2026-09-01T00:00:00.000Z"),
                    list("g", "基本", "q", words: words("go")),
                    list("b", "応用", "p", words: words("grep"))])
  }

  private func ids(_ library: Library) -> [String] { library.lists.map(\.id) }
  private func input(_ id: String, _ name: String, words: [Word] = words("x"), levels: [String]? = nil, writing: WritingMark? = nil) -> WordList {
    WordList(id: id, name: name, words: words, createdAt: stamp, levels: levels, writing: writing)
  }

  func testPackOverviewsGiveEachPackItsListsWithTotals() {
    let overviews = packOverviews(library())
    let p = overviews[0], q = overviews[1]
    XCTAssertEqual(p.lists.map(\.list.id), ["a", "b"])
    XCTAssertEqual([p.position, p.wordCount, p.practiceCount, p.practicedListCount], [0, 3, 1, 1])
    XCTAssertEqual(p.lastPracticed, parseDate("2026-10-05T00:00:00.000Z")!.timeIntervalSince1970 * 1000)
    XCTAssertEqual(p.lists[0].list.category, "プログラミング")
    XCTAssertEqual([q.position, q.practiceCount, q.practicedListCount], [1, 0, 0])
    XCTAssertNil(q.lastPracticed)
  }

  func testAPackIsFoundByItsNameLabelsListNamesAndWords() {
    let p = packOverviews(library())[0]
    for query in ["linux", "プログラ", "応用", "GREP", " cat ", ""] { XCTAssertTrue(matchesPackQuery(p, query), query) }
    XCTAssertFalse(matchesPackQuery(p, "go"))
    XCTAssertEqual(matchingListIds(p, "応用"), ["b"])
    XCTAssertEqual(matchingListIds(p, "cat"), ["a"])
    XCTAssertEqual(matchingListIds(p, "linux"), [])
    XCTAssertEqual(matchingListIds(p, ""), [])
  }

  func testCreatePackFromListsMovesTheListsIntoANewPack() throws {
    let next = try createPackFromLists(library(), PackInput(name: " New ", description: " ", category: " c ", tags: ["t", "T"]), listIds: ["g", "b", "g"],
                                       packId: "pn", now: parseDate("2026-10-02T00:00:00Z")!)
    XCTAssertNoThrow(try validateLibrary(next))
    XCTAssertEqual(next.packs.map(\.id), ["p", "pn"])
    XCTAssertEqual(next.packs.last, WordPack(id: "pn", name: "New", createdAt: "2026-10-02T00:00:00.000Z", category: "c", tags: ["t"]))
    XCTAssertEqual(next.lists.map { [$0.id, $0.packId ?? ""] }, [["a", "p"], ["g", "pn"], ["b", "pn"]])
    XCTAssertEqual(next.lists[1].words, words("go"))
    // Moving lists makes no new list, so a full library can still make a pack.
    let full = Library(packs: (0..<maxLists).map { pack("p\($0)", "P\($0)") }, lists: (0..<maxLists).map { list("l\($0)", "l\($0)", "p\($0)") })
    XCTAssertEqual(try createPackFromLists(full, PackInput(name: "N"), listIds: ["l0", "l1"], packId: "pn").packs.count, maxLists - 1)
  }

  func testCreatePackFromListsRefusesWhatItCannotDo() {
    XCTAssertEqual(thrownKey { try createPackFromLists(library(), PackInput(name: " linux "), listIds: ["g"], packId: "pn") }, "packNameDuplicate")
    XCTAssertEqual(thrownKey { try createPackFromLists(library(), PackInput(name: " "), listIds: ["g"], packId: "pn") }, "packNameRequired")
    XCTAssertEqual(thrownKey { try createPackFromLists(library(), PackInput(name: "N"), listIds: [], packId: "pn") }, "packListsRequired")
    XCTAssertEqual(thrownKey { try createPackFromLists(library(), PackInput(name: "N"), listIds: ["zz"], packId: "pn") }, "listDeleted")
    XCTAssertEqual(thrownKey { try createPackFromLists(library(), PackInput(name: "N"), listIds: ["a", "g"], packId: "pn") }, "listNameDuplicate")
    var levelled = library()
    levelled.lists[2].levels = ["初級"]
    levelled.lists[1].name = "Go"
    levelled.lists[1].levels = ["初級"]
    XCTAssertEqual(thrownKey { try createPackFromLists(levelled, PackInput(name: "N"), listIds: ["b", "g"], packId: "pn") }, "levelsConflict")
    var followed = library()
    followed.packs[1].origin = PackOrigin(catalogId: "q", version: 1)
    XCTAssertEqual(thrownKey { try createPackFromLists(followed, PackInput(name: "N"), listIds: ["g"], packId: "pn") }, "packFollowed")
  }

  func testUpdatePack() throws {
    let next = try updatePack(library(), packId: "p", PackInput(name: "Linux2", description: "d", category: "", tags: ["x"]))
    XCTAssertEqual(next.packs[0], WordPack(id: "p", name: "Linux2", createdAt: stamp, description: "d", tags: ["x"]))
    XCTAssertNil(try updatePack(next, packId: "p", PackInput(name: "Linux2", description: "")).packs[0].description)
    XCTAssertEqual(try updatePack(library(), packId: "p", PackInput(name: "LINUX")).packs[0].name, "LINUX")
    XCTAssertEqual(thrownKey { try updatePack(self.library(), packId: "p", PackInput(name: " go ")) }, "packNameDuplicate")
    XCTAssertEqual(thrownKey { try updatePack(self.library(), packId: "p", PackInput(name: "")) }, "packNameRequired")
    XCTAssertEqual(thrownKey { try updatePack(self.library(), packId: "p", PackInput(name: "N", description: String(repeating: "d", count: 501))) }, "invalidWorkspace")
    XCTAssertEqual(thrownKey { try updatePack(self.library(), packId: "zz", PackInput(name: "N")) }, "packDeleted")
  }

  func testReorderPackLists() throws {
    XCTAssertEqual(ids(try reorderPackLists(library(), packId: "p", ["b", "a"])), ["b", "g", "a"])
    XCTAssertEqual(thrownKey { try reorderPackLists(self.library(), packId: "zz", []) }, "packDeleted")
    XCTAssertEqual(ids(try reorderPackLists(library(), packId: "p", ["x", "b", "g", "a"])), ["b", "g", "a"])
    XCTAssertEqual(ids(try reorderPackLists(library(), packId: "p", ["b", "b", "a"])), ["b", "g", "a"])
    var more = library()
    more.lists.append(list("c", "発展", "p"))
    XCTAssertEqual(ids(try reorderPackLists(more, packId: "p", ["b"])), ["b", "g", "a", "c"])
    XCTAssertEqual(ids(try reorderPackLists(more, packId: "p", ["c", "x"])), ["c", "g", "a", "b"])
    XCTAssertEqual(ids(try reorderPackLists(more, packId: "p", [])), ["a", "g", "b", "c"])
  }

  func testDeletePack() throws {
    let next = try deletePack(library(), packId: "p")
    XCTAssertEqual(next.packs.map(\.id), ["q"])
    XCTAssertEqual(ids(next), ["g"])
    XCTAssertEqual(thrownKey { try deletePack(self.library(), packId: "zz") }, "packDeleted")
  }

  func testSaveListInPackEditsInPlace() throws {
    let next = try saveListInPack(library(), input("a", "ls 基本", words: words("new")), packId: "p", editing: true)
    XCTAssertNoThrow(try validateLibrary(next))
    XCTAssertEqual(ids(next), ["a", "g", "b"])
    var expected = library().lists[0]
    expected.name = "ls 基本"
    expected.words = words("new")
    XCTAssertEqual(next.lists[0], expected)
    XCTAssertEqual(next.packs[0], library().packs[0])
    XCTAssertEqual(thrownKey { try saveListInPack(self.library(), self.input("x", "X"), packId: "p", editing: true) }, "listDeleted")
    XCTAssertEqual(thrownKey { try saveListInPack(self.library(), self.input("a", "X"), packId: "zz", editing: true) }, "packDeleted")
    XCTAssertEqual(thrownKey { try saveListInPack(self.library(), self.input("x", "応用"), packId: "p", editing: false) }, "listNameDuplicate")
    XCTAssertEqual(thrownKey { try saveListInPack(self.library(), self.input("x", "X", words: []), packId: "p", editing: false) }, "wordsRequired")
  }

  func testSaveListInPackMovesAListAndDropsAnEmptyPack() throws {
    let moved = try saveListInPack(library(), input("b", "応用"), packId: "q", editing: true)
    XCTAssertEqual(ids(moved), ["a", "g", "b"])
    XCTAssertEqual(moved.lists[2].packId, "q")
    XCTAssertEqual(thrownKey { try saveListInPack(self.library(), self.input("a", "基本"), packId: "q", editing: true) }, "listNameDuplicate")
    let home = try saveListInPack(library(), input("g", "基本2"), packId: "p", editing: true)
    XCTAssertEqual(home.packs.map(\.id), ["p"])
    XCTAssertEqual(ids(home), ["a", "b", "g"])
    let lib = Library(packs: library().packs, lists: [list("a", "A", "p"), list("g", "G", "q"), list("b", "B", "p"), list("h", "H", "q")])
    XCTAssertEqual(ids(try saveListInPack(lib, input("g", "G"), packId: "p", editing: true)), ["a", "b", "g", "h"])
    XCTAssertEqual(ids(try saveListInPack(lib, input("a", "A"), packId: "q", editing: true)), ["g", "b", "h", "a"])
  }

  func testSaveListInPackWithNoPackMakesOneAndTidiesLevels() throws {
    let next = try saveListInPack(library(), input("n", " Rust ", levels: ["", " 初級 "]), packId: nil, editing: false)
    XCTAssertNoThrow(try validateLibrary(next))
    XCTAssertEqual(next.packs.last?.id, "pack-n")
    XCTAssertEqual(next.packs.last?.name, "Rust")
    XCTAssertEqual(next.lists.last?.levels, ["初級"])
    XCTAssertNil(try saveListInPack(library(), input("n", "Rust", levels: [" "]), packId: nil, editing: false).lists.last?.levels)
    XCTAssertEqual(thrownKey { try saveListInPack(self.library(), self.input("n", "Rust", levels: [String(repeating: "x", count: 51)]), packId: nil, editing: false) }, "invalidWorkspace")
    XCTAssertEqual(thrownKey { try saveListInPack(self.library(), self.input("n", "Rust", levels: ["1", "2"]), packId: nil, editing: false) }, "tooManyLevels")
  }

  func testDuplicateListCopiesIntoTheSamePack() throws {
    let lists = library().lists + [list("x", "基本（コピー）", "q")]
    let suffix = { (n: Int) in "（コピー\(n == 1 ? "" : String(n))）" }
    let result = try duplicateList(lists, id: "a", copyId: "c", suffix: suffix)
    XCTAssertEqual(result.copy.packId, "p")
    XCTAssertEqual(result.copy.name, "基本（コピー）")
    XCTAssertEqual(result.lists.last, result.copy)
    XCTAssertEqual(try duplicateList(result.lists, id: "a", copyId: "d", suffix: suffix).copy.name, "基本（コピー2）")
    XCTAssertEqual(try duplicateList([list("a", "A", "p", writing: WritingMark(language: .fr))], id: "a", copyId: "b", suffix: { "（\($0)）" }).copy.writing,
                   WritingMark(language: .fr))
  }

  func testSaveListChecksTheNameOnlyAmongListsOfTheSamePack() throws {
    let lists = library().lists
    XCTAssertEqual(try saveList(lists, list("n", "Go2", "p"), editing: false).count, 4)
    XCTAssertEqual(try saveList(lists, list("n", "応用", "q"), editing: false).count, 4)
    XCTAssertEqual(thrownKey { try saveList(lists, list("n", "応用", "p"), editing: false) }, "listNameDuplicate")
    XCTAssertEqual(thrownKey { try saveList(lists, list("n", "基本", "q"), editing: false) }, "listNameDuplicate")
    XCTAssertEqual(thrownKey { try saveList(lists, list("n", "基本", nil), editing: false) }, "listNameDuplicate")
  }

  func testSaveListInPackRefusesLevelsThatLeaveAListOutOfReach() throws {
    let lib = Library(packs: library().packs, lists: [list("a", "A", "p", levels: ["基本"]), list("b", "応用", "p"), list("g", "G", "q", levels: ["初級"])])
    XCTAssertEqual(thrownKey { try saveListInPack(lib, self.input("n", "N", levels: [" 基本 "]), packId: "p", editing: false) }, "levelsConflict")
    XCTAssertEqual(thrownKey { try saveListInPack(lib, self.input("n", "基本"), packId: "p", editing: false) }, "levelsConflict")
    XCTAssertEqual(thrownKey { try saveListInPack(lib, self.input("n", "N", levels: ["応用"]), packId: "p", editing: false) }, "levelsConflict")
    XCTAssertEqual(thrownKey { try saveListInPack(lib, self.input("g", "G", levels: ["基本"]), packId: "p", editing: true) }, "levelsConflict")
    XCTAssertEqual(try saveListInPack(lib, input("a", "A", levels: ["基本"]), packId: "p", editing: true).lists[0].levels, ["基本"])
    XCTAssertEqual(try saveListInPack(lib, input("n", "N", levels: ["中級"]), packId: "p", editing: false).lists.last?.levels, ["中級"])
    XCTAssertEqual(try saveListInPack(lib, input("n", "N", levels: ["初級 "]), packId: "p", editing: false).lists.count, 4)
    XCTAssertEqual(try saveListInPack(lib, input("n", "N", levels: ["応用"]), packId: "q", editing: false).lists.count, 4)
    XCTAssertEqual(try saveListInPack(lib, input("n", "応用", levels: ["基本"]), packId: nil, editing: false).lists.count, 4)
  }

  func testTidyLevels() throws {
    XCTAssertEqual(thrownKey { try tidyLevels(["基本", "初級"]) as Any }, "tooManyLevels")
    XCTAssertEqual(thrownKey { try tidyLevels(["基本", "基本"]) as Any }, "tooManyLevels")
    XCTAssertEqual(thrownKey { try tidyLevels(["1", "2", "3", "4", "5", "6"]) as Any }, "tooManyLevels")
    XCTAssertEqual(try tidyLevels([" ", " 基本 ", ""]), ["基本"])
    XCTAssertNil(try tidyLevels(["", " "]))
    XCTAssertEqual(thrownKey { try tidyLevels([String(repeating: "x", count: 51)]) as Any }, "invalidWorkspace")
    XCTAssertEqual(thrownKey { try saveListInPack(self.library(), self.input("a", "基本", levels: ["中級1", "A"]), packId: "p", editing: true) }, "tooManyLevels")
  }

  func testTheOfficialPacksHaveNoListsOutOfReach() {
    for entry in officialPacks() {
      let paths = entry.lists.map { ($0.levels ?? []).isEmpty ? [$0.name] : $0.levels! }
      for (i, a) in paths.enumerated() {
        for (j, b) in paths.enumerated() where i != j && a.count <= b.count {
          XCTAssertFalse(pathsOverlap(a, b), "\(entry.pack.name): \(a) / \(b)")
        }
      }
    }
  }

  // Followed official packs: the catalog's to change, so edits are refused (deleting and records still work).
  private let official: OfficialPack = {
    let json = #"{"catalogId":"cat","version":1,"pack":{"id":"cat","name":"公式","createdAt":"2026-10-01T00:00:00.000Z"},"lists":[{"id":"o1","name":"公式1","words":[{"display":"ls","input":"ls","annotation":""}],"createdAt":"2026-10-01T00:00:00.000Z"},{"id":"o2","name":"公式2","words":[{"display":"ls","input":"ls","annotation":""}],"createdAt":"2026-10-01T00:00:00.000Z"}]}"#
    return try! JSONDecoder().decode(OfficialPack.self, from: Data(json.utf8))
  }()

  private func followedLibrary() throws -> Library {
    try followPack(library(), official: [official], catalogId: "cat", ids: NewPackIds(pack: "f", lists: ["fl1", "fl2"]))
  }

  func testEditsToAFollowedPackAreRefused() throws {
    let lib = try followedLibrary()
    XCTAssertEqual(thrownKey { try updatePack(lib, packId: "f", PackInput(name: "x")) }, "packFollowed")
    XCTAssertEqual(thrownKey { try reorderPackLists(lib, packId: "f", ["fl2", "fl1"]) }, "packFollowed")
    XCTAssertEqual(thrownKey { try saveListInPack(lib, self.input("n", "new"), packId: "f", editing: false) }, "packFollowed")
    XCTAssertEqual(thrownKey { try saveListInPack(lib, self.input("fl1", "edit"), packId: "f", editing: true) }, "packFollowed")
    XCTAssertEqual(thrownKey { try duplicateList(lib.lists, id: "fl1", copyId: "c", suffix: { "（\($0)）" }) }, "packFollowed")
    // Moving a list into or out of a followed pack is refused.
    XCTAssertEqual(thrownKey { try saveListInPack(lib, self.input("a", "a"), packId: "f", editing: true) }, "packFollowed")
    XCTAssertEqual(thrownKey { try saveListInPack(lib, self.input("fl1", "fl1"), packId: "p", editing: true) }, "packFollowed")
    XCTAssertEqual(thrownKey { try saveListInPack(lib, self.input("fl1", "fl1"), packId: nil, editing: true) }, "packFollowed")
  }

  func testOwnPacksStillEditBesideFollowedOnesAndDeletePackUnfollows() throws {
    let lib = try followedLibrary()
    XCTAssertEqual(try updatePack(lib, packId: "p", PackInput(name: "Linux2")).packs.first { $0.id == "p" }?.name, "Linux2")
    XCTAssertFalse(try deletePack(lib, packId: "f").packs.contains { $0.id == "f" })
    XCTAssertFalse(try deletePack(lib, packId: "f").lists.contains { $0.packId == "f" })
    // A copy of a followed pack is an own pack without origin.
    let copied = try copyPack(lib, packId: "f", ids: NewPackIds(pack: "c", lists: ["c1", "c2"]), suffix: { "（\($0)）" })
    XCTAssertNil(copied.packs.first { $0.id == "c" }?.origin)
    let lists = copied.lists.filter { $0.packId == "c" }
    XCTAssertEqual(lists.count, 2)
    XCTAssertTrue(lists.allSatisfy { $0.origin == nil })
    XCTAssertEqual(try updatePack(copied, packId: "c", PackInput(name: "mine")).packs.first { $0.id == "c" }?.name, "mine")
  }

  func testSaveListInPackSetsAndRemovesWriting() throws {
    let marked = try saveListInPack(library(), input("w", "Words", writing: WritingMark(language: .en)), packId: "q", editing: false)
    XCTAssertEqual(marked.lists.first { $0.id == "w" }?.writing, WritingMark(language: .en))
    XCTAssertNil(try saveListInPack(marked, input("w", "Words"), packId: "q", editing: true).lists.first { $0.id == "w" }?.writing)
    XCTAssertEqual(try saveListInPack(marked, input("w", "Words", writing: WritingMark(language: .ja)), packId: "q", editing: true).lists.first { $0.id == "w" }?.writing,
                   WritingMark(language: .ja))
  }

  private func overview(_ name: String, _ position: Int, _ lastPracticed: Double? = nil, _ wordCount: Int = 1) -> PackOverview {
    PackOverview(pack: pack(name, name), lists: [], position: position, wordCount: wordCount, practiceCount: 0, practicedListCount: 0, lastPracticed: lastPracticed)
  }

  private func twoLists() -> Library {
    Library(packs: [pack("p", "Linux", category: "プログラミング", tags: [])], lists: [list("a", "Files", "p", words: words("ls")), list("b", "Moves", "p", words: words("cd"))])
  }

  func testSortPacks() {
    let en = Locale(identifier: "en")
    XCTAssertEqual(sortPacks([overview("b", 1), overview("a", 2), overview("a", 3)], order: .name, locale: en).map { "\($0.pack.name)\($0.position)" }, ["a3", "a2", "b1"])
    XCTAssertEqual(sortPacks([overview("new", 2), overview("old", 1, 100)], order: .practiced, locale: en).map(\.pack.name), ["old", "new"])
    XCTAssertEqual(sortPacks([overview("a", 1, nil, 2), overview("b", 2, nil, 5), overview("c", 3, nil, 2)], order: .words, locale: en).map(\.pack.name), ["b", "c", "a"])
    XCTAssertEqual(sortPacks([overview("a", 1), overview("b", 3), overview("c", 2)], order: .added, locale: en).map(\.pack.name), ["b", "c", "a"])
  }

  func testVisibleListRows() {
    let item = packOverviews(twoLists())[0]
    XCTAssertEqual(visibleListRows(item, "cd").map(\.list.id), ["b"])
    XCTAssertEqual(visibleListRows(item, "linux").map(\.list.id), ["a", "b"])
    XCTAssertEqual(visibleListRows(item, "").map(\.list.id), ["a", "b"])
  }

  func testLoneListPackAndStoredLibrary() {
    let lib = twoLists()
    XCTAssertNil(loneListPack(lib, "p"))
    XCTAssertEqual(loneListPack(Library(packs: lib.packs, lists: Array(lib.lists.prefix(1))), "p")?.id, "p")
    XCTAssertNil(loneListPack(Library(packs: lib.packs, lists: Array(lib.lists.prefix(1))), nil))
    let labelled = Library(packs: lib.packs, lists: lib.lists.map { item in var item = item; item.group = "g"; item.category = "c"; item.tags = ["t"]; return item })
    XCTAssertEqual(storedLibrary(labelled), lib)
  }

  func testReconcileOrderAndPackFields() {
    XCTAssertEqual(reconcileOrder(["b", "gone", "a"], [list("a", "A", "p"), list("b", "B", "p"), list("c", "C", "p")]), ["b", "a", "c"])
    XCTAssertEqual(packFieldsOf(nil), PackInput(name: "", description: "", category: "", tags: []))
    XCTAssertEqual(packFieldsOf(pack("p", "Linux", category: "c", tags: ["x"], description: "d")), PackInput(name: "Linux", description: "d", category: "c", tags: ["x"]))
    XCTAssertEqual(packFieldsOf(pack("q", "Go")), PackInput(name: "Go", description: "", category: "", tags: []))
  }

  func testPackListChoices() {
    let lib = library()
    func choices(_ query: String) -> [(list: WordList, inPack: String?)] { packListChoices(lib.lists, lib.packs, query: query) }
    XCTAssertEqual(choices("").map(\.list.id), ["a", "g", "b"])
    XCTAssertEqual(choices("  応用 ").map(\.list.id), ["b"])
    XCTAssertEqual(choices("LINUX").map(\.list.id), ["a", "b"])
    XCTAssertEqual(choices("go").map(\.list.id), ["g"])
    XCTAssertTrue(choices("none").isEmpty)
    XCTAssertEqual(choices("").map(\.inPack), ["Linux", nil, "Linux"])
    XCTAssertEqual(choices("応用").map(\.inPack), ["Linux"])
  }

  // tests/packPractice.test.cjs and tests/practiceView.test.cjs
  func testPacksByRecentPracticeAndPackChoices() {
    let overviews = [overview("n1", 0), overview("old", 1, 100), overview("n2", 2), overview("new", 3, 200)]
    XCTAssertEqual(packsByRecentPractice(overviews).map(\.pack.id), ["new", "old", "n1", "n2"])
    let item = packOverviews(Library(packs: [pack("p", "P")], lists: [list("x", "x", "p"), list("a", "a", "p", levels: ["1"]), list("y", "y", "p"), list("b", "b", "p", levels: ["2"])]))[0]
    XCTAssertEqual(packChoices(item).map(\.id), ["a", "b", "x", "y"])
  }

  func testMatchingPacks() {
    let overviews = packOverviews(library())
    XCTAssertEqual(matchingPacks(overviews, category: nil, query: "").map(\.pack.id), ["p", "q"])
    XCTAssertEqual(matchingPacks(overviews, category: "プログラミング", query: "").map(\.pack.id), ["p"])
    XCTAssertEqual(matchingPacks(overviews, category: nil, query: "grep").map(\.pack.id), ["p"])
    XCTAssertEqual(matchingPacks(overviews, category: "英語", query: "grep").map(\.pack.id), [])
    XCTAssertEqual(matchingPacks(overviews, category: "プログラミング", query: "go").map(\.pack.id), [])
  }

  // tests/listOverview.test.cjs
  func testMatchesFilter() {
    let item = WordList(id: "a", name: "a", words: words("a"), createdAt: stamp, category: " 語学 ", tags: ["Go", "CLI"])
    XCTAssertTrue(matchesFilter(item, ListFilter()))
    XCTAssertTrue(matchesFilter(item, ListFilter(category: "語学")))
    XCTAssertFalse(matchesFilter(item, ListFilter(category: "")))
    XCTAssertTrue(matchesFilter(WordList(id: "b", name: "b", words: words("a"), createdAt: stamp), ListFilter(category: "")))
    XCTAssertTrue(matchesFilter(item, ListFilter(tags: ["go", "cli"])))
    XCTAssertFalse(matchesFilter(item, ListFilter(tags: ["go", "rust"])))
    XCTAssertFalse(ListFilter().isFiltered)
    XCTAssertTrue(ListFilter(tags: ["x"]).isFiltered)
  }

  func testOwnListsAndFollowedPacksAreCountedApart() throws {
    let lib = try followedLibrary()
    XCTAssertEqual(ownListCount(lib), 3)
    XCTAssertEqual(followedPackCount(lib.packs), 1)
    XCTAssertEqual(ownPacks(lib.packs).map(\.id), ["p", "q"])
    // A full library of own lists still has room to follow.
    let full = Library(packs: [pack("own", "Own")], lists: (0..<maxLists).map { list("l\($0)", "l\($0)", "own") })
    XCTAssertEqual(try followPack(full, official: [official], catalogId: "cat", ids: NewPackIds(pack: "f", lists: ["f1", "f2"])).packs.last?.id, "f")
    XCTAssertEqual(thrownKey { try duplicateList(full.lists, id: "l0", copyId: "c", suffix: { "（\($0)）" }) }, "listLimit")
  }
}
