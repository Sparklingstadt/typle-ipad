import Foundation
import XCTest
@testable import TypleCore

// tests/packRecords.test.cjs, with the pack filter of tests/records.test.cjs.
final class PackRecordsTests: XCTestCase {
  let stamp = "2026-10-01T00:00:00.000Z"
  let now = parseDate("2026-10-20T00:00:00.000Z")!

  func run(_ id: String, _ date: String, accuracy: Double = 100, device: PracticeDevice? = nil) -> StoredRecord {
    StoredRecord(id: id, time: 5, date: date + "T00:00:00.000Z", accuracy: accuracy, device: device, wordCount: 1)
  }

  func list(_ id: String, _ packId: String, _ records: [StoredRecord] = [], name: String? = nil, levels: [String]? = nil) -> WordList {
    WordList(id: id, name: name ?? id, words: [Word(display: "ls", input: "ls")], records: records, createdAt: stamp, levels: levels, packId: packId)
  }

  func pack(_ id: String, _ name: String? = nil) -> WordPack { WordPack(id: id, name: name ?? id, createdAt: stamp) }
  func rank(_ lists: [WordList], device: String? = nil) -> [ListRanking] { lists.map { listRanking($0, device: device, now: now) } }

  var lists: [WordList] {
    [list("a", "p", [run("a1", "2026-10-02"), run("a2", "2026-10-03")]), list("b", "p"),
     // Best set 2 days ago, with an older run before it.
     list("c", "q", [run("c1", "2026-10-10", accuracy: 90), run("c2", "2026-10-18")])]
  }

  func testTotalsTheListsOfEachPackInSavedOrder() {
    let result = packRankings([pack("p"), pack("empty"), pack("q")], rank(lists))
    XCTAssertEqual(result.map(\.id), ["p", "q"])
    XCTAssertEqual(result[0].items.map(\.id), ["a", "b"])
    XCTAssertEqual(result[0].practiceCount, 2)
    XCTAssertEqual(result[0].practicedListCount, 1)
    XCTAssertEqual(result[0].lastPracticed, parseDate("2026-10-03T00:00:00.000Z"))
    XCTAssertEqual(result[0].improvedCount, 0)
    XCTAssertEqual(result[1].improvedCount, 1)
  }

  func testCountsOnlyTheChosenDevice() {
    let own = [list("a", "p", [run("a1", "2026-10-02", device: PracticeDevice(id: "mac", name: "Mac", layout: "JIS")), run("a2", "2026-10-03")])]
    let mac = packRankings([pack("p")], rank(own, device: "mac"))[0]
    XCTAssertEqual(mac.practiceCount, 1)
    XCTAssertEqual(mac.lastPracticed, parseDate("2026-10-02T00:00:00.000Z"))
    let none = packRankings([pack("p")], rank(own, device: "other"))[0]
    XCTAssertEqual(none.practicedListCount, 0)
    XCTAssertNil(none.lastPracticed)
  }

  func testSortsByRecentNameAndCount() {
    let ranked = packRankings([pack("p", "Zeta"), pack("q", "Alpha"), pack("r", "Mid"), pack("s", "Idle")],
                              rank(lists + [list("d", "r", [run("d1", "2026-10-15"), run("d2", "2026-10-16")]), list("e", "s")]))
    let ids = { (sort: ListSort) in sortPackRankings(ranked, sort: sort, locale: Locale(identifier: "en")).map(\.id) }
    XCTAssertEqual(ids(.recent), ["q", "r", "p", "s"])
    XCTAssertEqual(ids(.name), ["q", "s", "r", "p"])
    XCTAssertEqual(ids(.count), ["q", "r", "p", "s"])
    let idle = packRankings([pack("x"), pack("y")], rank([list("l1", "x"), list("l2", "y")]))
    XCTAssertEqual(sortPackRankings(idle, sort: .recent).map(\.id), ["x", "y"])
  }

  func testMatchesPackListAndLevelNames() {
    let item = packRankings([pack("p", "Linux Basics")], rank([list("a", "p", name: "Files", levels: ["Easy", "Short"]), list("b", "p", name: "Network")]))[0]
    XCTAssertEqual(matchingRankings(item, "linux").map(\.id), ["a", "b"])
    XCTAssertEqual(matchingRankings(item, " ").map(\.id), ["a", "b"])
    XCTAssertEqual(matchingRankings(item, "NETW").map(\.id), ["b"])
    XCTAssertEqual(matchingRankings(item, "short").map(\.id), ["a"])
    XCTAssertTrue(matchingRankings(item, "zzz").isEmpty)
  }

  func testDefaultRankingIsTheLatestOfTheFirstPractisedPack() {
    let packs = packRankings([pack("idle"), pack("p")], rank([
      list("i", "idle"), list("a", "p", [run("a1", "2026-10-02")]), list("b", "p", [run("b1", "2026-10-05")])]))
    XCTAssertEqual(defaultRanking(packs)?.id, "b")
    XCTAssertEqual(defaultRanking([packs[0]])?.id, "i")
    XCTAssertNil(defaultRanking([]))
  }

  func testPackOptionsAndFilter() {
    XCTAssertEqual(packRecordOptions([pack("q"), pack("empty"), pack("p")], lists).map(\.pack.id), ["q", "p"])
    XCTAssertEqual(packRecordOptions([pack("q"), pack("empty")], lists, selected: "empty").map(\.count), [2, 0])
    XCTAssertEqual(filterRows(recordRows(lists), pack: "q", list: nil, device: nil).map(\.record.id), ["c2", "c1"])
    XCTAssertTrue(filterRows(recordRows(lists), pack: "q", list: "a", device: nil).isEmpty)
  }

  func testNextBestAfterDeletingTheBest() {
    let two = list("a", "p", [run("best", "2026-10-02"), run("next", "2026-10-03", accuracy: 90)])
    XCTAssertEqual(nextBest(two, without: two.records[0])?.id, "next")
    XCTAssertNil(nextBest(list("b", "p", [two.records[0]]), without: two.records[0]))
  }
}
