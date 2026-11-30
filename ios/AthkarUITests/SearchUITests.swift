import XCTest

/// «بحث في الأذكار» in the «⋯» menu (spec/search/search.md): plain letters find a Quran passage set with its marks, a
/// result shows its whole card, and the deck's first card opens in its deck.
final class SearchUITests: DeckTestCase {
    func testPlainLettersFindAyatAlKursi() {
        launch()
        openMoreMenu()
        app.buttons["header.search"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        field.tap()
        field.typeText("الحي القيوم")

        let first = app.buttons["search.result.morning/morning-01"]
        XCTAssertTrue(first.waitForExistence(timeout: 3), "أذكار الصباح's first card, Ayat al-Kursi")
        XCTAssertTrue(app.buttons["search.result.evening/evening-01"].exists)
        first.tap()
        XCTAssertTrue(app.descendants(matching: .any)["search.card.text"].waitForExistence(timeout: 3))
        let open = app.buttons["search.open"]
        XCTAssertTrue(open.exists, "the deck's first card can be opened")
        open.tap()
        XCTAssertTrue(wait { !app.searchFields.firstMatch.exists }, "the search closes")
        expectPosition(1, of: 26)
    }

    func testNothingFoundSaysSo() {
        launch()
        openMoreMenu()
        app.buttons["header.search"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        field.tap()
        field.typeText("zzzz")
        XCTAssertTrue(app.staticTexts["search.empty"].waitForExistence(timeout: 3))
        app.buttons["search.close"].tap()
        XCTAssertTrue(app.buttons["header.more"].firstMatch.waitForExistence(timeout: 3))
    }
}
