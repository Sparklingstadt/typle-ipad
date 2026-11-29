import XCTest
@testable import TypleCore

/// typle-r's tests/packFile.test.cjs, with the fixtures of tests/fixtures/pack-file.
final class PackFileTests: XCTestCase {
  private let now = parseDate("2026-10-26T00:00:00Z")!
  private let nowText = "2026-10-26T00:00:00.000Z"

  private func library() -> Library {
    Library(packs: [pack("p", "Linux", category: "C", tags: ["t"], description: "D", origin: PackOrigin(catalogId: "p", version: 1, followed: false)), pack("q", "Go")],
            lists: [list("a", "基本", "p", words: words("ls"), records: [StoredRecord(time: 5, date: "2026-10-05T00:00:00.000Z")], levels: ["基本"]),
                    list("g", "Go", "q", words: words("go")),
                    list("b", "応用", "p", words: words("grep"), levels: ["応用"])])
  }

  private func full(_ extra: Int) -> Library {
    Library(packs: (0..<(maxLists - extra)).map { pack("p\($0)", "P\($0)") }, lists: (0..<(maxLists - extra)).map { list("l\($0)", "l\($0)", "p\($0)", words: words("x")) })
  }

  private func file(_ lists: [PackFile.List], _ pack: PackFile.Pack = PackFile.Pack(name: "Imported")) -> PackFile {
    PackFile(pack: pack, lists: lists)
  }

  private func ids(_ count: Int, _ prefix: String = "n") -> NewPackIds {
    NewPackIds(pack: prefix, lists: (0..<count).map { "\(prefix)\($0)" })
  }

  private let suffix = { (n: Int) in n == 1 ? "（コピー）" : "（コピー\(n)）" }

  func testFixtures() throws {
    let names = try fixtureNames("pack-file")
    XCTAssertEqual(names.count, 3)
    for name in names {
      let fixture = try JSONDecoder().decode(JSONValue.self, from: fixtureData("pack-file", name)).object!
      let saved = try TypleCoreTests.library(fixture["library"])
      let lib = Library(packs: saved.packs ?? [], lists: saved.lists)
      let packId = try XCTUnwrap(fixture["packId"]?.string)
      let text = try XCTUnwrap(fixture["file"]?.string)
      // The same bytes as the web app writes.
      XCTAssertEqual(try encodePackFile(lib, packId: packId), text, name)
      // Read back and imported, it encodes to the same file under a numbered name.
      let decoded = try decodePackFile(text)
      let newIds = NewPackIds(pack: "imported", lists: decoded.lists.indices.map { "i\($0)" })
      let next = try importPackFile(lib, decoded, ids: newIds, now: now)
      XCTAssertNoThrow(try validateLibrary(next), name)
      let added = try XCTUnwrap(next.packs.last)
      XCTAssertEqual(added.id, "imported")
      XCTAssertEqual(added.name, "\(decoded.pack.name)（2）")
      XCTAssertEqual(added.createdAt, nowText)
      XCTAssertNil(added.origin)
      let lists = next.lists.filter { $0.packId == "imported" }
      XCTAssertEqual(lists.map(\.id), newIds.lists)
      XCTAssertTrue(lists.allSatisfy { $0.records.isEmpty && $0.createdAt == nowText })
      var expected = try JSONDecoder().decode(JSONValue.self, from: Data(text.utf8)).object!
      var expectedPack = expected["pack"]!.object!
      expectedPack["name"] = .string(added.name)
      expected["pack"] = .object(expectedPack)
      XCTAssertEqual(try JSONDecoder().decode(JSONValue.self, from: Data(try encodePackFile(next, packId: "imported").utf8)), .object(expected), name)
      XCTAssertEqual(Array(next.packs.dropLast()), lib.packs, name)
      XCTAssertEqual(Array(next.lists.dropLast(lists.count)), lib.lists, name)
    }
  }

  func testEncodeLeavesOutEmptyOptionalFields() throws {
    var lib = library()
    lib.packs[1].description = ""
    lib.packs[1].category = ""
    lib.packs[1].tags = []
    lib.lists[1].levels = []
    XCTAssertEqual(try encodePackFile(lib, packId: "q"), """
    {
      "format": "typle-pack",
      "version": 1,
      "pack": {
        "name": "Go"
      },
      "lists": [
        {
          "name": "Go",
          "words": [
            {
              "display": "go",
              "input": "go",
              "annotation": ""
            }
          ]
        }
      ]
    }

    """)
    XCTAssertEqual(thrownKey { try encodePackFile(lib, packId: "missing") }, "packDeleted")
  }

  func testEncodeEscapesAsJSONStringifyDoes() throws {
    var lib = library()
    lib.lists[1].words = [Word(display: "\"\\/\u{08}\u{0C}\n\r\t\u{01}\u{1F}é\u{2028}", input: "go")]
    let text = try encodePackFile(lib, packId: "q")
    XCTAssertTrue(text.contains(#""display": "\"\\/\b\f\n\r\t\u0001\u001fé"# + "\u{2028}\""), text)
  }

  func testDecodeKeepsTheKnownFieldsOnlyAndTreatsNullAsLeftOut() throws {
    let text = #"{"format":"typle-pack","version":1,"id":"y","pack":{"name":"P","description":null,"category":"c","tags":["t"],"id":"x"},"lists":[{"name":"L","levels":null,"extra":1,"words":[{"display":"A","input":"a","annotation":"n","more":2}]}]}"#
    XCTAssertEqual(try decodePackFile(text), file([PackFile.List(name: "L", words: [Word(display: "A", input: "a", annotation: "n")])], PackFile.Pack(name: "P", category: "c", tags: ["t"])))
    // 1.0 is the number 1.
    XCTAssertNoThrow(try decodePackFile(text.replacingOccurrences(of: #""version":1"#, with: #""version":1.0"#)))
  }

  func testDecodeRefusesWhatIsNotAPackFile() {
    let list = #"{"name":"L","words":[{"display":"a","input":"a","annotation":""}]}"#
    func good(format: String = #""typle-pack""#, version: String = "1", pack: String = #"{"name":"Imported"}"#, lists: String? = nil) -> String {
      #"{"format":\#(format),"version":\#(version),"pack":\#(pack),"lists":\#(lists ?? "[\(list)]")}"#
    }
    let bad = [
      "not json", "null", "[]", "\"text\"",
      good(format: #""typle-list""#), #"{"version":1,"pack":{"name":"P"},"lists":[\#(list)]}"#,
      good(version: "2"), good(version: #""1""#), good(version: "true"), good(pack: "null"), good(pack: #"{"name":1}"#),
      good(pack: #"{"name":"P","tags":"t"}"#), good(pack: #"{"name":"P","tags":[1]}"#), good(pack: #"{"name":"P","description":1}"#),
      good(lists: "{}"), good(lists: "[]"), good(lists: "[null]"), good(lists: #"[{"name":"L"}]"#),
      good(lists: #"[{"name":"L","levels":"x","words":[{"display":"a","input":"a","annotation":""}]}]"#),
      good(lists: #"[{"name":"L","words":[{"display":1,"input":"a","annotation":""}]}]"#),
      good(lists: #"[{"name":"L","words":[{"display":"a","input":"a"}]}]"#),
    ]
    for text in bad { XCTAssertEqual(thrownKey { try decodePackFile(text) }, "packFileUnreadable", text) }
    for type in [#""""#, #""script""#, "null", "0", "false", "{}", "[]"] {
      XCTAssertEqual(thrownKey { try decodePackFile(good(lists: #"[{"name":"L","words":[{"display":"a","input":"a","annotation":"","input_type":\#(type)}]}]"#)) },
                     "packFileUnreadable", type)
    }
    for writing in [#"{"language":"xx"}"#, #"{"language":"ja","extra":1}"#, #""ja""#] {
      XCTAssertEqual(thrownKey { try decodePackFile(good(lists: #"[{"name":"A","writing":\#(writing),"words":[{"display":"a","input":"a","annotation":""}]}]"#)) },
                     "packFileUnreadable", writing)
    }
  }

  func testImportAddsThePackAtTheEndTidiedAsASaveWould() throws {
    let next = try importPackFile(library(), file([PackFile.List(name: " One ", levels: [" 初級 ", " "], words: [Word(display: " A ", input: "a")]),
                                                   PackFile.List(name: "Two", levels: ["中級"], words: words("B"))],
                                                  PackFile.Pack(name: " New ", description: " ", category: " c ", tags: ["t", "T", " "])),
                                  ids: NewPackIds(pack: "n", lists: ["n1", "n2"]), now: now)
    XCTAssertEqual(next.packs.last, WordPack(id: "n", name: "New", createdAt: nowText, category: "c", tags: ["t"]))
    XCTAssertEqual(Array(next.lists.suffix(2)), [
      WordList(id: "n1", name: "One", words: [Word(display: " A ", input: "a")], createdAt: nowText, levels: ["初級"], packId: "n"),
      WordList(id: "n2", name: "Two", words: words("B"), createdAt: nowText, levels: ["中級"], packId: "n"),
    ])
    XCTAssertEqual(try importPackFile(library(), file([PackFile.List(name: "L", words: words("a"))], PackFile.Pack(name: " linux ")), ids: ids(1), now: now).packs.last?.name, "linux（2）")
  }

  func testImportJoinsSeveralLevelsAndTellsApartOverlappingLevels() throws {
    let next = try importPackFile(library(), file([
      PackFile.List(name: "A", levels: ["基本", " 基本 "], words: words("a")),
      PackFile.List(name: "B", levels: ["基本", "", "初級"], words: words("b")),
      PackFile.List(name: "C", words: words("c")),
      PackFile.List(name: "D", levels: ["C"], words: words("d")),
      PackFile.List(name: "E", levels: [" 基本・初級 "], words: words("e")),
    ]), ids: ids(5), now: now)
    XCTAssertEqual(next.lists.suffix(5).map(\.levels), [["基本・基本"], ["基本・初級"], nil, ["C（2）"], ["基本・初級（2）"]])
    XCTAssertNoThrow(try validateLibrary(next))
  }

  func testImportRefusesAFileAgainstTheRulesOfASave() throws {
    let lib = library()
    func run(_ lists: [PackFile.List], _ pack: PackFile.Pack = PackFile.Pack(name: "Imported")) throws -> Library {
      try importPackFile(lib, file(lists, pack), ids: ids(lists.count), now: now)
    }
    XCTAssertEqual(thrownKey { try run([PackFile.List(name: "L", words: words("a")), PackFile.List(name: " l ", words: words("b"))]) }, "listNameDuplicate")
    XCTAssertEqual(thrownKey { try run([PackFile.List(name: " ", words: words("a"))]) }, "listNameRequired")
    XCTAssertEqual(thrownKey { try run([PackFile.List(name: "L", words: [])]) }, "wordsRequired")
    XCTAssertEqual(thrownKey { try run([PackFile.List(name: "L", words: [Word(display: "a", input: " ")])]) }, "wordFieldsRequired")
    XCTAssertEqual(thrownKey { try run([PackFile.List(name: "L", words: words("a"))], PackFile.Pack(name: " ")) }, "packNameRequired")
    XCTAssertEqual(thrownKey { try run([]) }, "packFileUnreadable")
    let two = [PackFile.List(name: "A", words: words("a")), PackFile.List(name: "B", words: words("b"))]
    XCTAssertEqual(thrownKey { try importPackFile(self.full(1), self.file(two), ids: self.ids(2), now: self.now) }, "listLimit")
    XCTAssertEqual(try importPackFile(full(2), file(two), ids: ids(2), now: now).lists.count, maxLists)
  }

  func testImportRefusesWhatIsOverALimitAsInvalidPackFile() throws {
    let x = { (n: Int) in String(repeating: "x", count: n) }
    let one = { (name: String, words: [Word], levels: [String]?) in PackFile.List(name: name, levels: levels, words: words) }
    let w = [Word(display: "a", input: "a")]
    let cases: [(String, PackFile)] = [
      ("pack name", file([one("L", w, nil)], PackFile.Pack(name: x(201)))),
      ("description", file([one("L", w, nil)], PackFile.Pack(name: "P", description: x(501)))),
      ("category", file([one("L", w, nil)], PackFile.Pack(name: "P", category: x(51)))),
      ("tags", file([one("L", w, nil)], PackFile.Pack(name: "P", tags: (0..<21).map { "t\($0)" }))),
      ("tag", file([one("L", w, nil)], PackFile.Pack(name: "P", tags: [x(51)]))),
      ("list name", file([one(x(201), w, nil)])),
      ("words", file([one("L", Array(repeating: w[0], count: 1001), nil)])),
      ("input", file([one("L", [Word(display: "a", input: x(1001))], nil)])),
      ("display", file([one("L", [Word(display: x(1001), input: "a")], nil)])),
      ("annotation", file([one("L", [Word(display: "a", input: "a", annotation: x(2001))], nil)])),
      ("levels", file([one("L", w, ["1", "2", "3", "4", "5", "6"])])),
      ("level", file([one("L", w, [x(51)])])),
    ]
    for (name, bad) in cases {
      XCTAssertEqual(thrownKey { try importPackFile(self.library(), bad, ids: self.ids(bad.lists.count), now: self.now) }, "invalidPackFile", name)
    }
    let ok = file([one(x(200), Array(repeating: w[0], count: 999) + [Word(display: x(1000), input: x(1000), annotation: x(2000))], [x(50), "2", "3", "4", "5"])],
                  PackFile.Pack(name: x(200), description: x(500), category: x(50), tags: (0..<20).map { "t\($0)" }))
    XCTAssertNoThrow(try validateLibrary(try importPackFile(library(), ok, ids: ids(1), now: now)))
  }

  func testCopyPackPutsACopyRightAfterTheSource() throws {
    let next = try copyPack(library(), packId: "p", ids: NewPackIds(pack: "c", lists: ["c1", "c2"]), suffix: suffix, now: now)
    XCTAssertNoThrow(try validateLibrary(next))
    XCTAssertEqual(next.packs.map(\.id), ["p", "c", "q"])
    XCTAssertEqual(next.packs[1], WordPack(id: "c", name: "Linux（コピー）", createdAt: nowText, description: "D", category: "C", tags: ["t"]))
    XCTAssertEqual(Array(next.lists.suffix(2)), [
      WordList(id: "c1", name: "基本", words: words("ls"), createdAt: nowText, levels: ["基本"], packId: "c"),
      WordList(id: "c2", name: "応用", words: words("grep"), createdAt: nowText, levels: ["応用"], packId: "c"),
    ])
    XCTAssertEqual(Array(next.lists.prefix(3)), library().lists)
    let again = try copyPack(next, packId: "p", ids: NewPackIds(pack: "d", lists: ["d1", "d2"]), suffix: suffix, now: now)
    XCTAssertEqual(again.packs.map { "\($0.id) \($0.name)" }, ["p Linux", "d Linux（コピー2）", "c Linux（コピー）", "q Go"])
    XCTAssertEqual(thrownKey { try copyPack(self.library(), packId: "missing", ids: NewPackIds(pack: "c", lists: []), suffix: self.suffix, now: self.now) }, "packDeleted")
    var lib = full(1)
    lib.lists[0].packId = "p1"
    lib.lists.append(lib.lists.removeFirst())
    lib.packs.removeFirst()
    XCTAssertEqual(thrownKey { try copyPack(lib, packId: "p1", ids: NewPackIds(pack: "c", lists: ["c1", "c2"]), suffix: self.suffix, now: self.now) }, "listLimit")
  }

  func testALongNameKeepsTheMarksWithin200Characters() throws {
    let long = String(repeating: "x", count: 200)
    let lib = Library(packs: [pack("p", long)], lists: [list("a", "A", "p", words: words("a"))])
    XCTAssertEqual(try copyPack(lib, packId: "p", ids: NewPackIds(pack: "c", lists: ["c1"]), suffix: suffix, now: now).packs[1].name, String(repeating: "x", count: 195) + "（コピー）")
    XCTAssertEqual(try importPackFile(lib, file([PackFile.List(name: "A", words: words("a"))], PackFile.Pack(name: long)), ids: ids(1), now: now).packs[1].name,
                   String(repeating: "x", count: 197) + "（2）")
  }

  func testInputTypesAndWritingAreCarried() throws {
    var lib = library()
    lib.lists[0].words = ["command", "code", "word"].map { Word(display: "A", input: "a", inputType: $0) } + words("B")
    lib.lists[0].writing = WritingMark(language: .ko)
    let decoded = try decodePackFile(try encodePackFile(lib, packId: "p"))
    XCTAssertEqual(decoded.lists[0].words, lib.lists[0].words)
    XCTAssertEqual(decoded.lists.map(\.writing), [WritingMark(language: .ko), nil])
    let imported = try importPackFile(lib, decoded, ids: NewPackIds(pack: "new", lists: ["new-a", "new-b"]), now: now)
    XCTAssertEqual(imported.lists.first { $0.id == "new-a" }?.words, lib.lists[0].words)
    XCTAssertEqual(imported.lists.first { $0.id == "new-a" }?.writing, WritingMark(language: .ko))
    XCTAssertNil(imported.lists.first { $0.id == "new-b" }?.writing)
    let copied = try copyPack(lib, packId: "p", ids: NewPackIds(pack: "copy", lists: ["copy-a", "copy-b"]), suffix: { "copy\($0)" }, now: now)
    XCTAssertEqual(copied.lists.first { $0.id == "copy-a" }?.words, lib.lists[0].words)
    XCTAssertEqual(copied.lists.first { $0.id == "copy-a" }?.writing, WritingMark(language: .ko))
    XCTAssertNil(try decodePackFile(try encodePackFile(lib, packId: "q")).lists[0].words[0].inputType)
  }
}
