import XCTest

/// «رمضان» in أخرى (plans/reference-app-adoption.md, slice D): «أيام القضاء» counts up and down and the أخرى row shows
/// it; the Isha choice is kept.
final class RamadanUITests: DeckTestCase {
    private var count: XCUIElement { app.staticTexts["ramadan.qada.count"] }

    func testFastsOwedAndTheIshaChoiceAreKept() {
        launch()
        app.buttons["tab.other"].tap()
        let row = app.buttons["other.ramadan"]
        XCTAssertTrue(row.waitForExistence(timeout: 3))
        row.tap()

        XCTAssertTrue(count.waitForExistence(timeout: 3))
        XCTAssertEqual(count.label, "٠")
        XCTAssertFalse(app.buttons["ramadan.qada.minus"].isEnabled, "nothing to make up")
        app.buttons["ramadan.qada.plus"].tap()
        app.buttons["ramadan.qada.plus"].tap()
        XCTAssertEqual(count.label, "٢")
        app.buttons["ramadan.qada.minus"].tap()
        XCTAssertEqual(count.label, "١")

        XCTAssertTrue(app.buttons["ramadan.isha.automatic"].isSelected, "the default")
        let ninety = app.buttons["ramadan.isha.maghrib-90"]
        if !ninety.isHittable { app.swipeUp() }
        ninety.tap()
        XCTAssertTrue(ninety.isSelected)
        XCTAssertFalse(app.buttons["ramadan.isha.automatic"].isSelected)

        app.buttons["header.back"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 3))
        XCTAssertEqual(row.value as? String, "أيام القضاء: ١")

        app.terminate()
        launch(reset: false, answer: nil)
        app.buttons["tab.other"].tap()
        app.buttons["other.ramadan"].tap()
        XCTAssertTrue(count.waitForExistence(timeout: 3))
        XCTAssertEqual(count.label, "١", "kept across launches")
        XCTAssertTrue(app.buttons["ramadan.isha.maghrib-90"].isSelected)
    }
}
