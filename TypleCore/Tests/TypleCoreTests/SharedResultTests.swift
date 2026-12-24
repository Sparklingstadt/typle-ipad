import Foundation
import XCTest
@testable import TypleCore

// tests/sharedResult.test.cjs: the links the apps make are the ones /result reads.
final class SharedResultTests: XCTestCase {
  func query(name: String = "A & B+C", accuracy: Double = 98, speed: Int? = 322, mode: PracticeMode = .normal) -> [String: String] {
    let query = sharedResultQuery(name: name, time: 12.345678, accuracy: accuracy, speed: speed, words: 20, mode: mode)
    let items = URLComponents(string: "https://example.com/result?" + query)?.queryItems ?? []
    return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
  }

  func testQuery() {
    XCTAssertEqual(query(), ["n": "A & B+C", "t": "12.35", "a": "98", "w": "20", "s": "322"])
    XCTAssertEqual(query(mode: .writing)["m"], "writing")
    XCTAssertNil(query(speed: nil)["s"])
    XCTAssertNil(query(speed: 99999)["s"])
    XCTAssertEqual(query(accuracy: 90.91)["a"], "91")
  }

  func testNameIsOneShortLine() {
    XCTAssertEqual(sharedName("  a\n\tb  "), "a b")
    XCTAssertEqual(sharedName(String(repeating: "漢", count: 70)).count, maxSharedName)
  }

  func testIntentCarriesTheTextAndTheLink() throws {
    let link = "https://typle.sparklingstadt.com/result?n=a&t=1"
    let url = try XCTUnwrap(xIntentURL(text: "打ちました #Typle", url: link))
    XCTAssertTrue(url.absoluteString.hasPrefix("https://x.com/intent/post?"))
    let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
    XCTAssertEqual(items?.map(\.value), ["打ちました #Typle", link])
  }
}
