import XCTest

/// The tab bar (plans/reference-app-adoption.md, slice C): it opens on الأذكار, each tab shows its screen, المزيد's
/// sections lead back to its list, and the last tab is kept for the next launch.
final class RootTabsUITests: DeckTestCase {
    private func tab(_ title: String) -> XCUIElement { app.tabBars.buttons[title] }

    func testEachTabShowsItsScreen() {
        launch()
        XCTAssertTrue(tab("المواقيت").waitForExistence(timeout: 5))
        XCTAssertTrue(tab("الأذكار").isSelected, "the first launch opens الأذكار")
        XCTAssertTrue(app.buttons["header.more"].firstMatch.exists)
        XCTAssertTrue(tab("القبلة").exists)
        XCTAssertTrue(tab("المزيد").exists)

        tab("المواقيت").tap()
        XCTAssertTrue(app.buttons["prayer.manual"].waitForExistence(timeout: 3), "أوقات الصلاة without a location")
        tab("القبلة").tap()
        XCTAssertTrue(app.buttons["qibla.setLocation"].waitForExistence(timeout: 3), "القبلة without a location")

        tab("المزيد").tap()
        for section in ["calendar", "occasions", "settings"] {
            XCTAssertTrue(app.buttons["more.\(section)"].waitForExistence(timeout: 3), section)
        }
        app.buttons["more.occasions"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["occasion.ramadan"].waitForExistence(timeout: 3))
        app.buttons["header.back"].tap()
        XCTAssertTrue(app.buttons["more.calendar"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["more.today"].exists, "«اليوم» is gone with the prayer log")
        app.buttons["more.calendar"].tap()
        XCTAssertTrue(app.buttons["header.back"].waitForExistence(timeout: 3))
        app.buttons["header.back"].tap()
        app.buttons["more.settings"].tap()
        XCTAssertTrue(app.segmentedControls["settings.theme"].waitForExistence(timeout: 3), "الإعدادات opens")
        closeSettings()

        tab("الأذكار").tap()
        XCTAssertTrue(app.buttons["tab.morning"].waitForExistence(timeout: 3))
    }

    func testTheLastTabIsKept() {
        launch()
        XCTAssertTrue(tab("القبلة").waitForExistence(timeout: 5))
        tab("القبلة").tap()
        XCTAssertTrue(app.buttons["qibla.setLocation"].waitForExistence(timeout: 3))
        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(tab("القبلة").waitForExistence(timeout: 10))
        XCTAssertTrue(tab("القبلة").isSelected, "reopens on the tab last used")
        XCTAssertTrue(app.buttons["qibla.setLocation"].waitForExistence(timeout: 3))
    }
}
