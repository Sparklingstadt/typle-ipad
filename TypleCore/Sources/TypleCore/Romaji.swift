import Foundation

// src/lib/romaji.ts (typle-r v2.64.0): romaji input for Japanese kana. A word's input holds the kana (hiragana or
// katakana); every common spelling is accepted (shi, si and ci for し; tsu and tu for つ; sha, sya and shixya for しゃ),
// the way Japanese typing practice usually works with the input method turned off. The first spelling of each entry is
// the one shown as a guide. Characters are code points, as Array.from makes them.

private struct RomajiTable: Decodable {
  struct Entry: Decodable {
    var kana: String
    var romaji: [String]
  }

  var single: [String: [String]]
  var double: [String: [String]]
  var symbols: [String: String]
  var syllabicN: Entry
  var smallTsu: Entry
  var examples: [String]
}

private let table: RomajiTable = {
  // romaji.json is a copy of typle-r's src/lib/romajiTable.json; tests/strings.test.cjs compares them (TYPLE_R).
  guard let url = Bundle.module.url(forResource: "romaji", withExtension: "json"), let data = try? Data(contentsOf: url) else {
    fatalError("Missing bundled romaji.json")
  }
  do { return try JSONDecoder().decode(RomajiTable.self, from: data) } catch { fatalError("Unreadable bundled romaji.json: \(error)") }
}()

/// The kana with more than one spelling, and small kana typed on their own, for the explanation of romaji input.
public var romajiExamples: [String] { table.examples }
/// ん and its spellings, and っ and its own spellings (the doubled consonant is not among them).
public var romajiSyllabicN: (kana: String, romaji: [String]) { (table.syllabicN.kana, table.syllabicN.romaji) }
public var romajiSmallTsu: (kana: String, romaji: [String]) { (table.smallTsu.kana, table.smallTsu.romaji) }

/// The spellings of one kana or of two typed together, from the table practice uses (the first is shown as a guide).
public func romajiSpellings(_ kana: String) -> [String] {
  (kanaCandidates(scalarStrings(kana), 0) ?? []).filter { $0.kana == kana }.map(\.romaji)
}

private func toHiragana(_ char: Unicode.Scalar) -> Unicode.Scalar {
  (0x30A1...0x30F6).contains(char.value) ? Unicode.Scalar(char.value - 0x60)! : char
}

private func toHiragana(_ char: String) -> String {
  guard char.unicodeScalars.count == 1, let scalar = char.unicodeScalars.first else { return char }
  return String(toHiragana(scalar))
}

public struct KanaCandidate: Equatable, Sendable {
  public var kana: String
  public var romaji: String
}

private let nBlockers = Set("aiueoyn'".map(String.init))
private let consonants = Set("bcdfghjkmpqrstvwz".map(String.init))

/// The keys that type the kana at `position`: each entry covers one kana or two typed together. Nil when that character
/// has no romaji spelling (kanji, Latin letters), which is typed as it is.
public func kanaCandidates(_ chars: [String], _ position: Int) -> [KanaCandidate]? {
  guard position >= 0, position < chars.count else { return nil }
  let char = chars[position]
  if let symbol = table.symbols[char] { return [KanaCandidate(kana: char, romaji: symbol)] }
  let hiragana = toHiragana(char)
  if hiragana == table.syllabicN.kana {
    // A single n is enough before a consonant other than n and y; before a vowel, y or n it would read as another kana.
    let next = nextFirstKeys(chars, position + 1)
    let single = !next.isEmpty && next.allSatisfy { !nBlockers.contains($0) }
    return ((single ? ["n"] : []) + table.syllabicN.romaji).map { KanaCandidate(kana: char, romaji: $0) }
  }
  if hiragana == table.smallTsu.kana {
    // Doubling the consonant of the next kana types っ; the first consonant of its first spelling is the guide.
    var doubled: [String] = []
    for key in nextFirstKeys(chars, position + 1) where consonants.contains(key) && !doubled.contains(key) { doubled.append(key) }
    return (doubled + table.smallTsu.romaji).map { KanaCandidate(kana: char, romaji: $0) }
  }
  var candidates: [KanaCandidate] = []
  if position + 1 < chars.count {
    let following = chars[position + 1]
    for romaji in table.double[hiragana + toHiragana(following)] ?? [] { candidates.append(KanaCandidate(kana: char + following, romaji: romaji)) }
  }
  for romaji in table.single[hiragana] ?? [] { candidates.append(KanaCandidate(kana: char, romaji: romaji)) }
  return candidates.isEmpty ? nil : candidates
}

/// The first key of each way to type the kana at `position`, the first spelling's first.
private func nextFirstKeys(_ chars: [String], _ position: Int) -> [String] {
  (kanaCandidates(chars, position) ?? []).compactMap { $0.romaji.first.map(String.init) }
}

public struct KanaStep: Equatable, Sendable {
  public var committed: String
  public var pending: String
  public var ok: Bool
}

/// Feeds one key to the kana at `position`, after the keys in `pending` were accepted for it. A key that completes a
/// spelling commits its kana; one that can still lead to a spelling is kept pending. A spelling that is complete but could
/// still go on (n for ん before a consonant, as nn also types it) is committed when the next key does not continue it,
/// and that key goes on to the next kana. `ok` is false for a wrong key. Nil when the character is not typed in romaji.
public func feedKana(_ chars: [String], _ position: Int, pending: String, key: String) -> KanaStep? {
  guard let candidates = kanaCandidates(chars, position) else { return nil }
  let typed = pending + key.lowercased()
  let continuing = candidates.filter { $0.romaji.hasPrefix(typed) }
  if !continuing.isEmpty {
    if let complete = continuing.first(where: { $0.romaji == typed }), continuing.allSatisfy({ $0.romaji == typed }) {
      return KanaStep(committed: complete.kana, pending: "", ok: true)
    }
    return KanaStep(committed: "", pending: typed, ok: true)
  }
  if !pending.isEmpty, let complete = candidates.first(where: { $0.romaji == pending }) {
    let count = complete.kana.unicodeScalars.count
    guard var next = feedKana(chars, position + count, pending: "", key: key) else {
      return KanaStep(committed: complete.kana, pending: "", ok: false)
    }
    next.committed = complete.kana + next.committed
    return next
  }
  return KanaStep(committed: "", pending: pending, ok: false)
}

private func isKana(_ char: Unicode.Scalar) -> Bool {
  // \p{Script=Hiragana} and \p{Script=Katakana}, which Swift has no property for: the kana blocks, the small and
  // half-width forms, and the Katakana Phonetic Extensions.
  let value = char.value
  return (0x3041...0x309F).contains(value) || (0x30A0...0x30FF).contains(value) || (0x31F0...0x31FF).contains(value)
    || (0x32D0...0x32FE).contains(value) || (0x3300...0x3357).contains(value) || (0xFF66...0xFF9D).contains(value)
    || (0x1B000...0x1B16F).contains(value)
}

/// The characters of `text` as code points, as Array.from makes them.
func scalarStrings(_ text: String) -> [String] {
  text.unicodeScalars.map { String($0) }
}

/// Whether a word's input is kana typed in romaji: it has kana, and every character has a romaji spelling or is a key
/// (Latin letters, digits and ASCII marks).
public func isRomajiTarget(_ target: String) -> Bool {
  let chars = scalarStrings(target)
  let hasKana = target.unicodeScalars.contains { isKana($0) && table.symbols[String($0)] == nil }
  guard hasKana else { return false }
  let scalars = Array(target.unicodeScalars)
  return chars.indices.allSatisfy { index in (0x20...0x7E).contains(scalars[index].value) || kanaCandidates(chars, index) != nil }
}

public struct RomajiGuide: Equatable, Sendable {
  /// The keys typed so far for the word.
  public var typed: String
  /// A spelling of what is left, following the keys pending for the current kana.
  public var rest: String
}

/// A romaji guide for the word: `typed` is the keys typed so far, `rest` a spelling of what is left that follows the keys
/// pending for the current kana. Nil when the word is not typed in romaji.
public func romajiGuide(_ target: String, position: Int, typed: String, pending: String) -> RomajiGuide? {
  guard isRomajiTarget(target) else { return nil }
  let chars = scalarStrings(target)
  var index = position
  var rest = ""
  if !pending.isEmpty, let current = kanaCandidates(chars, index)?.first(where: { $0.romaji.hasPrefix(pending) }) {
    rest += current.romaji.dropFirst(pending.count)
    index += current.kana.unicodeScalars.count
  }
  while index < chars.count {
    if let first = kanaCandidates(chars, index)?.first {
      rest += first.romaji
      index += first.kana.unicodeScalars.count
    } else {
      rest += chars[index]
      index += 1
    }
  }
  return RomajiGuide(typed: typed, rest: rest)
}
