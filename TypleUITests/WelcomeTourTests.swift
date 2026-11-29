import XCTest

/// The first launch (typle-r v2.61.0 on): the tour, adding the Japanese entry pack in place of the starting lists, and
/// typing its kana in romaji (v2.64.0). `-TypleFresh YES` starts from an empty temporary workspace.
final class WelcomeTourTests: XCTestCase {
  override func setUp() {
    continueAfterFailure = false
  }

  private func launch() -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments += ["-TypleFresh", "YES", "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP", "-typle-r:language", "ja"]
    app.launch()
    return app
  }

  func testTourAddsThePackAndPracticeTypesKanaInRomaji() throws {
    let app = launch()
    XCTAssertTrue(app.staticTexts["何を打てるようになりたい？"].waitForExistence(timeout: 10))
    attach(app, "1-interests")
    XCTAssertFalse(button(app, "次へ").isEnabled)
    app.buttons["日本語"].tap()
    XCTAssertTrue(app.staticTexts["日本語：ローマ字入力の基礎"].waitForExistence(timeout: 5))
    button(app, "次へ").tap()

    XCTAssertTrue(app.staticTexts["この1つから始めよう"].waitForExistence(timeout: 5))
    attach(app, "2-packs")
    button(app, "追加する").tap()

    XCTAssertTrue(app.staticTexts["準備ができました"].waitForExistence(timeout: 10))
    attach(app, "3-start")
    button(app, "練習を始める").tap()

    let field = app.textFields["practiceInput"]
    XCTAssertTrue(field.waitForExistence(timeout: 10))
    let guide = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'ローマ字 '")).firstMatch
    XCTAssertTrue(guide.waitForExistence(timeout: 5))
    let before = guide.label
    field.tap()
    field.typeText("q")
    attach(app, "4-practice-miss")
    XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '文字目'")).firstMatch.waitForExistence(timeout: 5))
    // The guide's spelling finishes the word (犬, いぬ → inu), and the next word's guide follows (猫, ねこ → neko).
    XCTAssertEqual(before, "ローマ字 inu")
    field.typeText("in")
    attach(app, "5-practice-typed")
    field.typeText("u")
    XCTAssertTrue(app.staticTexts["ローマ字 neko"].waitForExistence(timeout: 5))
  }

  func testLaterGoesHomeWithTheStarterListsAndTheSample() {
    let app = launch()
    XCTAssertTrue(button(app, "あとで").waitForExistence(timeout: 10))
    button(app, "あとで").tap()
    XCTAssertTrue(app.staticTexts["はじめての方へ"].waitForExistence(timeout: 5))
    XCTAssertTrue(app.staticTexts["練習を続けると、ここに練習の状況が表示されます"].exists)
    attach(app, "home-first")
  }

  private func button(_ app: XCUIApplication, _ prefix: String) -> XCUIElement {
    app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
  }

  private func attach(_ app: XCUIApplication, _ name: String) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
