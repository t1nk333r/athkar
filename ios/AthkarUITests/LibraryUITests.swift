import XCTest

/// «أذكار بعد الصلاة» and «أذكار الاستيقاظ» in أخرى (spec/sessions/deck-definition.md §13).
final class LibraryUITests: DeckTestCase {
    private func chip(_ prayer: String) -> XCUIElement { app.buttons["deck.section.\(prayer)"] }

    /// Each prayer's chip has its own counts: a card read after one prayer is unread after another.
    func testEachPrayerCountsApart() {
        launch()
        selectTab("afterPrayer")
        XCTAssertTrue(chip("fajr").waitForExistence(timeout: 3))
        for prayer in ["dhuhr", "asr", "maghrib", "isha"] { XCTAssertTrue(chip(prayer).exists, prayer) }

        chip("dhuhr").tap()
        expectPosition(1, of: 8, noun: "البطاقة")
        expectLabel(summary, "٠ من ٨")
        tapCard(3)
        expectPosition(2, of: 8, noun: "البطاقة")
        expectLabel(summary, "١ من ٨")

        chip("fajr").tap()
        expectPosition(1, of: 9, noun: "البطاقة")
        expectLabel(summary, "٠ من ٩")
        chip("dhuhr").tap()
        expectLabel(summary, "١ من ٨")
    }

    func testWakingCompletes() {
        launch()
        selectTab("waking")
        expectPosition(1, of: 3, noun: "البطاقة")
        tapCard()
        expectPosition(2, of: 3, noun: "البطاقة")
        tapCard()
        expectPosition(3, of: 3, noun: "البطاقة")
        tapCard()
        let title = app.staticTexts["completion.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 4))
        XCTAssertEqual(title.label, "تمت أذكار الاستيقاظ بحمد الله")
        app.buttons["completion.dismiss"].tap()
        expectLabel(summary, "اكتملت أذكار الاستيقاظ اليوم")
    }
}
