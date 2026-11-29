import XCTest
@testable import TypleCore

/// typle-r's tests/romaji.test.cjs (v2.64.0), on the app's typeInput.
final class RomajiTests: XCTestCase {
  private func words(_ inputs: String...) -> [Word] { inputs.map { Word(display: $0, input: $0) } }

  /// Types `keys` one at a time, as the practice field sends them: the value is always the committed text plus the new key.
  private func typeKeys(_ words: [Word], _ keys: String, _ session: TypingSession = TypingSession()) -> TypingSession {
    var s = session
    for key in keys { s = typeInput(s, words: words, value: s.input + String(key), now: 100) }
    return s
  }

  private func finishes(_ word: String, _ keys: String, file: StaticString = #filePath, line: UInt = #line) {
    let s = typeKeys(words(word), keys)
    XCTAssertEqual(s.finishedAt, 100, "\(word): \(keys) (typed \(s.input), pending \(s.pendingKana))", file: file, line: line)
    XCTAssertEqual(s.mistakes, 0, "\(word): \(keys)", file: file, line: line)
    XCTAssertEqual(s.attempts, keys.count, "\(word): \(keys)", file: file, line: line)
  }

  func testEveryCommonSpellingIsAccepted() {
    let cases: [(String, [String])] = [
      ("し", ["shi", "si", "ci"]), ("ち", ["chi", "ti"]), ("つ", ["tsu", "tu"]), ("ふ", ["fu", "hu"]), ("じ", ["ji", "zi"]),
      ("か", ["ka", "ca"]), ("を", ["wo"]), ("しゃ", ["sha", "sya", "shilya", "sixya"]), ("ちょ", ["cho", "tyo", "cyo", "chixyo"]),
      ("じゅ", ["ju", "zyu", "jyu"]), ("ふぁ", ["fa", "fula", "huxa"]), ("てぃ", ["thi", "texi"]), ("でゅ", ["dhu"]),
      ("うぃ", ["wi", "uli"]), ("ゔ", ["vu"]),
    ]
    for (word, spellings) in cases { for keys in spellings { finishes(word, keys) } }
  }

  func testKatakanaAndTheLongVowelMark() {
    finishes("コーヒー", "ko-hi-")
    finishes("ヴァイオリン", "vaiorinn")
    finishes("ティッシュ", "thisshu")
    finishes("ウェブ", "webu")
  }

  func testSyllabicN() {
    finishes("かんじ", "kanji")
    finishes("かんじ", "kannji")
    finishes("かんじ", "kaxnji")
    finishes("ほんや", "hon'ya")
    finishes("ほんや", "honnya")
    finishes("きんえん", "kinnenn")
    finishes("みかん", "mikann")
    // Before a vowel, y or n a single n would read as a different kana.
    let s = typeKeys(words("きんえん"), "kine")
    XCTAssertEqual(s.input, "き")
    XCTAssertEqual(s.mistakes, 1)
    // At the end of a word the second n is still needed.
    XCTAssertNil(typeKeys(words("みかん"), "mikan").finishedAt)
  }

  func testSmallTsu() {
    finishes("きって", "kitte")
    finishes("きって", "kiltute")
    finishes("きって", "kixtsute")
    finishes("まっちゃ", "maccha")
    finishes("まっちゃ", "mattya")
    finishes("ずっと", "zutto")
    finishes("あっ", "axtu")
    XCTAssertEqual(typeKeys(words("あっ"), "att").mistakes, 2)
  }

  func testMarksSpacesAndLatinLetters() {
    finishes("はい、そうです。", "hai,soudesu.")
    finishes("Tシャツ", "Tshatsu")
    finishes("えっ！？", "extu!?")
    finishes("ねこ　いぬ", "neko inu")
  }

  func testKanaFromAnInputMethodAndMixing() {
    let list = words("かんじ")
    XCTAssertEqual(typeInput(TypingSession(), words: list, value: "かんじ", now: 100).finishedAt, 100)
    var s = typeKeys(list, "ka")
    s = typeInput(s, words: list, value: "かんじ", now: 200)
    XCTAssertEqual(s.finishedAt, 200)
    XCTAssertEqual(s.mistakes, 0)
  }

  func testAWrongKeyIsAMistakeAndKeepsTheKeysSoFar() {
    let list = words("しゃ")
    var s = typeKeys(list, "sh")
    XCTAssertEqual(s.input, "")
    XCTAssertEqual(s.pendingKana, "sh")
    s = typeKeys(list, "x", s)
    XCTAssertTrue(s.missed)
    XCTAssertEqual(s.mistakes, 1)
    XCTAssertEqual(s.pendingKana, "sh")
    XCTAssertEqual(s.wordMistakes.first?.position, 0)
    XCTAssertEqual(s.wordMistakes.first?.typed, "x")
    s = typeKeys(list, "a", s)
    XCTAssertEqual(s.finishedAt, 100)
    XCTAssertFalse(s.missed)
  }

  func testAPendingNIsCommittedAcrossAMistake() {
    let list = words("かんじ")
    var s = typeKeys(list, "kan")
    XCTAssertEqual(s.input, "か")
    XCTAssertEqual(s.pendingKana, "n")
    s = typeKeys(list, "q", s)
    XCTAssertEqual(s.input, "かん")
    XCTAssertEqual(s.mistakes, 1)
    s = typeKeys(list, "ji", s)
    XCTAssertEqual(s.finishedAt, 100)
  }

  func testUpperCaseKeys() {
    finishes("かんじ", "KANJI")
  }

  func testWordsCarryOnWithoutLeakingPendingKeys() {
    let list = words("ねこ", "いぬ")
    let s = typeInput(TypingSession(), words: list, value: "nekoinu", now: 100)
    XCTAssertEqual(s.finishedAt, 100)
    XCTAssertEqual(s.mistakes, 0)
    let next = typeKeys(list, "nek")
    XCTAssertEqual(next.index, 0)
    XCTAssertEqual(typeKeys(list, "o", next).romajiTyped, "")
  }

  // Only correct kana are in the field, so deleting has nothing to take back (typle-r's typeInput).
  func testDeletingDoesNothing() {
    let list = words("かんじ")
    let s = typeKeys(list, "kan")
    XCTAssertEqual(s.pendingKana, "n")
    XCTAssertEqual(typeInput(s, words: list, value: "", now: 100), s)
  }

  func testCandidates() {
    XCTAssertNil(kanaCandidates(["漢"], 0))
    XCTAssertEqual(kanaCandidates(["き", "ゃ"], 0)?.map(\.romaji).prefix(2), ["kya", "ki"])
  }

  func testIsRomajiTarget() {
    XCTAssertTrue(isRomajiTarget("かんじ"))
    XCTAssertTrue(isRomajiTarget("Tシャツ"))
    XCTAssertFalse(isRomajiTarget("hello"))
    XCTAssertFalse(isRomajiTarget("漢字かな"))
  }

  func testGuide() {
    XCTAssertEqual(romajiGuide("かんじ", position: 0, typed: "", pending: ""), RomajiGuide(typed: "", rest: "kanji"))
    XCTAssertEqual(romajiGuide("しゃしん", position: 0, typed: "s", pending: "s"), RomajiGuide(typed: "s", rest: "hashinn"))
    XCTAssertEqual(romajiGuide("しゃしん", position: 0, typed: "sy", pending: "sy"), RomajiGuide(typed: "sy", rest: "ashinn"))
    XCTAssertEqual(romajiGuide("きって", position: 1, typed: "ki", pending: ""), RomajiGuide(typed: "ki", rest: "tte"))
    XCTAssertEqual(romajiGuide("かんじ", position: 1, typed: "kan", pending: "n"), RomajiGuide(typed: "kan", rest: "ji"))
    XCTAssertEqual(romajiGuide("かんな", position: 1, typed: "ka", pending: ""), RomajiGuide(typed: "ka", rest: "nnna"))
    XCTAssertEqual(romajiGuide("コーヒー", position: 0, typed: "", pending: ""), RomajiGuide(typed: "", rest: "ko-hi-"))
    XCTAssertNil(romajiGuide("漢字", position: 0, typed: "", pending: ""))
  }

  func testOtherWordsKeepOnlyCorrectCharacters() {
    let list = words("go")
    let s = typeInput(TypingSession(), words: list, value: "gx", now: 100)
    XCTAssertEqual(s.input, "g")
    XCTAssertEqual(s.mistakes, 1)
    XCTAssertTrue(s.missed)
  }
}

extension RomajiTests {
  func testSpellingsForTheExplanation() {
    XCTAssertEqual(romajiSpellings("し"), ["shi", "si", "ci"])
    XCTAssertEqual(romajiSpellings("ー"), ["-"])
    XCTAssertTrue(romajiExamples.allSatisfy { !romajiSpellings($0).isEmpty })
  }
}
