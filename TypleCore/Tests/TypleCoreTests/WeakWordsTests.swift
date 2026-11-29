import Foundation
import XCTest
@testable import TypleCore

// The missed words of a record and a list's weak words: typle-r's tests/records.test.cjs, tests/dashboard.test.cjs and
// tests/wordLists.test.cjs, and the cases of tests/fixtures/records that both apps read.
final class WeakWordsTests: XCTestCase {
  private func words(_ inputs: String...) -> [Word] { inputs.map { Word(display: $0, input: $0) } }

  private func file(_ lists: String) -> Data {
    Data(#"{"version":1,"accountId":"g","revision":1,"devices":[],"lists":\#(lists)}"#.utf8)
  }

  private func errorKey(_ body: () throws -> Any) -> String? {
    do { _ = try body(); return nil } catch let error as TypleError { return error.key } catch { return "\(error)" }
  }

  func testAFinishedRunKeepsItsMissedWordsMostMistakesFirstAndTheySurviveSaving() throws {
    let list = words("ab", "cd", "ef")
    var s = typeInput(TypingSession(), words: list, value: "x", now: 1000)
    s = typeInput(s, words: list, value: "ab", now: 1100)
    s = typeInput(s, words: list, value: "cd", now: 1200)
    s = revealAnswer(s, words: list, now: 1300)
    s = typeInput(s, words: list, value: "q", now: 1350)
    s = typeInput(s, words: list, value: "w", now: 1360)
    s = typeInput(s, words: list, value: "ef", now: 1400)
    let expected = [MissedWord(word: "ef", count: 2), MissedWord(word: "ab", count: 1)]
    XCTAssertEqual(missedWords(s, words: list), expected)
    let record = try makeRecord(s, words: list, id: "run-missed", device: nil)
    XCTAssertEqual(record.missed, expected)
    let saved = try addRecord([WordList(id: "m", name: "M", words: list, createdAt: "2026-09-06")], listId: "m", record: record)
    let workspace = WorkspaceFile(accountId: "g", revision: 1, document: WorkspaceDocument(library: repairLibrary(Library(lists: saved))))
    let again = try decodeWorkspaceFile(try encodeWorkspaceFile(workspace), accountId: "g")
    XCTAssertEqual(again.lists[0].records[0].missed, expected)
    let clean = try makeRecord(typeInput(TypingSession(), words: words("a"), value: "a", now: 1000), words: words("a"), id: "clean", device: nil)
    XCTAssertNil(clean.missed)
    XCTAssertFalse(String(decoding: try JSONEncoder().encode(clean), as: UTF8.self).contains("missed"))
    // A revealed word with no wrong key still counts once.
    var revealed = TypingSession()
    revealed.wordMistakes = [WordMistake(index: 0, count: 0, revealed: true)]
    XCTAssertEqual(missedWords(revealed, words: list), [MissedWord(word: "ab", count: 1)])
    var many = TypingSession()
    many.wordMistakes = (0..<30).map { WordMistake(index: $0, count: 1) }
    XCTAssertEqual(missedWords(many, words: (0..<30).map { Word(display: "w\($0)", input: "w\($0)") }).count, maxMissedWords)
    XCTAssertFalse(isMissedWords([MissedWord(word: "a", count: 0)]))
  }

  func testSavedRecordsWithMissedWordsOfAnotherShapeAreRefused() {
    let list = #"[{"id":"a","name":"A","createdAt":"2026-09-06","words":[{"display":"a","input":"a","annotation":""}],"records":[{"time":1,"date":"2026-09-06T00:00:00Z","missed":MISSED}]}]"#
    for missed in [#"[{"word":"a"}]"#, #"[{"word":"a","count":1.5}]"#, #"[{"word":"a","count":1,"typed":"x"}]"#] {
      XCTAssertNotNil(errorKey { try decodeWorkspaceFile(file(list.replacingOccurrences(of: "MISSED", with: missed)), accountId: "g") }, missed)
    }
    for missed in [#"[{"word":"","count":1}]"#, #"[{"word":"a","count":0}]"#] {
      XCTAssertEqual(errorKey { try decodeWorkspaceFile(file(list.replacingOccurrences(of: "MISSED", with: missed)), accountId: "g") },
                     "savedDataCorrupted", missed)
    }
    // A null `missed` is no field.
    XCTAssertNil(try decodeWorkspaceFile(file(list.replacingOccurrences(of: "MISSED", with: "null")), accountId: "g").lists[0].records[0].missed)
  }

  /// tests/fixtures/records: a record is kept with its `mode` and `missed` as given, or refused.
  func testRecordFixtures() throws {
    let names = ["mode-recall", "mode-invalid", "missed", "missed-invalid-count", "missed-invalid-word", "missed-unknown-key", "missed-too-many"]
    for name in names {
      let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures/records"), name)
      let fixture = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
      let input = try JSONSerialization.data(withJSONObject: try XCTUnwrap(fixture["input"]))
      let lists = try JSONDecoder().decode([WordList].self, from: JSONSerialization.data(withJSONObject: try XCTUnwrap(fixture["lists"])))
      let expected = try XCTUnwrap(fixture["expected"] as? [String: Any])
      let saved: [WordList]? = try? {
        let record = try JSONDecoder().decode(StoredRecord.self, from: input)
        let added = try addRecord(lists, listId: try XCTUnwrap(fixture["listId"] as? String), record: record)
        try validateLists(added)
        return added
      }()
      if expected["error"] != nil {
        XCTAssertNil(saved, name)
        continue
      }
      let record = try XCTUnwrap(saved?[0].records.last, name)
      let written = try JSONSerialization.jsonObject(with: JSONEncoder().encode(record)) as? NSDictionary
      XCTAssertEqual(written, expected["record"] as? NSDictionary, name)
    }
  }

  func testAFinishedReviewOfTheWeakWordsIsKeptOnItsList() throws {
    let list = words("ab", "cd")
    var s = typeInput(TypingSession(), words: list, value: "ab", now: 1000)
    s = typeInput(s, words: list, value: "x", now: 1100)
    s = typeInput(s, words: list, value: "cd", now: 1200)
    let review = try weakReviewOf(s, words: list)
    XCTAssertEqual(review, WeakReview(date: isoString(Date(timeIntervalSince1970: 1.2)), missed: [MissedWord(word: "cd", count: 1)]))
    XCTAssertTrue(isWeakReview(review))
    let clean = try weakReviewOf(typeInput(typeInput(TypingSession(), words: list, value: "ab", now: 1000), words: list, value: "cd", now: 1100), words: list)
    XCTAssertNil(clean.missed)
    XCTAssertThrowsError(try weakReviewOf(TypingSession(), words: list)) { XCTAssertEqual($0 as? TypleError, TypleError("practiceIncomplete")) }
    let lists = [WordList(id: "a", name: "A", words: list, createdAt: "2026-09-06"), WordList(id: "b", name: "B", words: list, createdAt: "2026-09-06")]
    let set = setWeakReview(lists, listId: "b", review: review)
    XCTAssertNil(set[0].weakReview)
    XCTAssertEqual(set[1].weakReview, review)
    XCTAssertEqual(setWeakReview(lists, listId: "gone", review: review), lists)
    // A review keeps more missed words than a run: every weak word it practised.
    let many = (0..<maxWeakReviewMissed).map { MissedWord(word: "w\($0)", count: 1) }
    XCTAssertTrue(isWeakReview(WeakReview(date: review.date, missed: many)))
    XCTAssertFalse(isWeakReview(WeakReview(date: review.date, missed: many + [MissedWord(word: "more", count: 1)])))
    XCTAssertFalse(isWeakReview(WeakReview(date: "never")))
  }

  func testAListKeepsItsWeakReviewThroughSavingAndDropsOneOfAnotherShape() throws {
    let review = #"{"date":"2026-09-07T00:00:00.000Z","missed":[{"word":"one","count":1}]}"#
    let list = { (weakReview: String) in #"[{"id":"l","name":"L","createdAt":"2026-09-06","words":[{"display":"one","input":"one","annotation":""}],"records":[],"weakReview":\#(weakReview)}]"# }
    let decoded = try decodeWorkspaceFile(file(list(review)), accountId: "g")
    let expected = WeakReview(date: "2026-09-07T00:00:00.000Z", missed: [MissedWord(word: "one", count: 1)])
    XCTAssertEqual(decoded.lists[0].weakReview, expected)
    XCTAssertEqual(try decodeWorkspaceFile(try encodeWorkspaceFile(decoded), accountId: "g").lists[0].weakReview, expected)
    for wrong in [#"{"date":"x"}"#, #"{"date":"2026-09-07T00:00:00.000Z","missed":[{"word":"","count":1}]}"#,
                  #"{"date":"2026-09-07T00:00:00.000Z","other":1}"#, "[]", "null"] {
      XCTAssertNil(try decodeWorkspaceFile(file(list(wrong)), accountId: "g").lists[0].weakReview, wrong)
    }
    // A list without one does not write the key.
    var plain = decoded.lists[0]
    plain.weakReview = nil
    XCTAssertFalse(String(decoding: try JSONEncoder().encode(plain), as: UTF8.self).contains("weakReview"))
    // The editor's copy has none, and does not clear it.
    var edited = plain
    edited.name = "Renamed"
    let saved = try saveList(decoded.lists, edited, editing: true)[0]
    XCTAssertEqual(saved.name, "Renamed")
    XCTAssertEqual(saved.weakReview, expected)
  }
}

// tests/dashboard.test.cjs, with the same records.
final class WeakWordsDashboardTests: XCTestCase {
  private let words3 = ["a", "b", "c"].map { Word(display: $0, input: $0, annotation: "") }

  private func run(_ day: Int, _ missed: [MissedWord], mode: String? = nil) -> StoredRecord {
    StoredRecord(id: "r\(day)", time: 10, date: String(format: "2026-09-%02dT01:00:00Z", day), mistakes: 0, accuracy: 100,
                 wordCount: 2, mode: mode, missed: missed)
  }

  private func list(_ id: String, _ records: [StoredRecord], words: [Word]? = nil) -> WordList {
    WordList(id: id, name: id, words: words ?? [Word(display: "a", input: "a"), Word(display: "b", input: "b")], records: records, createdAt: "2026-09-01")
  }

  private func summary(_ words: [WeakWord]) -> [[String]] { words.map { [$0.word.input, "\($0.runs)", "\($0.count)"] } }

  func testWeakWordsCountTheLatestTenNormalAndRecallRuns() {
    let old = (0..<10).map { run($0 + 10, []) }
    let target = list("w", [
      run(1, [MissedWord(word: "c", count: 9)]), // older than the latest ten
    ] + old + [
      run(21, [MissedWord(word: "b", count: 1), MissedWord(word: "gone", count: 5)]),
      run(22, [MissedWord(word: "b", count: 1)], mode: "recall"),
      run(23, [MissedWord(word: "a", count: 4)]),
      run(24, [MissedWord(word: "c", count: 7)], mode: "writing"),
    ], words: words3)
    XCTAssertEqual(summary(weakWords(target)), [["b", "2", "2"], ["a", "1", "4"]])
    let other = list("o", [run(25, [MissedWord(word: "a", count: 1)])], words: words3)
    XCTAssertEqual(weakLists([other, list("none", [run(26, [])]), target]).map(\.list.id), ["w", "o"])
    XCTAssertEqual(weakRuns, 10)
  }

  func testAReviewOfTheWeakWordsStartsThemAgain() {
    let records = [run(20, [MissedWord(word: "a", count: 2), MissedWord(word: "b", count: 1)]), run(21, [MissedWord(word: "a", count: 1)])]
    let base = list("w", records, words: words3)
    XCTAssertEqual(weakWords(base).map(\.word.input), ["a", "b"])
    // a was missed again in the review, b was typed right.
    var reviewed = base
    reviewed.weakReview = WeakReview(date: "2026-09-22T01:00:00Z", missed: [MissedWord(word: "a", count: 1)])
    XCTAssertEqual(summary(weakWords(reviewed)), [["a", "1", "1"]])
    var clean = base
    clean.weakReview = WeakReview(date: "2026-09-22T01:00:00Z")
    XCTAssertEqual(weakWords(clean), [])
    // A run after the review counts again; both were missed in one run, and c, with more mistakes, comes first.
    var later = reviewed
    later.records = records + [run(23, [MissedWord(word: "c", count: 3)])]
    XCTAssertEqual(summary(weakWords(later)), [["c", "1", "3"], ["a", "1", "1"]])
  }

  func testAtMostThreeWeakLists() {
    let lists = (0..<5).map { list("l\($0)", [run(20, [MissedWord(word: "a", count: 1)])]) }
    XCTAssertEqual(weakLists(lists).map(\.list.id), ["l0", "l1", "l2"])
  }

  func testAWordsMeaningIsWhatFollowsItsDisplayTextAndASlash() {
    XCTAssertEqual(wordMeaning(display: "cat", annotation: " cat / 猫 "), "猫")
    XCTAssertEqual(wordMeaning(display: "cat", annotation: "cat/猫"), "猫")
    XCTAssertEqual(wordMeaning(display: "cat", annotation: "猫"), "猫")
    XCTAssertEqual(wordMeaning(display: "cat", annotation: "category"), "category")
    XCTAssertEqual(wordMeaning(display: "", annotation: " / x "), "/ x")
  }
}
