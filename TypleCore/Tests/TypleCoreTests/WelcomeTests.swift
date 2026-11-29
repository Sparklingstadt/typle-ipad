import XCTest
@testable import TypleCore

/// typle-r's tests/welcome.test.cjs (v2.61.0 and v2.65.0), and the home preview's sample lists (v2.67.0).
final class WelcomeTests: XCTestCase {
  func testEveryChildInterestHasAnEntryPackThatExists() {
    let ids = Set(officialPacks().map(\.catalogId))
    for option in interestOptions {
      for child in option.children {
        let catalogId = try? XCTUnwrap(welcomePackIds[child], child)
        XCTAssertTrue(catalogId.map(ids.contains) ?? false, child)
      }
    }
    for catalogId in starterCatalogIds { XCTAssertTrue(ids.contains(catalogId), catalogId) }
  }

  func testWelcomePacksFollowTheOrderOfTheOptionsWithoutDuplicates() {
    let packs = welcomePacks(["programming/go", "language/en", "programming/go"])
    XCTAssertEqual(packs.map(\.catalogId), ["pack-english-basic-words", "pack-go-syntax-beginner"])
    XCTAssertEqual(welcomePacks([]).count, 0)
    XCTAssertEqual(welcomePacks(["language"]).count, 0)
  }

  func testToggleWelcomeInterestPicksAndDropsTheParent() {
    var interests = toggleWelcomeInterest([], "programming/go")
    XCTAssertEqual(interests, ["programming", "programming/go"])
    interests = toggleWelcomeInterest(interests, "language/ja")
    XCTAssertEqual(interests, ["language", "language/ja", "programming", "programming/go"])
    interests = toggleWelcomeInterest(interests, "programming/go")
    XCTAssertEqual(interests, ["language", "language/ja"])
    XCTAssertTrue(hasChildInterest(interests))
    XCTAssertFalse(hasChildInterest(["language"]))
    XCTAssertEqual(toggleWelcomeInterest(["language"], "unknown"), ["language"])
  }

  func testCarryChecks() {
    XCTAssertEqual(carryChecks(["a"], before: ["a", "b"], after: ["a", "b", "c"]), ["a", "c"])
    XCTAssertEqual(carryChecks([], before: [], after: ["a"]), ["a"])
  }

  func testDemoProgress() {
    XCTAssertEqual(demoProgress("かんじ", elapsed: 0, perCharacter: 120), "")
    XCTAssertEqual(demoProgress("かんじ", elapsed: 250, perCharacter: 120), "かん")
    XCTAssertEqual(demoProgress("かんじ", elapsed: 9999, perCharacter: 120), "かんじ")
  }

  func testShouldWelcome() {
    XCTAssertTrue(shouldWelcome(revision: 0, dismissed: false))
    XCTAssertFalse(shouldWelcome(revision: 0, dismissed: true))
    XCTAssertFalse(shouldWelcome(revision: 1, dismissed: false))
    XCTAssertFalse(shouldWelcome(revision: nil, dismissed: false))
  }

  func testAddOfficialListsKeepsTheListsTheDeviceHas() {
    let mine = WordList(id: "mine", name: "Mine", words: [Word(display: "a", input: "a")], createdAt: "2026-01-01")
    let packs = welcomePacks(["language/ja"])
    let added = addOfficialLists([mine], packs)
    XCTAssertEqual(added.first, mine)
    XCTAssertEqual(added.count, 1 + packs.flatMap(\.lists).count)
    XCTAssertEqual(addOfficialLists(added, packs), added)
    // The Japanese entry pack is typed in romaji.
    XCTAssertTrue(added.dropFirst().allSatisfy { $0.words.allSatisfy { isRomajiTarget($0.input) } })
  }

  func testSampleListsFillTheWeekOnAnyDay() {
    let calendar = Calendar(identifier: .gregorian)
    for offset: Double in [0, 3600, 3 * 86400, 6 * 86400 + 3600] {
      let weekStart = startOfWeek(Date(timeIntervalSince1970: 1_800_000_000), calendar: calendar)
      let now = weekStart.addingTimeInterval(offset + 60)
      let lists = sampleLists(now: now, weekStart: weekStart)
      XCTAssertNoThrow(try validateLists(lists))
      let summary = summarize(lists, now: now, calendar: calendar)
      XCTAssertEqual(summary.weekCount, 8, "\(offset)" as String)
      XCTAssertEqual(lists.flatMap(\.records).count, 11)
    }
  }
}
