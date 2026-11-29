import XCTest
@testable import TypleCore

/// The workspace file in the shape of the web app's browser storage, and the conversion of a file saved before packs.
final class WorkspaceMigrationTests: XCTestCase {
  private let now = parseDate("2026-11-29T00:00:00Z")!

  private func before() throws -> Data {
    try XCTUnwrap(Data(contentsOf: XCTUnwrap(Bundle.module.url(forResource: "before-packs", withExtension: "json", subdirectory: "Fixtures/migration"))))
  }

  private func migrated() throws -> WorkspaceFile {
    var count = 0
    return try decodeWorkspaceFile(before(), accountId: "ipad:local", now: now) {
      count += 1
      return "f\(count)"
    }
  }

  func testOfficialListsBecomeFollowedPacksAndTheOthersPacksOfTheirOwn() throws {
    let file = try migrated()
    XCTAssertEqual(file.revision, 12)
    XCTAssertEqual(file.devices, [PracticeDevice(id: "d1", name: "Magic Keyboard", layout: "JIS")])
    XCTAssertEqual(file.interests, defaultInterests)
    // One pack for each official pack, where its first unedited list was, and one for each list of the device's own,
    // including the copy of an official list whose words were edited.
    XCTAssertEqual(file.packs.map(\.id), ["pack-english-intermediate-words", "pack-mine", "f1", "pack-same-name", "f2"])
    XCTAssertEqual(file.packs.map(\.name), ["英語（中級単語）", "自分の単語", "macOSターミナル（zsh）コマンド", "英語：基礎・中級", "英語：基礎・中級（2）"])
    XCTAssertEqual(file.packs.map(\.isFollowed), [false, false, true, false, true])
    XCTAssertEqual(file.packs[4].origin, PackOrigin(catalogId: "pack-english-basic-words", version: 1))
    XCTAssertEqual(file.packs[4].createdAt, "2026-11-29T00:00:00.000Z")
    // The labels of a followed pack are the catalog's; those of a list of its own move to its pack.
    XCTAssertEqual(file.packs[4].category, "語学")
    XCTAssertEqual(file.packs[0].category, "語学")
    XCTAssertEqual(file.packs[0].tags, ["英語"])
    XCTAssertEqual(file.packs[1].category, "語学")
    XCTAssertEqual(file.packs[1].tags, ["英語", "TOEIC"])
    XCTAssertNil(file.packs[3].category)
    // Following a pack brings every list of it, in the official order; the lists the device had keep their records.
    let english = officialPacks().first { $0.catalogId == "pack-english-basic-words" }!
    XCTAssertEqual(file.lists.map(\.id), ["english-intermediate-words", "mine", "f1:8f3cf116-1f9f-4579-a071-e600094b104d", "same-name"] +
                   english.lists.map { "f2:\($0.id)" })
    XCTAssertEqual(file.lists.map(\.packId), ["pack-english-intermediate-words", "pack-mine", "f1", "pack-same-name"] + Array(repeating: "f2", count: 4))
    XCTAssertEqual(file.lists.map { $0.records.map { $0.id ?? "" } }, [["r1", "r2"], ["r3"], ["r4"], [], ["r5"], [], [], []])
    XCTAssertEqual(file.lists[5].createdAt, english.lists[1].createdAt)
    // Their words, names and levels are the catalog's.
    XCTAssertEqual(file.lists[4].words, english.lists[0].words)
    XCTAssertEqual(file.lists.suffix(4).map(\.origin?.listId), english.lists.map(\.id))
    XCTAssertEqual(file.lists[2].words.count, 90)
    // The edited copy keeps its words, levels, records and weak review, and is no longer tied to the catalog.
    XCTAssertEqual(file.lists[0].words, [Word(display: "edited", input: "edited", annotation: "")])
    XCTAssertEqual(file.lists[0].levels, ["中級単語"])
    XCTAssertNil(file.lists[0].origin)
    XCTAssertEqual(file.lists[0].weakReview, WeakReview(date: "2026-11-04T10:00:00.000Z", missed: [MissedWord(word: "experience", count: 1)]))
    XCTAssertEqual(file.lists[0].records[0].missed, [MissedWord(word: "experience", count: 2)])
    XCTAssertEqual(file.lists[0].records[1].mode, "recall")
    XCTAssertEqual(file.lists[0].createdAt, "2026-10-23T04:08:05.342Z")
    // A list of the device's own stays as it was, without the labels its pack now holds.
    XCTAssertEqual(file.lists[1].words, [Word(display: "apple", input: "apple", annotation: "りんご")])
    XCTAssertEqual(file.lists[1].writing, WritingMark(language: .en))
    XCTAssertNil(file.lists[1].origin)
    XCTAssertTrue(file.lists.allSatisfy { $0.category == nil && $0.tags == nil && $0.group == nil })
    XCTAssertNoThrow(try validateLibrary(file.document.library))
  }

  func testAnEditedCopyOfAnOfficialListStaysOwnWhileItsUneditedSiblingsAreFollowed() throws {
    let english = officialPacks().first { $0.catalogId == "pack-english-basic-words" }!
    let basic = english.lists[0], intermediate = english.lists[1]
    let record = StoredRecord(id: "r", time: 3, date: "2026-11-07T00:00:00.000Z", wordCount: basic.words.count)
    var renamed = WordList(id: basic.id, name: "My basics", words: basic.words, records: [record], createdAt: stamp)
    var reworded = WordList(id: intermediate.id, name: intermediate.name, words: intermediate.words, records: [record], createdAt: stamp)
    reworded.words[0].annotation += "!"
    var count = 0
    let newId = { () -> String in count += 1; return "p\(count)" }
    // Only edited copies: nothing is followed.
    let edited = migrateLists([renamed, reworded], now: now, newId: newId)
    XCTAssertEqual(edited.packs.map(\.isFollowed), [false, false])
    XCTAssertEqual(edited.lists.map(\.id), [basic.id, intermediate.id])
    XCTAssertEqual(edited.lists.map(\.words), [basic.words, reworded.words])
    XCTAssertEqual(edited.lists.map { $0.records.count }, [1, 1])
    // An unedited sibling is followed; the edited copy stays beside it with its records.
    renamed.name = basic.name
    let mixed = migrateLists([reworded, renamed], now: now, newId: newId)
    XCTAssertEqual(mixed.packs.map(\.isFollowed), [false, true])
    XCTAssertEqual(mixed.lists.first?.id, intermediate.id)
    XCTAssertEqual(mixed.lists.first?.words, reworded.words)
    XCTAssertEqual(mixed.lists.first?.records.map(\.id), ["r"])
    XCTAssertEqual(mixed.lists.dropFirst().map(\.origin?.listId), english.lists.map(\.id))
    XCTAssertEqual(mixed.lists.first { $0.origin?.listId == basic.id }?.records.map(\.id), ["r"])
    XCTAssertNoThrow(try validateLibrary(mixed))
    // An input_type alone is an edit too.
    var typed = WordList(id: basic.id, name: basic.name, words: basic.words, createdAt: stamp)
    typed.words[0].inputType = typed.words[0].inputType == "command" ? "word" : "command"
    XCTAssertEqual(migrateLists([typed], now: now, newId: newId).packs.map(\.isFollowed), [false])
  }

  func testTheConvertedFileIsSavedInTheNewShapeAndReadsBackTheSame() throws {
    let file = try migrated()
    let data = try encodeWorkspaceFile(file)
    let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    XCTAssertEqual(Set(json.keys), ["version", "accountId", "revision", "lists", "packs", "devices", "interests"])
    XCTAssertEqual(json["version"] as? Int, 1)
    let lists = try XCTUnwrap(json["lists"] as? [[String: Any]])
    // The lists of followed packs are saved without their words.
    XCTAssertEqual(lists.map { ($0["words"] as? [Any])?.count }, [1, 1, 0, 1, 0, 0, 0, 0])
    XCTAssertFalse(lists.contains { $0["category"] != nil || $0["tags"] != nil || $0["group"] != nil })
    let packs = try XCTUnwrap(json["packs"] as? [[String: Any]])
    XCTAssertEqual((packs[2]["origin"] as? [String: Any])?["followed"] as? Bool, true)
    XCTAssertEqual(try decodeWorkspaceFile(data, accountId: "ipad:local"), file)
  }

  func testAFileWithPacksIsNotConvertedAgain() throws {
    let file = try migrated()
    var edited = file
    edited.document.library = try saveViewList(file.document.library, WordList(id: "new", name: "New", words: words("x"), createdAt: stamp), editing: false)
    let again = try decodeWorkspaceFile(try encodeWorkspaceFile(edited), accountId: "ipad:local", newId: { XCTFail("no new pack"); return "x" })
    XCTAssertEqual(again.packs.map(\.id), file.packs.map(\.id) + ["pack-new"])
  }

  func testAFileWithoutListsOrInterestsReadsAsEmptyWithEveryInterest() throws {
    let file = try decodeWorkspaceFile(Data(#"{"version":1,"accountId":"g","revision":3,"lists":[],"devices":[]}"#.utf8), accountId: "g")
    XCTAssertEqual(file.document.library, .empty)
    XCTAssertEqual(file.interests, defaultInterests)
    let saved = try decodeWorkspaceFile(Data(#"{"version":1,"accountId":"g","revision":3,"lists":[],"packs":[],"devices":[],"interests":["language"]}"#.utf8), accountId: "g")
    XCTAssertEqual(saved.interests, ["language"])
    XCTAssertEqual(thrownKey { try decodeWorkspaceFile(Data(#"{"version":1,"accountId":"g","revision":3,"lists":[],"packs":[],"devices":[],"interests":["a","a"]}"#.utf8), accountId: "g") },
                   "savedDataCorrupted")
  }

  func testMigrateListsOfTheSameOfficialPackMakeOnePack() {
    let official = Dictionary(officialPacks().flatMap(\.lists).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    let lists = ["chinese-hsk5-words-2", "chinese-hsk5-words-1"].map { id in
      WordList(id: id, name: official[id]!.name, words: official[id]!.words, createdAt: stamp)
    }
    var count = 0
    let library = migrateLists(lists, now: now) {
      count += 1
      return "p\(count)"
    }
    XCTAssertEqual(library.packs.map(\.id), ["p1"])
    // The lists are in the official order, with the ids they had.
    XCTAssertEqual(library.lists.map(\.id), ["p1:chinese-hsk5-words-1", "p1:chinese-hsk5-words-2"])
  }

  func testAFollowedListIsNotEditedDeletedOrCopiedButItsRecordsChange() throws {
    let library = try migrated().document.library
    let followed = viewLists(library)[4]
    var edited = followed
    edited.name = "Mine now"
    XCTAssertEqual(thrownKey { try saveViewList(library, edited, editing: true) }, "packFollowed")
    XCTAssertEqual(thrownKey { try deleteListInLibrary(library, id: followed.id) }, "packFollowed")
    XCTAssertEqual(thrownKey { try duplicateListInLibrary(library, id: followed.id, copyId: "c", suffix: { _ in "（コピー）" }) }, "packFollowed")
    let record = StoredRecord(id: "new", time: 3, date: "2026-11-07T00:00:00.000Z", wordCount: 40)
    XCTAssertEqual(try addRecord(library, listId: followed.id, record: record).lists[4].records.map(\.id), ["r5", "new"])
  }
}

/// The changes the current screens make (LibraryChanges.swift).
final class LibraryChangeTests: XCTestCase {
  private let base = Library(packs: [pack("p", "Linux", category: "プログラミング", tags: ["Linux"]), pack("q", "Solo")],
                             lists: [list("a", "a", "p"), list("b", "b", "p"), list("s", "Solo", "q")])

  func testANewListGetsAPackOfItsOwnWithItsLabels() throws {
    let next = try saveViewList(base, WordList(id: "n", name: " a ", words: words("x"), createdAt: stamp, category: "語学", tags: ["英語"]), editing: false)
    XCTAssertEqual(next.packs.last, WordPack(id: "pack-n", name: "a", createdAt: stamp, category: "語学", tags: ["英語"]))
    XCTAssertEqual(next.lists.last?.packId, "pack-n")
    XCTAssertNil(next.lists.last?.category)
    XCTAssertEqual(viewLists(next).last?.tags, ["英語"])
  }

  func testAnEditedListStaysInItsPackAndALonePackFollowsItsName() throws {
    var solo = viewLists(base)[2]
    solo.name = "Renamed"
    var next = try saveViewList(base, solo, editing: true)
    XCTAssertEqual(next.packs[1].name, "Renamed")
    var edited = viewLists(base)[0]
    edited.name = "b"
    XCTAssertEqual(thrownKey { try saveViewList(self.base, edited, editing: true) }, "listNameDuplicate")
    edited.name = "a2"
    edited.words = words("cat")
    next = try saveViewList(base, edited, editing: true)
    XCTAssertEqual(next.packs[0], base.packs[0])
    XCTAssertEqual(next.lists[0].words, words("cat"))
    XCTAssertEqual(next.lists.map(\.packId), ["p", "p", "q"])
    XCTAssertEqual(thrownKey { try saveViewList(self.base, list("gone", "x", nil), editing: true) }, "listDeleted")
  }

  func testDeletingTheLastListOfAPackDeletesThePack() throws {
    let next = try deleteListInLibrary(base, id: "s")
    XCTAssertEqual(next.packs.map(\.id), ["p"])
    XCTAssertEqual(try deleteListInLibrary(base, id: "a").lists.map(\.id), ["b", "s"])
  }

  func testACopyJoinsItsPack() throws {
    let result = try duplicateListInLibrary(base, id: "a", copyId: "c", suffix: { _ in "（コピー）" })
    XCTAssertEqual(result.copy.name, "a（コピー）")
    XCTAssertEqual(result.copy.packId, "p")
    XCTAssertEqual(result.copy.category, "プログラミング")
    XCTAssertEqual(result.library.lists.map(\.id), ["a", "b", "s", "c"])
  }

  func testAListLimitCountsOwnListsOnly() throws {
    var full = Library(packs: [pack("own", "Own")], lists: (0..<maxLists).map { list("l\($0)", "l\($0)", "own") })
    XCTAssertEqual(thrownKey { try saveViewList(full, list("n", "n", nil), editing: false) }, "listLimit")
    full = try followPack(.empty, catalogId: starterCatalogIds[0])
    XCTAssertNoThrow(try saveViewList(full, list("n", "n", nil), editing: false))
  }
}
