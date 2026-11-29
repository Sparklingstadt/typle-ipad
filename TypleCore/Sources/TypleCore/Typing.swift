import Foundation

/// One run through a list (src/lib/typing.ts). Times are milliseconds since 1970.
public struct TypingSession: Equatable, Sendable {
  public var index = 0
  public var input = ""
  public var startedAt: Double?
  public var finishedAt: Double?
  public var attempts = 0
  public var mistakes = 0
  /// When the practice was paused mid-run; the clock stands still until it is resumed.
  public var pausedAt: Double?
  /// The last key did not match the next character (or the last check did not match, in handwriting); it stays marked
  /// until the right character is typed, the word is judged again or another word starts.
  public var missed = false
  /// Romaji keys accepted for the current kana that do not make a whole kana yet; only complete kana enter input.
  public var pendingKana = ""
  /// Every romaji key accepted for the current word, for the romaji guide. Cleared when the next word starts.
  public var romajiTyped = ""
  /// The first s of the two-key alternative for ß has been accepted; input stays at the target position.
  public var pendingSharpS = false
  /// Accepted Latin keys for the current Cyrillic letter (simple input); only complete letters enter input.
  public var pendingCyrillic = ""
  /// The answer of the current word was revealed (recall); cleared when the next word starts.
  public var revealed = false
  /// The words that went wrong in this run, in the order they were practised. Kept for the result and the record.
  public var wordMistakes: [WordMistake] = []

  public init() {}
}

/// How a word of the run went wrong. `count` is its wrong keys (typing) or wrong answers (writing); `position` and
/// `typed` are the first wrong key: the index of the character it should have been and the key pressed instead. A word
/// can also be listed with no wrong key, when its answer was revealed (recall) or it was skipped (writing).
public struct WordMistake: Equatable, Sendable {
  public var index: Int
  public var count: Int
  public var position: Int?
  public var typed: String?
  public var revealed: Bool
  public var skipped: Bool

  public init(index: Int, count: Int, position: Int? = nil, typed: String? = nil, revealed: Bool = false, skipped: Bool = false) {
    self.index = index
    self.count = count
    self.position = position
    self.typed = typed
    self.revealed = revealed
    self.skipped = skipped
  }
}

/// Stops the clock of a running session. Before the first character or after the last there is nothing to stop.
public func pauseSession(_ session: TypingSession, now: Double) -> TypingSession {
  guard session.startedAt != nil, session.finishedAt == nil, session.pausedAt == nil else { return session }
  var paused = session
  paused.pausedAt = now
  return paused
}

/// Moves startedAt on by the length of the pause, so elapsed time, speed and the recorded time all leave it out.
public func resumeSession(_ session: TypingSession, now: Double) -> TypingSession {
  guard let pausedAt = session.pausedAt, let startedAt = session.startedAt else { return session }
  var resumed = session
  resumed.startedAt = startedAt + max(0, now - pausedAt)
  resumed.pausedAt = nil
  return resumed
}

/// Milliseconds of practice so far: up to the finish, or to the pause while paused.
public func elapsedTime(_ session: TypingSession, now: Double) -> Double {
  guard let startedAt = session.startedAt else { return 0 }
  return max(0, (session.finishedAt ?? session.pausedAt ?? now) - startedAt)
}

public struct TypingOptions: Equatable, Sendable {
  /// Simple input: plain Latin letters for accents and Cyrillic, ss for ß, and ? for ¿.
  public var ignoreAccents: Bool
  /// Upper and lower case count as the same letter (a for A, É for é).
  public var ignoreCase: Bool

  public init(ignoreAccents: Bool = false, ignoreCase: Bool = false) {
    self.ignoreAccents = ignoreAccents
    self.ignoreCase = ignoreCase
  }
}

/// The blocks of Unicode's Latin script, for `\p{Script=Latin}`, which Swift has no property for.
private let latinRanges: [ClosedRange<UInt32>] = [
  0x41...0x5A, 0x61...0x7A, 0xAA...0xAA, 0xBA...0xBA, 0xC0...0xD6, 0xD8...0xF6, 0xF8...0x24F, 0x250...0x2AF,
  0x1D00...0x1D7F, 0x1E00...0x1EFF, 0x2C60...0x2C7F, 0xA720...0xA7FF, 0xAB30...0xAB6F, 0xFF21...0xFF3A, 0xFF41...0xFF5A,
]

/// A Latin letter with its accents and other marks taken off, or nil for anything else. Only Latin letters are folded:
/// kana such as が also split into a base and a mark, and か must not count for it.
public func latinBase(_ char: String) -> String? {
  let base = char.decomposedStringWithCanonicalMapping.unicodeScalars.filter { scalar in
    ![.nonspacingMark, .spacingMark, .enclosingMark].contains(scalar.properties.generalCategory)
  }
  guard base.count == 1, let scalar = base.first, latinRanges.contains(where: { $0.contains(scalar.value) }) else { return nil }
  return String(scalar)
}

public let cyrillicLatin: [String: String] = [
  "а": "a", "б": "b", "в": "v", "г": "g", "д": "d", "е": "e", "ё": "yo", "ж": "zh", "з": "z",
  "и": "i", "й": "y", "к": "k", "л": "l", "м": "m", "н": "n", "о": "o", "п": "p", "р": "r",
  "с": "s", "т": "t", "у": "u", "ф": "f", "х": "kh", "ц": "ts", "ч": "ch", "ш": "sh", "щ": "shch",
  "ъ": "\"", "ы": "y", "ь": "'", "э": "e", "ю": "yu", "я": "ya",
]

public func cyrillicAlternatives(_ target: String) -> [String] {
  let lower = target.lowercased()
  guard let latin = cyrillicLatin[lower] else { return [] }
  // Capital letters accept title case (Sh) and all caps (SH).
  return target == lower ? [latin] : [latin.prefix(1).uppercased() + latin.dropFirst(), latin.uppercased()]
}

public func matchesCharacter(_ typed: String, _ target: String, options: TypingOptions = TypingOptions()) -> Bool {
  let typed = options.ignoreCase ? typed.lowercased() : typed
  let target = options.ignoreCase ? target.lowercased() : target
  if typed.unicodeScalars.elementsEqual(target.unicodeScalars) { return true }
  guard options.ignoreAccents else { return false }
  if target == "¿" && typed == "?" { return true }
  if cyrillicAlternatives(target).contains(where: { $0.unicodeScalars.elementsEqual(typed.unicodeScalars) }) { return true }
  return latinBase(target).map { $0.unicodeScalars.elementsEqual(typed.unicodeScalars) } ?? false
}

/// The characters to type differ by code point, as JavaScript compares them, so composed and decomposed forms stay
/// different (Swift's `==` on String would treat them as equal).
func sameText(_ a: String, _ b: String) -> Bool {
  a.unicodeScalars.elementsEqual(b.unicodeScalars)
}

/// The characters of `text` that simple input lets you type with other keys, each once and in order, with the key to
/// press: [("é", "e"), ("ш", "sh")]. Capitals show their title case (Ш → Sh).
public func simpleInputKeys(_ text: String) -> [(character: String, key: String)] {
  var keys: [(character: String, key: String)] = []
  for char in scalarStrings(text) {
    if keys.contains(where: { sameText($0.character, char) }) { continue }
    let key = char == "ß" ? "ss" : char == "¿" ? "?" : cyrillicAlternatives(char).first ?? latinBase(char)
    if let key, !sameText(key, char) { keys.append((char, key)) }
  }
  return keys
}

/// Adds to the entry of the current word, making it on its first mistake. The first wrong key stays as it was.
public func noteMistake(_ session: TypingSession, wrong: (position: Int?, typed: String)? = nil, revealed: Bool = false,
                        skipped: Bool = false) -> [WordMistake] {
  var list = session.wordMistakes
  let found = list.firstIndex { $0.index == session.index }
  var entry = found.map { list[$0] } ?? WordMistake(index: session.index, count: 0)
  if let wrong {
    entry.count += 1
    if entry.typed == nil {
      entry.typed = wrong.typed
      if let position = wrong.position { entry.position = position }
    }
  }
  if revealed { entry.revealed = true }
  if skipped { entry.skipped = true }
  if let found { list[found] = entry } else { list.append(entry) }
  return list
}

/// Applies the input field's new value (typeInput in src/lib/typing.ts). Only what was added since the last call counts
/// as new keys. A key that matches the next character moves on, any other key is a mistake and leaves the position where
/// it was, so `input` only ever holds correct characters. Removing characters does nothing: there is no wrong input to
/// take back. A key matched without its accent adds the character it stands for, so `input` still reads as the word.
/// Kana are typed in romaji (Romaji.swift) or committed as kana through an input method.
public func typeInput(_ current: TypingSession, words: [Word], value: String, now: Double,
                      options: TypingOptions = TypingOptions()) -> TypingSession {
  guard current.finishedAt == nil, current.index < words.count else { return current }
  let previous = current.input.codePoints
  let next = value.codePoints
  var common = 0
  while common < previous.count && common < next.count && previous[common] == next[common] { common += 1 }
  let inserted = next[common...].map { String($0) }
  guard !inserted.isEmpty else { return current }
  // Typing always runs the clock, even if the input was not focused through the usual event.
  var session = resumeSession(current, now: now)
  if session.startedAt == nil { session.startedAt = now }
  // Moves on to the next word, or finishes, once `input` is the whole word.
  func advance(_ value: TypingSession, _ target: String) -> TypingSession {
    guard sameText(value.input, target) else { return value }
    var moved = value
    if moved.index == words.count - 1 {
      moved.finishedAt = now
    } else {
      moved.index += 1
      moved.input = ""
      moved.revealed = false
      moved.pendingKana = ""
      moved.romajiTyped = ""
    }
    return moved
  }
  func mistake(_ value: TypingSession, position: Int, typed: String) -> TypingSession {
    var wrong = value
    wrong.wordMistakes = noteMistake(value, wrong: (position, typed))
    wrong.attempts += 1
    wrong.mistakes += 1
    wrong.missed = true
    return wrong
  }
  for char in inserted {
    if session.finishedAt != nil { break }
    let target = words[session.index].input
    let chars = scalarStrings(target)
    let position = session.input.unicodeScalars.count
    let expected: String? = position < chars.count ? chars[position] : nil
    // Kana are typed in romaji (or committed as kana through an input method, matched below like any character).
    if let expected, !sameText(char, expected), let kana = feedKana(chars, position, pending: session.pendingKana, key: char) {
      session.input += kana.committed
      session.pendingKana = kana.pending
      if !kana.ok {
        session = mistake(session, position: session.input.unicodeScalars.count, typed: char)
        continue
      }
      session.romajiTyped += char.lowercased()
      session.attempts += 1
      session.missed = false
      session = advance(session, target)
      continue
    }
    var cyrillicKey = false
    if let expected, options.ignoreAccents, !matchesCharacter(char, expected, options: options) {
      let candidate = session.pendingCyrillic + (options.ignoreCase ? char.lowercased() : char)
      let alternatives = cyrillicAlternatives(options.ignoreCase ? expected.lowercased() : expected)
      cyrillicKey = alternatives.contains { sameText($0, candidate) }
      if !cyrillicKey && alternatives.contains(where: { $0.unicodeScalars.starts(with: candidate.unicodeScalars) }) {
        session.pendingCyrillic = candidate
        session.attempts += 1
        session.missed = false
        continue
      }
    }
    let sharpSKey = options.ignoreAccents && (expected == "ß" || expected == "ẞ")
      && matchesCharacter(char, expected == "ß" ? "s" : "S", options: options)
    if sharpSKey && !session.pendingSharpS {
      session.pendingSharpS = true
      session.attempts += 1
      session.missed = false
      continue
    }
    guard let expected, cyrillicKey || sharpSKey || matchesCharacter(char, expected, options: options) else {
      session = mistake(session, position: position, typed: char)
      continue
    }
    session.input += expected
    session.attempts += 1
    session.missed = false
    session.pendingSharpS = false
    session.pendingCyrillic = ""
    session.pendingKana = ""
    session = advance(session, target)
  }
  return session
}

/// Reveals the answer of the current word (recall): the untyped characters count as attempts and mistakes, once per
/// word. Judging is unchanged; the whole word must still be typed.
public func revealAnswer(_ session: TypingSession, words: [Word], now: Double) -> TypingSession {
  guard session.finishedAt == nil, session.index < words.count, !session.revealed else { return session }
  let remaining = max(0, words[session.index].input.unicodeScalars.count - session.input.unicodeScalars.count)
  var resumed = resumeSession(session, now: now)
  if resumed.startedAt == nil { resumed.startedAt = now }
  resumed.attempts += remaining
  resumed.mistakes += remaining
  resumed.revealed = true
  resumed.wordMistakes = noteMistake(resumed, revealed: true)
  return resumed
}

public struct SessionResult: Equatable, Sendable {
  public var time: Double
  public var mistakes: Int
  public var accuracy: Double
}

public func sessionResult(_ session: TypingSession) -> SessionResult {
  let accuracy = session.attempts > 0
    ? (Double(session.attempts - session.mistakes) / Double(session.attempts) * 10000).rounded() / 100 : 100
  return SessionResult(time: max(0, ((session.finishedAt ?? 0) - (session.startedAt ?? 0)) / 1000),
                       mistakes: session.mistakes, accuracy: accuracy)
}

public enum CharacterState: Sendable {
  case done, current, error, currentError, pending
}

public struct InputComparison: Equatable, Sendable {
  public var characters: [String]
  public var states: [CharacterState]
  public var extra: [String]
  /// The first wrong position, or nil when everything typed so far is right.
  public var errorIndex: Int?
}

/// Compares only committed input with the characters to type. Everything from the first mismatch on is an error,
/// so a later character that happens to match is not shown as correct. `missed` marks the next character as mistyped.
public func compareInput(target: String, typed: String, missed: Bool = false) -> InputComparison {
  let characters = target.codePoints
  let actual = typed.codePoints
  var errorIndex = actual.indices.first { $0 < characters.count && actual[$0] != characters[$0] }
  if errorIndex == nil && actual.count > characters.count { errorIndex = characters.count }
  if errorIndex == nil && missed { errorIndex = actual.count }
  let states = characters.indices.map { index -> CharacterState in
    if index < actual.count { return errorIndex == nil || index < errorIndex! ? .done : .error }
    if index == actual.count { return errorIndex == nil ? .current : .currentError }
    return .pending
  }
  return InputComparison(characters: characters.map { String($0) }, states: states,
                         extra: actual.dropFirst(characters.count).map { String($0) }, errorIndex: errorIndex)
}

/// Characters to draw for a hidden answer (recall): typed characters are shown, untyped ones become a placeholder
/// (spaces stay).
public func concealCharacters(_ characters: [String], _ states: [CharacterState]) -> [String] {
  characters.enumerated().map { index, char in
    let state = index < states.count ? states[index] : .pending
    if state == .done || state == .error { return char }
    if char.unicodeScalars.count == 1, char.unicodeScalars.first!.properties.isWhitespace { return char }
    return "＿"
  }
}

/// Correctly typed characters per minute (committed characters for input-method input); nil until a second has passed.
public func typingSpeed(_ session: TypingSession, now: Double) -> Int? {
  guard session.startedAt != nil else { return nil }
  let elapsed = elapsedTime(session, now: now)
  return elapsed < 1000 ? nil : Int((Double(session.attempts - session.mistakes) / (elapsed / 60000)).rounded())
}
