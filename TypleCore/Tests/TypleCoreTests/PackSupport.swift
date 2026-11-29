import XCTest
@testable import TypleCore

/// tests/helpers.cjs of typle-r: words shown as given and typed in lowercase.
func words(_ texts: String...) -> [Word] {
  texts.map { Word(display: $0, input: $0.lowercased()) }
}

let stamp = "2026-10-01T00:00:00.000Z"

func list(_ id: String, _ name: String, _ packId: String?, words: [Word] = words("ls"), records: [StoredRecord] = [],
          createdAt: String = stamp, levels: [String]? = nil, writing: WritingMark? = nil) -> WordList {
  WordList(id: id, name: name, words: words, records: records, createdAt: createdAt, levels: levels, packId: packId, writing: writing)
}

func pack(_ id: String, _ name: String, category: String? = nil, tags: [String]? = nil, description: String? = nil,
          origin: PackOrigin? = nil) -> WordPack {
  WordPack(id: id, name: name, createdAt: stamp, description: description, category: category, tags: tags, origin: origin)
}

/// The key of the TypleError `body` throws, or nil when it throws none.
func thrownKey(_ body: () throws -> Any) -> String? {
  do {
    _ = try body()
    return nil
  } catch {
    return (error as? TypleError)?.key ?? "\(error)"
  }
}

func fixtureNames(_ directory: String) throws -> [String] {
  let url = try XCTUnwrap(Bundle.module.url(forResource: "Fixtures", withExtension: nil)).appendingPathComponent(directory)
  return try FileManager.default.contentsOfDirectory(atPath: url.path).filter { $0.hasSuffix(".json") }.sorted()
}

func fixtureData(_ directory: String, _ name: String) throws -> Data {
  let url = try XCTUnwrap(Bundle.module.url(forResource: "Fixtures", withExtension: nil)).appendingPathComponent(directory).appendingPathComponent(name)
  return try Data(contentsOf: url)
}

/// Decodes a part of a fixture, given as JSON, into a Swift value.
func decode<T: Decodable>(_ type: T.Type, _ value: JSONValue?) throws -> T {
  try JSONDecoder().decode(T.self, from: JSONEncoder().encode(value ?? .null))
}

/// A library of a fixture (`{packs, lists}`, packs possibly null).
func library(_ value: JSONValue?) throws -> (packs: [WordPack]?, lists: [WordList]) {
  let object = try XCTUnwrap(value?.object)
  let packs = object["packs"] == nil || object["packs"] == .null ? nil : try decode([WordPack].self, object["packs"])
  return (packs, try decode([WordList].self, object["lists"]))
}

/// An official pack of a follow fixture, in the saved shape of the web app (its lists with a packId and records).
func officialPack(_ value: JSONValue) throws -> OfficialPack {
  try decode(OfficialPack.self, value)
}
