import XCTest
@testable import TypleCore

/// typle-r's tests/welcome.test.cjs (v2.61.0 and v2.65.0), and the home preview's sample lists (v2.67.0).
final class WelcomeTests: XCTestCase {
  func testEveryChildInterestHasAnEntryPackThatExists() {
    let ids = Set(officialPacks().map(\.catalogId))
    for option in interestOptions {
      for child in option.children {
        let catalogId = try? XCTUnwrap(welcomePackIds[child.id], child.id)
        XCTAssertTrue(catalogId.map(ids.contains) ?? false, child.id)
        // The pack fits the interest it is offered for.
        let entry = officialPacks().first { $0.catalogId == catalogId }
        XCTAssertTrue(matchesInterests(category: entry?.pack.category, tags: entry?.pack.tags, [option.id, child.id]), child.id)
      }
    }
    XCTAssertEqual(Set(welcomePackIds.keys), Set(interestOptions.flatMap { $0.children.map(\.id) }))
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

  func testFollowOfficialPacksKeepsTheLibraryAndThePacksFollowedAlready() throws {
    let mine = Library(packs: [WordPack(id: "own", name: "Mine", createdAt: "2026-01-01")],
                       lists: [WordList(id: "mine", name: "Mine", words: [Word(display: "a", input: "a")], createdAt: "2026-01-01", packId: "own")])
    let packs = welcomePacks(["language/ja"])
    let added = try followOfficialPacks(mine, packs)
    XCTAssertEqual(added.lists.first, mine.lists[0])
    XCTAssertEqual(added.lists.count, 1 + packs.flatMap(\.lists).count)
    XCTAssertEqual(added.packs.last?.origin?.catalogId, "pack-japanese-romaji-beginner")
    XCTAssertTrue(added.packs.last?.isFollowed ?? false)
    XCTAssertEqual(try followOfficialPacks(added, packs), added)
    // The Japanese entry pack is typed in romaji.
    XCTAssertTrue(added.lists.dropFirst().allSatisfy { $0.words.allSatisfy { isRomajiTarget($0.input) } })
  }

  func testToggleWelcomeInterestKeepsUnknownIds() {
    XCTAssertEqual(toggleWelcomeInterest(["x/y"], "language/en"), ["language", "language/en", "x/y"])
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
      // Their missed words fill the weak words, as the web app's sample does.
      XCTAssertEqual(weakLists(lists).map { $0.words.map(\.word.input) }, [["git rebase -i", "git add -p", "git commit --amend"], ["idempotent", "deprecate", "throughput"]])
    }
  }
}
