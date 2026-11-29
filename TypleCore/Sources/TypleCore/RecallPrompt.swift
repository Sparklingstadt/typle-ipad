import Foundation

// src/lib/recallPrompt.ts: recall mode shows a word's annotation without giving away the answer. Returns "" when
// nothing useful remains so the screen can fall back to other hints. Characters are code points, as in JavaScript.

private let blank = "＿＿"
private let separator = " / "
private let minCandidateLength = 2

private func isMark(_ scalar: Unicode.Scalar) -> Bool {
  [.nonspacingMark, .spacingMark, .enclosingMark].contains(scalar.properties.generalCategory)
}

/// One code point without its marks (after NFD), in lower case.
private func fold(_ scalar: Unicode.Scalar) -> [Unicode.Scalar] {
  let base = String(scalar).decomposedStringWithCanonicalMapping.unicodeScalars.filter { !isMark($0) }
  return Array(String(String.UnicodeScalarView(base)).lowercased().unicodeScalars)
}

private func normalize(_ value: String) -> [Unicode.Scalar] {
  value.unicodeScalars.flatMap(fold)
}

/// JavaScript's `trim` on code points.
private func trimmed(_ value: [Unicode.Scalar]) -> [Unicode.Scalar] {
  var slice = value[...]
  while let first = slice.first, isSpace(first) { slice = slice.dropFirst() }
  while let last = slice.last, isSpace(last) { slice = slice.dropLast() }
  return Array(slice)
}

/// `\s` of JavaScript regular expressions.
private func isSpace(_ scalar: Unicode.Scalar) -> Bool {
  scalar.properties.isWhitespace || scalar.value == 0xFEFF
}

/// The first position of `needle` in `haystack` at or after `from`, or nil.
private func index(of needle: [Unicode.Scalar], in haystack: [Unicode.Scalar], from: Int = 0) -> Int? {
  guard !needle.isEmpty, haystack.count >= needle.count, from <= haystack.count - needle.count else { return nil }
  for start in from...(haystack.count - needle.count) where haystack[start..<(start + needle.count)].elementsEqual(needle) {
    return start
  }
  return nil
}

private func candidates(of word: Word) -> [[Unicode.Scalar]] {
  let first = trimmed(Array(word.input.unicodeScalars)).split(whereSeparator: isSpace).first.map(Array.init) ?? []
  var found: [[Unicode.Scalar]] = []
  for candidate in [normalize(word.input), normalize(word.display), first.flatMap(fold)].map(trimmed)
  where candidate.count >= minCandidateLength && !found.contains(candidate) {
    found.append(candidate)
  }
  // Longest first by JavaScript's length (UTF-16 code units), keeping the order of equal lengths.
  let utf16 = { (value: [Unicode.Scalar]) in value.reduce(0) { $0 + UTF16.width($1) } }
  return found.stableSorted { utf16($0) > utf16($1) }
}

private func replaceCandidate(_ source: String, _ candidate: [Unicode.Scalar]) -> String {
  let scalars = Array(source.unicodeScalars)
  // The normalized text, and for each of its code points the position of the source code point it came from.
  var text: [Unicode.Scalar] = []
  var origin: [Int] = []
  for (position, scalar) in scalars.enumerated() {
    let folded = fold(scalar)
    text += folded
    origin += Array(repeating: position, count: folded.count)
  }
  var ranges: [Range<Int>] = []
  var from = 0
  while let at = index(of: candidate, in: text, from: from) {
    ranges.append(origin[at]..<(origin[at + candidate.count - 1] + 1))
    from = at + candidate.count
  }
  var result = scalars
  for range in ranges.reversed() {
    result.replaceSubrange(range, with: blank.unicodeScalars)
  }
  return String(String.UnicodeScalarView(result))
}

/// The display text of a word as a recall hint: only when it differs from the typed text by more than whitespace
/// (java - version vs java -version would give the answer away), and never for code.
public func recallDisplayHint(_ word: Word) -> String {
  if word.inputType == "code" { return "" }
  let bare = { (value: String) in value.unicodeScalars.filter { !isSpace($0) } }
  return bare(word.display).elementsEqual(bare(word.input)) ? "" : word.display
}

/// The annotation of a word with the answer taken out: the parts of an annotation split by " / " that name the answer
/// are left out, and otherwise each place the answer appears becomes ＿＿.
public func recallPrompt(_ word: Word) -> String {
  let candidates = candidates(of: word)
  if candidates.isEmpty { return isBlankPrompt(word.annotation) ? "" : word.annotation }
  var result: String
  if word.annotation.contains(separator) {
    result = word.annotation.components(separatedBy: separator)
      .filter { part in
        let normalized = normalize(part)
        return !candidates.contains { index(of: $0, in: normalized) != nil }
      }
      .joined(separator: separator)
  } else {
    result = word.annotation
    for candidate in candidates { result = replaceCandidate(result, candidate) }
  }
  return isBlankPrompt(result) ? "" : result
}

/// Only punctuation, symbols, whitespace and ＿ (`/^[\p{P}\p{S}\s＿]*$/u`).
private func isBlankPrompt(_ value: String) -> Bool {
  value.unicodeScalars.allSatisfy { scalar in
    switch scalar.properties.generalCategory {
    case .connectorPunctuation, .dashPunctuation, .openPunctuation, .closePunctuation, .initialPunctuation,
         .finalPunctuation, .otherPunctuation, .mathSymbol, .currencySymbol, .modifierSymbol, .otherSymbol:
      return true
    default:
      return isSpace(scalar) || scalar == "＿"
    }
  }
}
