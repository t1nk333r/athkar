import XCTest

/// Several saved cities in أوقات الصلاة: the location chip opens «المدن», which adds a city from the bundled list,
/// switches between the saved ones and deletes one; the times follow the active city.
final class SavedCitiesUITests: DeckTestCase {
    private func openPrayerTimes() {
        app.buttons["tab.other"].tap()
        let row = app.buttons["other.prayerTimes"]
        XCTAssertTrue(row.waitForExistence(timeout: 3))
        row.tap()
    }

    private func fajr() -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "prayer.time.fajr").firstMatch
    }

    private func city(_ index: Int) -> XCUIElement {
        app.buttons["cities.city.\(index)"]
    }

    /// Picks a city by name in the manual entry sheet, which is already open.
    private func pick(_ name: String, result id: String) {
        let search = app.textFields["prayer.manual.city"]
        XCTAssertTrue(search.waitForExistence(timeout: 3))
        search.tap()
        search.typeText(name)
        let result = app.buttons["prayer.manual.result.\(id)"]
        XCTAssertTrue(result.waitForExistence(timeout: 5), name)
        result.tap()
    }

    private func openCities() {
        let chip = app.buttons["location.chip"]
        XCTAssertTrue(chip.waitForExistence(timeout: 4))
        chip.tap()
        XCTAssertTrue(app.buttons["cities.add"].waitForExistence(timeout: 3))
    }

    /// Riyadh, then Jeddah added from the chip: Jeddah is active and its times differ; choosing Riyadh again brings
    /// its times back, the choice survives a relaunch, and deleting the active city activates the other.
    func testAddTwoCitiesSwitchBetweenThemAndDelete() {
        launch()
        openPrayerTimes()
        XCTAssertTrue(app.buttons["prayer.manual"].waitForExistence(timeout: 3))
        app.buttons["prayer.manual"].tap()
        pick("رياض", result: "108410")
        XCTAssertTrue(fajr().waitForExistence(timeout: 5))
        let riyadhFajr = fajr().label
        XCTAssertTrue(app.buttons["location.chip"].label.hasPrefix("الرياض"), app.buttons["location.chip"].label)

        openCities()
        XCTAssertTrue(city(0).exists)
        XCTAssertFalse(city(1).exists)
        XCTAssertTrue(city(0).isSelected, "the only city is the active one")
        app.buttons["cities.add"].tap()
        pick("jeddah", result: "105343")
        XCTAssertTrue(city(1).waitForExistence(timeout: 4))
        XCTAssertTrue(wait { self.city(1).isSelected }, "the added city becomes active")
        XCTAssertFalse(city(0).isSelected)
        app.buttons["cities.done"].tap()

        XCTAssertTrue(wait { self.fajr().label != riyadhFajr }, "Jeddah's Fajr differs from Riyadh's")
        let jeddahFajr = fajr().label
        XCTAssertTrue(app.buttons["location.chip"].label.hasPrefix("جدة"), app.buttons["location.chip"].label)

        openCities()
        city(0).tap()
        XCTAssertTrue(wait { !self.app.buttons["cities.add"].exists }, "choosing a city closes the list")
        XCTAssertTrue(wait { self.fajr().label == riyadhFajr })
        XCTAssertTrue(app.buttons["location.chip"].label.hasPrefix("الرياض"))

        launch(reset: false, answer: nil)
        openPrayerTimes()
        XCTAssertTrue(fajr().waitForExistence(timeout: 5))
        XCTAssertEqual(fajr().label, riyadhFajr)

        openCities()
        XCTAssertTrue(city(1).exists, "both cities are still saved")
        // Jeddah renamed «البيت».
        reveal("تسمية", on: city(1)).tap()
        // An alert's text field and buttons keep no identifier of their own; find them in the alert.
        let alert = app.alerts["تسمية المدينة"]
        XCTAssertTrue(alert.waitForExistence(timeout: 3), "the rename asks for a name")
        let field = alert.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        field.tap()
        // The field opens on the city's name, «جدة، السعودية».
        if let text = field.value as? String, !text.isEmpty {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: text.count))
        }
        field.typeText("البيت")
        alert.buttons["حفظ"].firstMatch.tap()
        XCTAssertTrue(wait { self.city(1).label.hasPrefix("البيت") }, city(1).label)

        reveal("حذف", on: city(0)).tap()
        XCTAssertTrue(wait { !self.city(1).exists }, "one city left")
        XCTAssertTrue(wait { self.city(0).isSelected }, "deleting the active city activates the other")
        app.buttons["cities.done"].tap()
        XCTAssertTrue(wait { self.fajr().label == jeddahFajr })
        XCTAssertTrue(app.buttons["location.chip"].label.hasPrefix("البيت"), app.buttons["location.chip"].label)
    }

    /// A row's swipe action. The trailing edge is on the left in Arabic; swipe whichever way reveals it.
    private func reveal(_ action: String, on row: XCUIElement) -> XCUIElement {
        let button = app.buttons[action]
        row.swipeRight()
        if !button.waitForExistence(timeout: 2) { row.swipeLeft() }
        XCTAssertTrue(button.waitForExistence(timeout: 2), action)
        return button
    }
}
