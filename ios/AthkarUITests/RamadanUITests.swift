import XCTest

/// «رمضان», its tab in season and its row in المزيد otherwise (plans/reference-app-adoption.md, slice D): «أيام
/// القضاء» counts up and down and is kept, and so is the Isha choice.
final class RamadanUITests: DeckTestCase {
    private var count: XCUIElement { app.staticTexts["ramadan.qada.count"] }

    private func openRamadan() {
        if app.tabBars.buttons["رمضان"].exists {
            openRootTab("رمضان")
        } else {
            openMoreSection("ramadan")
        }
    }

    func testFastsOwedAndTheIshaChoiceAreKept() {
        launch()
        openRamadan()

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

        app.terminate()
        launch(reset: false, answer: nil)
        openRamadan()
        XCTAssertTrue(count.waitForExistence(timeout: 3))
        XCTAssertEqual(count.label, "١", "kept across launches")
        XCTAssertTrue(app.buttons["ramadan.isha.maghrib-90"].isSelected)
    }
}
