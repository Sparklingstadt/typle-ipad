import Foundation

// A practice result someone chose to share on X (src/lib/sharedResult.ts): carried in the query of the web app's
// /result page, which shows it and sets an image of it as the page's social card. Nothing is stored.

public let maxSharedName = 60
private let maxSharedSpeed = 5000

/// The list name as shared: one line, trimmed and cut to `maxSharedName` characters (code points, as the web app counts).
public func sharedName(_ name: String) -> String {
  let line = name.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmed
  return String(String.UnicodeScalarView(line.unicodeScalars.prefix(maxSharedName)))
}

/// The query of /result for a finished run.
public func sharedResultQuery(name: String, time: Double, accuracy: Double, speed: Int?, words: Int, mode: PracticeMode) -> String {
  var values = [
    ("n", sharedName(name)),
    ("t", String(format: "%.2f", time)),
    ("a", String(Int(accuracy.rounded()))),
    ("w", String(words)),
  ]
  // A speed the link would refuse is left out rather than spoiling the whole link.
  if let speed, (0...maxSharedSpeed).contains(speed) { values.append(("s", String(speed))) }
  if mode != .normal { values.append(("m", mode.rawValue)) }
  return encodeQuery(values)
}

/// The X web intent that opens a post with the text and the link filled in; the person can still edit it.
public func xIntentURL(text: String, url: String) -> URL? {
  URL(string: "https://x.com/intent/post?" + encodeQuery([("text", text), ("url", url)]))
}

// Everything but the unreserved characters is escaped, so a name with & or + stays one value.
private let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

private func encodeQuery(_ values: [(String, String)]) -> String {
  values.map { "\($0)=\($1.addingPercentEncoding(withAllowedCharacters: unreserved) ?? "")" }.joined(separator: "&")
}
