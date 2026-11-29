import Foundation
import XCTest
@testable import TypleCore

// typle-r's tests/typing.test.cjs (v2.71): only correct characters enter the input, simple input, ignoring case,
// recall (reveal and conceal) and the words that went wrong.
final class TypingRulesTests: XCTestCase {
  private func words(_ inputs: String...) -> [Word] { inputs.map { Word(display: $0, input: $0) } }
  private let simple = TypingOptions(ignoreAccents: true)

  func testAPauseIsLeftOutOfElapsedTimeSpeedAndTheResult() {
    let list = words("ab", "c")
    XCTAssertNil(pauseSession(TypingSession(), now: 500).pausedAt)
    var s = typeInput(TypingSession(), words: list, value: "a", now: 1000)
    s = pauseSession(s, now: 3000)
    XCTAssertEqual(pauseSession(s, now: 4000), s)
    XCTAssertEqual(elapsedTime(s, now: 60000), 2000)
    XCTAssertEqual(typingSpeed(s, now: 60000), 30)
    s = resumeSession(s, now: 63000)
    XCTAssertNil(s.pausedAt)
    XCTAssertEqual(elapsedTime(s, now: 64000), 3000)
    XCTAssertEqual(resumeSession(s, now: 70000), s)
    s = typeInput(s, words: list, value: "ab", now: 64000)
    s = typeInput(s, words: list, value: "c", now: 65000)
    XCTAssertEqual(sessionResult(s), SessionResult(time: 4, mistakes: 0, accuracy: 100))
    XCTAssertEqual(pauseSession(s, now: 66000), s)
  }

  func testTypingWhilePausedResumesTheClockFirst() {
    let list = words("abc")
    var s = pauseSession(typeInput(TypingSession(), words: list, value: "a", now: 1000), now: 2000)
    s = typeInput(s, words: list, value: "ab", now: 12000)
    XCTAssertNil(s.pausedAt)
    XCTAssertEqual(elapsedTime(s, now: 12000), 1000)
  }

  func testAWrongKeyIsAMistakeThatKeepsThePosition() {
    let list = words("Hello", "World")
    var s = typeInput(TypingSession(), words: list, value: "Hell", now: 1000)
    s = typeInput(s, words: list, value: "Hellx", now: 1100)
    XCTAssertEqual(s.input, "Hell")
    XCTAssertTrue(s.missed)
    XCTAssertEqual(compareInput(target: "Hello", typed: s.input, missed: s.missed).states, [.done, .done, .done, .done, .currentError])
    XCTAssertEqual(compareInput(target: "Hello", typed: s.input, missed: s.missed).errorIndex, 4)
    // Backspace has nothing to take back.
    XCTAssertEqual(typeInput(s, words: list, value: "Hel", now: 1200), s)
    s = typeInput(s, words: list, value: "Hello", now: 1300)
    XCTAssertEqual(s.index, 1)
    XCTAssertEqual(s.input, "")
    XCTAssertFalse(s.missed)
    XCTAssertEqual(s.mistakes, 1)
    XCTAssertEqual(s.attempts, 6)
    // Keys committed together carry on into the next word.
    s = typeInput(TypingSession(), words: list, value: "HelloWo", now: 0)
    XCTAssertEqual(s.index, 1)
    XCTAssertEqual(s.input, "Wo")
  }

  func testSimpleInputLetsALatinLetterStandForItsAccentedForm() {
    let list = words("día", "ř")
    var s = typeInput(TypingSession(), words: list, value: "di", now: 1000, options: simple)
    // The accented character is what goes into the input, so the word still completes.
    XCTAssertEqual(s.input, "dí")
    XCTAssertEqual(s.mistakes, 0)
    s = typeInput(s, words: list, value: "día", now: 1100, options: simple)
    XCTAssertEqual(s.index, 1)
    s = typeInput(s, words: list, value: "r", now: 1200, options: simple)
    XCTAssertNotNil(s.finishedAt)
    XCTAssertEqual(s.mistakes, 0)
    XCTAssertEqual(typeInput(TypingSession(), words: list, value: "dí", now: 0, options: simple).input, "dí")
    XCTAssertEqual(typeInput(TypingSession(), words: list, value: "do", now: 0, options: simple).mistakes, 1)
  }

  func testAccentsStillCountWithoutSimpleInput() {
    let s = typeInput(TypingSession(), words: words("ñ"), value: "n", now: 0)
    XCTAssertEqual(s.mistakes, 1)
    XCTAssertEqual(s.input, "")
  }

  func testOnlyLatinLettersAreFolded() {
    for (typed, target) in [("i", "í"), ("o", "ó"), ("n", "ñ"), ("c", "č"), ("u", "ů"), ("E", "É")] {
      XCTAssertTrue(matchesCharacter(typed, target, options: simple), "\(typed) \(target)")
    }
    for (typed, target) in [("か", "が"), ("e", "É"), ("é", "e"), ("é", "ě"), ("i", "o")] {
      XCTAssertFalse(matchesCharacter(typed, target, options: simple), "\(typed) \(target)")
    }
  }

  func testIgnoringCaseAddsTheCharacterOfTheWord() {
    let list = words("Ab")
    var s = typeInput(TypingSession(), words: list, value: "aB", now: 0, options: TypingOptions(ignoreCase: true))
    XCTAssertEqual(s.mistakes, 0)
    XCTAssertNotNil(s.finishedAt)
    XCTAssertEqual(typeInput(TypingSession(), words: list, value: "a", now: 0).mistakes, 1)
    s = typeInput(TypingSession(), words: list, value: "a", now: 0, options: TypingOptions(ignoreCase: true))
    XCTAssertEqual(s.input, "A")
  }

  func testIgnoringCaseCombinesWithSimpleInput() {
    XCTAssertTrue(matchesCharacter("é", "É", options: TypingOptions(ignoreCase: true)))
    XCTAssertFalse(matchesCharacter("e", "É", options: TypingOptions(ignoreCase: true)))
    XCTAssertTrue(matchesCharacter("e", "É", options: TypingOptions(ignoreAccents: true, ignoreCase: true)))
    XCTAssertTrue(matchesCharacter("C", "č", options: TypingOptions(ignoreAccents: true, ignoreCase: true)))
    XCTAssertFalse(matchesCharacter("b", "A", options: TypingOptions(ignoreAccents: true, ignoreCase: true)))
  }

  func testSharpSAcceptsSsAcrossKeystrokes() {
    let list = words("groß", "Straße")
    var s = typeInput(TypingSession(), words: list, value: "gros", now: 1000, options: simple)
    XCTAssertEqual(s.input, "gro")
    XCTAssertEqual(s.index, 0)
    XCTAssertEqual(s.mistakes, 0)
    s = typeInput(s, words: list, value: s.input + "s", now: 1100, options: simple)
    XCTAssertEqual(s.index, 1)
    s = typeInput(s, words: list, value: "Strasse", now: 1200, options: simple)
    XCTAssertNotNil(s.finishedAt)
    XCTAssertEqual(s.mistakes, 0)
    XCTAssertEqual(s.attempts, 12)
  }

  func testSharpSRequiresBothLettersAndRecoversFromAWrongSecondLetter() {
    let list = words("ßa")
    var s = typeInput(TypingSession(), words: list, value: "s", now: 0, options: simple)
    s = typeInput(s, words: list, value: "a", now: 100, options: simple)
    XCTAssertEqual(s.input, "")
    XCTAssertEqual(s.mistakes, 1)
    XCTAssertTrue(s.missed)
    s = typeInput(s, words: list, value: "sa", now: 200, options: simple)
    XCTAssertEqual(s.input, "ßa")
    XCTAssertFalse(s.missed)
    XCTAssertNotNil(s.finishedAt)
    XCTAssertEqual(s.mistakes, 1)
  }

  func testSharpSAlternativesRespectTheSettings() {
    for options in [TypingOptions(), TypingOptions(ignoreCase: true)] {
      let s = typeInput(TypingSession(), words: words("ß"), value: "ss", now: 0, options: options)
      XCTAssertNil(s.finishedAt)
      XCTAssertEqual(s.mistakes, 2)
    }
    XCTAssertEqual(typeInput(TypingSession(), words: words("ß"), value: "SS", now: 0, options: simple).mistakes, 2)
    let cases: [(String, String, TypingOptions)] = [
      ("ß", "ß", TypingOptions()),
      ("ß", "ß", simple),
      ("ẞ", "SS", simple),
      ("ß", "Ss", TypingOptions(ignoreAccents: true, ignoreCase: true)),
      ("ẞ", "ss", TypingOptions(ignoreAccents: true, ignoreCase: true)),
    ]
    for (target, value, options) in cases {
      let s = typeInput(TypingSession(), words: words(target), value: value, now: 0, options: options)
      XCTAssertNotNil(s.finishedAt, "\(target): \(value)")
      XCTAssertEqual(s.mistakes, 0)
    }
  }

  func testQuestionMarkStandsForTheSpanishOpeningQuestionMark() {
    let list = words("¿Qué?")
    var s = typeInput(TypingSession(), words: list, value: "?", now: 0, options: simple)
    XCTAssertEqual(s.input, "¿")
    XCTAssertEqual(s.mistakes, 0)
    s = typeInput(s, words: list, value: s.input + "Que?", now: 100, options: simple)
    XCTAssertEqual(s.input, "¿Qué?")
    XCTAssertNotNil(s.finishedAt)
    XCTAssertEqual(s.mistakes, 0)
    XCTAssertEqual(s.attempts, 5)
  }

  func testOpeningQuestionMarkNeedsSimpleInputAndIsOneWay() {
    for options in [TypingOptions(), TypingOptions(ignoreCase: true)] {
      let s = typeInput(TypingSession(), words: words("¿"), value: "?", now: 0, options: options)
      XCTAssertEqual(s.input, "")
      XCTAssertEqual(s.mistakes, 1)
      XCTAssertNil(s.finishedAt)
    }
    XCTAssertFalse(matchesCharacter("¿", "?", options: simple))
    for options in [TypingOptions(), simple] {
      XCTAssertEqual(typeInput(TypingSession(), words: words("¿"), value: "¿", now: 0, options: options).finishedAt, 0)
    }
  }

  func testTheRussianAlphabetThroughLatinKeystrokes() {
    let list = words("абвгдеёжзийклмнопрстуфхцчшщъыьэюя")
    let latin = #"abvgdeyozhziyklmnoprstufkhtschshshch"y'eyuya"#
    var s = TypingSession()
    for char in latin { s = typeInput(s, words: list, value: s.input + String(char), now: 100, options: simple) }
    XCTAssertEqual(s.input, list[0].input)
    XCTAssertEqual(s.finishedAt, 100)
    XCTAssertEqual(s.mistakes, 0)
    XCTAssertEqual(s.attempts, latin.count)
  }

  func testCyrillicAcceptsBatchedTextAcrossWords() {
    let s = typeInput(TypingSession(), words: words("привет", "школа", "я"), value: "privetshkolaya", now: 100, options: simple)
    XCTAssertEqual(s.index, 2)
    XCTAssertEqual(s.input, "я")
    XCTAssertEqual(s.finishedAt, 100)
    XCTAssertEqual(s.mistakes, 0)
  }

  func testCyrillicMultiKeyInputWaitsAndKeepsProgressAfterAMistake() {
    let list = words("ща")
    var s = typeInput(TypingSession(), words: list, value: "sh", now: 100, options: simple)
    XCTAssertEqual(s.input, "")
    XCTAssertNil(s.finishedAt)
    XCTAssertEqual(s.mistakes, 0)
    s = typeInput(s, words: list, value: "x", now: 200, options: simple)
    XCTAssertEqual(s.input, "")
    XCTAssertTrue(s.missed)
    s = typeInput(s, words: list, value: "cha", now: 300, options: simple)
    XCTAssertEqual(s.input, "ща")
    XCTAssertEqual(s.finishedAt, 300)
    XCTAssertFalse(s.missed)
    XCTAssertEqual(s.mistakes, 1)
    XCTAssertEqual(s.attempts, 6)
  }

  func testDirectCyrillicInputCompletesAPendingTransliteration() {
    let list = words("шя")
    var s = typeInput(TypingSession(), words: list, value: "s", now: 100, options: simple)
    s = typeInput(s, words: list, value: "шya", now: 200, options: simple)
    XCTAssertEqual(s.input, "шя")
    XCTAssertEqual(s.finishedAt, 200)
    XCTAssertEqual(s.mistakes, 0)
    XCTAssertEqual(typeInput(TypingSession(), words: list, value: "шя", now: 100).finishedAt, 100)
  }

  func testCyrillicAlternativesRespectTheSettings() {
    for options in [TypingOptions(), TypingOptions(ignoreCase: true)] {
      let s = typeInput(TypingSession(), words: words("я"), value: "ya", now: 100, options: options)
      XCTAssertNil(s.finishedAt)
      XCTAssertEqual(s.mistakes, 2)
    }
    let cases: [(String, String, TypingOptions)] = [
      ("Яна", "Yana", simple),
      ("Ш", "Sh", simple),
      ("Ш", "SH", simple),
      ("Ш", "sh", TypingOptions(ignoreAccents: true, ignoreCase: true)),
      ("я", "YA", TypingOptions(ignoreAccents: true, ignoreCase: true)),
    ]
    for (target, value, options) in cases {
      let s = typeInput(TypingSession(), words: words(target), value: value, now: 100, options: options)
      XCTAssertEqual(s.finishedAt, 100, "\(target): \(value)")
      XCTAssertEqual(s.mistakes, 0)
    }
    XCTAssertNil(typeInput(TypingSession(), words: words("Я"), value: "ya", now: 100, options: simple).finishedAt)
    XCTAssertNil(typeInput(TypingSession(), words: words("я"), value: "Ya", now: 100, options: simple).finishedAt)
    XCTAssertTrue(matchesCharacter("p", "п", options: simple))
    XCTAssertTrue(matchesCharacter("ya", "я", options: simple))
    XCTAssertFalse(matchesCharacter("п", "p", options: simple))
  }

  func testSimpleInputKeysListsEachFoldedCharacterOnce() {
    func keys(_ text: String) -> [[String]] { simpleInputKeys(text).map { [$0.character, $0.key] } }
    XCTAssertEqual(keys("café crème"), [["é", "e"], ["è", "e"]])
    XCTAssertEqual(keys("Шишка"), [["Ш", "Sh"], ["и", "i"], ["ш", "sh"], ["к", "k"], ["а", "a"]])
    XCTAssertEqual(keys("¿Straße?"), [["¿", "?"], ["ß", "ss"]])
    // Plain letters, kana and letters without a plain base (ł) have nothing to show.
    XCTAssertEqual(keys("hello がか łódź"), [["ó", "o"], ["ź", "z"]])
  }

  func testRevealAnswerAddsTheUntypedCharactersOnce() {
    let list = words("pwd")
    let s = typeInput(TypingSession(), words: list, value: "p", now: 1000)
    let revealed = revealAnswer(s, words: list, now: 1500)
    XCTAssertEqual(revealed.attempts, s.attempts + 2)
    XCTAssertEqual(revealed.mistakes, s.mistakes + 2)
    XCTAssertTrue(revealed.revealed)
    XCTAssertEqual(revealAnswer(revealed, words: list, now: 1600), revealed)
  }

  func testTypingAfterRevealingStillCountsWrongKeys() {
    let list = words("pwd")
    var s = revealAnswer(typeInput(TypingSession(), words: list, value: "p", now: 1000), words: list, now: 1500)
    let before = s.mistakes
    s = typeInput(s, words: list, value: "px", now: 2000)
    XCTAssertEqual(s.mistakes, before + 1)
  }

  func testMovingToTheNextWordClearsRevealed() {
    let list = words("ab", "cd")
    var s = revealAnswer(TypingSession(), words: list, now: 1000)
    XCTAssertTrue(s.revealed)
    s = typeInput(s, words: list, value: "ab", now: 2000)
    XCTAssertEqual(s.index, 1)
    XCTAssertFalse(s.revealed)
    XCTAssertEqual(revealAnswer(s, words: list, now: 3000).mistakes, s.mistakes + 2)
  }

  func testRevealingStartsTheClock() {
    XCTAssertEqual(revealAnswer(TypingSession(), words: words("ab"), now: 1234).startedAt, 1234)
  }

  func testRevealingResumesAPause() {
    let list = words("abc")
    let paused = pauseSession(typeInput(TypingSession(), words: list, value: "a", now: 1000), now: 2000)
    let s = revealAnswer(paused, words: list, now: 5000)
    XCTAssertNil(s.pausedAt)
    XCTAssertEqual(elapsedTime(s, now: 5000), 1000)
  }

  func testConcealCharactersHidesUntypedCharactersButKeepsSpaces() {
    let part = compareInput(target: "cp -r", typed: "c")
    XCTAssertEqual(concealCharacters(part.characters, part.states), ["c", "＿", " ", "＿", "＿"])
    let full = compareInput(target: "cp -r", typed: "cp -r")
    XCTAssertEqual(concealCharacters(full.characters, full.states), ["c", "p", " ", "-", "r"])
  }

  func testWordMistakesKeepEachWrongWordOnce() {
    let list = words("ab", "cd", "ef")
    var s = typeInput(TypingSession(), words: list, value: "a", now: 1000)
    s = typeInput(s, words: list, value: "ax", now: 1100)
    s = typeInput(s, words: list, value: "ay", now: 1200)
    s = typeInput(s, words: list, value: "ab", now: 1300)
    s = typeInput(s, words: list, value: "c", now: 1400)
    s = typeInput(s, words: list, value: "cd", now: 1500)
    XCTAssertEqual(s.wordMistakes, [WordMistake(index: 0, count: 2, position: 1, typed: "x")])
    s = revealAnswer(s, words: list, now: 1600)
    XCTAssertEqual(s.wordMistakes[1], WordMistake(index: 2, count: 0, revealed: true))
    s = typeInput(s, words: list, value: "q", now: 1700)
    XCTAssertEqual(s.wordMistakes[1], WordMistake(index: 2, count: 1, position: 0, typed: "q", revealed: true))
    XCTAssertEqual(TypingSession().wordMistakes, [])
  }

  // tests/writing.test.cjs: a wrong answer and a skip are noted for the word.
  func testWritingNotesWrongAnswersAndSkips() {
    let list = words("你好", "谢谢")
    var s = judgeWriting(TypingSession(), words: list, candidates: ["你", "妳"], now: 1000, language: .zhHans,
                         options: TypingOptions(), explicit: true)
    XCTAssertEqual(s.wordMistakes, [WordMistake(index: 0, count: 1, typed: "你")])
    s = skipWord(s, words: list, now: 1100)
    XCTAssertEqual(s.wordMistakes, [WordMistake(index: 0, count: 1, typed: "你", skipped: true)])
    s = skipWord(s, words: list, now: 1200)
    XCTAssertEqual(s.wordMistakes.last, WordMistake(index: 1, count: 0, skipped: true))
    XCTAssertEqual(missedWords(s, words: list), [MissedWord(word: "你好", count: 1), MissedWord(word: "谢谢", count: 1)])
  }

  // tests/practiceView.test.cjs
  func testCurrentMode() {
    XCTAssertEqual(currentMode(writing: true, started: true, runMode: .recall, chosen: .normal), .writing)
    XCTAssertEqual(currentMode(writing: false, started: true, runMode: .recall, chosen: .normal), .recall)
    XCTAssertEqual(currentMode(writing: false, started: true, runMode: nil, chosen: .recall), .recall)
    XCTAssertEqual(currentMode(writing: false, started: false, runMode: .normal, chosen: .recall), .recall)
  }
}

// tests/recallPrompt.test.cjs
final class RecallPromptTests: XCTestCase {
  func testRecallPrompt() {
    let cases: [(String, String, String, String)] = [
      ("apple", "apple", "apple / りんご", "りんご"),
      ("苹果", "pingguo", "píngguǒ / りんご", "りんご"),
      ("阿富汗", "afuhan", "Āfùhàn / アフガニスタン", "アフガニスタン"),
      ("cp -r src dst", "cp -r src dst", "cp：ファイルをコピー", "＿＿：ファイルをコピー"),
      ("git status", "git status", "Git の状態を見る", "＿＿ の状態を見る"),
      ("42601", "42601", "syntax_error：構文エラー", "syntax_error：構文エラー"),
      ("ls", "ls", "ls", ""),
      ("hello", "hello", "", ""),
    ]
    for (display, input, annotation, expected) in cases {
      XCTAssertEqual(recallPrompt(Word(display: display, input: input, annotation: annotation)), expected, annotation)
    }
  }

  func testLongerCandidateWinsAndAccentsAreKeptWhereNotReplaced() {
    XCTAssertEqual(recallPrompt(Word(display: "cp", input: "cp -r src dst", annotation: "cp -r src dst と cp を使う")), "＿＿ と ＿＿ を使う")
    XCTAssertEqual(recallPrompt(Word(display: "x", input: "x", annotation: "Éx は x")), "Éx は x")
  }

  func testAccentedTextIsReplacedWholeWithItsMarks() {
    // The answer is found in the folded text and replaced in the original, accents and all.
    XCTAssertEqual(recallPrompt(Word(display: "x", input: "cafe", annotation: "Café au lait")), "＿＿ au lait")
    XCTAssertEqual(recallPrompt(Word(display: "x", input: "pingguo", annotation: "píngguǒ：りんご")), "＿＿：りんご")
  }

  func testRecallDisplayHint() {
    XCTAssertEqual(recallDisplayHint(Word(display: "苹果", input: "pingguo")), "苹果")
    XCTAssertEqual(recallDisplayHint(Word(display: "java - version", input: "java -version")), "")
    XCTAssertEqual(recallDisplayHint(Word(display: "apple", input: "apple")), "")
    XCTAssertEqual(recallDisplayHint(Word(display: "苹果", input: "pingguo", inputType: "code")), "")
  }
}
