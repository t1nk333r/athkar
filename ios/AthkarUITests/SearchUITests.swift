import XCTest

/// «بحث في الأذكار» in the «⋯» menu (spec/search/search.md): plain letters find a Quran passage set with its marks, a
/// result shows its whole card, and opening one moves to its deck.
final class SearchUITests: DeckTestCase {
    func testPlainLettersFindAyatAlKursi() {
        launch()
        openMoreMenu()
        app.buttons["header.search"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        field.tap()
        field.typeText("الحي القيوم")

        XCTAssertTrue(app.buttons["search.result.morning/morning-01"].waitForExistence(timeout: 3),
                      "أذكار الصباح's first card, Ayat al-Kursi")
        // The evening deck's: opening it moves to another deck, which the morning deck on screen cannot fake.
        let evening = app.buttons["search.result.evening/evening-01"]
        XCTAssertTrue(evening.exists)
        evening.tap()
        XCTAssertTrue(app.descendants(matching: .any)["search.card.text"].waitForExistence(timeout: 3))
        let open = app.buttons["search.open"]
        XCTAssertTrue(open.exists, "the deck's first card can be opened")
        open.tap()
        XCTAssertTrue(wait { !app.searchFields.firstMatch.exists }, "the search closes")
        expectPosition(1, of: 24)
    }

    /// The common spelling finds the mushaf's («السماوات» for «ٱلسَّمَٰوَٰتِ»), and a ruqyah segment is found whichever
    /// sura the ruqyah shows.
    func testCommonSpellingAndEveryRuqyahSura() {
        launch()
        openMoreMenu()
        app.buttons["header.search"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        field.tap()
        field.typeText("السماوات")
        XCTAssertTrue(app.buttons["search.result.morning/morning-01"].waitForExistence(timeout: 3))
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "السماوات".count))
        field.typeText("الكافرون")
        XCTAssertTrue(app.buttons["search.result.ruqyah/kafirun-1-6"].waitForExistence(timeout: 3),
                      "سورة الكافرون, not the sura on screen")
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
        // iOS hides the bar's buttons while the field is active: end the search first.
        let close = app.buttons["search.close"]
        if !close.waitForExistence(timeout: 2) {
            // The field's cancel button: «إلغاء» before iOS 26, an xmark labelled «إغلاق» on it.
            let cancel = app.buttons.matching(NSPredicate(format: "label IN %@ AND identifier != 'search.close'",
                                                          ["Cancel", "إلغاء", "Close", "إغلاق"])).firstMatch
            XCTAssertTrue(cancel.waitForExistence(timeout: 2), app.debugDescription)
            cancel.tap()
        }
        XCTAssertTrue(close.waitForExistence(timeout: 3))
        close.tap()
        XCTAssertTrue(app.buttons["header.more"].firstMatch.waitForExistence(timeout: 3))
    }
}
