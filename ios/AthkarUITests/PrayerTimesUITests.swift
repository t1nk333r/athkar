import XCTest

/// أوقات الصلاة in the المواقيت tab, driven with manual coordinates so no permission prompt is involved.
final class PrayerTimesUITests: DeckTestCase {
    private func openPrayerTimes() {
        openRootTab("المواقيت")
    }

    private func enterLocation(_ latitude: String, _ longitude: String) {
        app.buttons["prayer.manual"].tap()
        let lat = app.textFields["prayer.manual.latitude"]
        XCTAssertTrue(lat.waitForExistence(timeout: 3))
        lat.tap()
        lat.typeText(latitude)
        let lon = app.textFields["prayer.manual.longitude"]
        lon.tap()
        lon.typeText(longitude)
        app.buttons["prayer.manual.save"].tap()
    }

    private func time(_ key: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "prayer.time.\(key)").firstMatch
    }

    /// Without a location the tab asks for one; manual coordinates (Arabic-Indic digits and «٫») give six times, the
    /// five iqamas, a countdown and the location line; days move and return; the settings list the iqama delays; the
    /// Asr school changes Asr; all of it survives a relaunch.
    func testManualLocationScheduleDaysSettingsAndRelaunch() {
        launch()
        openPrayerTimes()
        XCTAssertTrue(app.buttons["prayer.locate"].waitForExistence(timeout: 3))
        XCTAssertFalse(time("fajr").exists)

        enterLocation("٢١٫٤٢", "٣٩٫٨٢")
        XCTAssertTrue(time("fajr").waitForExistence(timeout: 4))
        for key in ["sunrise", "dhuhr", "asr", "maghrib", "isha"] { XCTAssertTrue(time(key).exists, key) }
        XCTAssertTrue(time("fajr").label.hasPrefix("الفجر"), time("fajr").label)
        XCTAssertFalse(time("fajr").label.contains("—"), time("fajr").label)
        for key in ["fajr", "dhuhr", "asr", "maghrib", "isha"] {
            XCTAssertTrue(time(key).label.contains("الإقامة"), time(key).label)
        }
        XCTAssertFalse(time("sunrise").label.contains("الإقامة"), time("sunrise").label)
        // Under Isha, when the last third of the night begins.
        XCTAssertTrue(time("lastThird").label.hasPrefix("الثلث الأخير"), time("lastThird").label)
        XCTAssertFalse(time("lastThird").label.contains("—"), time("lastThird").label)
        XCTAssertTrue(app.descendants(matching: .any)["prayer.countdown"].exists)
        XCTAssertTrue(app.staticTexts["prayer.location"].label.contains("٢١٫٤٢، ٣٩٫٨٢"),
                      app.staticTexts["prayer.location"].label)
        // No method chosen: Umm al-Qura below 48°.
        XCTAssertTrue(app.staticTexts["prayer.method"].label.contains("أم القرى"), app.staticTexts["prayer.method"].label)

        let today = app.staticTexts["prayer.date"].label
        XCTAssertTrue(today.hasPrefix("اليوم"), today)
        app.buttons["prayer.nextDay"].tap()
        XCTAssertTrue(wait { self.app.staticTexts["prayer.date"].label != today })
        XCTAssertFalse(app.descendants(matching: .any)["prayer.countdown"].exists, "countdown only on today")
        app.buttons["prayer.today"].tap()
        XCTAssertTrue(wait { self.app.staticTexts["prayer.date"].label == today })

        let standardAsr = time("asr").label
        app.buttons["prayer.settings"].tap()
        let fajrIqama = app.descendants(matching: .any)["prayer.settings.iqama.fajr"]
        XCTAssertTrue(fajrIqama.waitForExistence(timeout: 3))
        let fajrText = "\(fajrIqama.label) \(fajrIqama.value as? String ?? "")"
        XCTAssertTrue(fajrText.contains("٢٥") || fajrText.contains("25"), fajrText)
        for key in ["dhuhr", "asr", "maghrib", "isha"] {
            XCTAssertTrue(app.descendants(matching: .any)["prayer.settings.iqama.\(key)"].exists, key)
        }
        choose("الحنفي", in: "prayer.settings.asrSchool")
        app.buttons["prayer.settings.done"].tap()
        XCTAssertTrue(wait { self.time("asr").label != standardAsr }, "Hanafi Asr is later")
        let hanafiAsr = time("asr").label

        launch(reset: false, answer: nil)
        openPrayerTimes()
        XCTAssertTrue(time("asr").waitForExistence(timeout: 4))
        XCTAssertEqual(time("asr").label, hanafiAsr)
        XCTAssertTrue(app.staticTexts["prayer.location"].label.contains("٢١٫٤٢، ٣٩٫٨٢"))
    }

    /// Manual location by city name: an Arabic spelling without «ال» or hamza finds Riyadh; picking it saves its
    /// coordinates and the card names the city. The Latin name finds it too.
    func testManualLocationByCityName() {
        launch()
        openPrayerTimes()
        XCTAssertTrue(app.buttons["prayer.manual"].waitForExistence(timeout: 3))
        app.buttons["prayer.manual"].tap()
        let search = app.textFields["prayer.manual.city"]
        XCTAssertTrue(search.waitForExistence(timeout: 3))
        search.tap()
        search.typeText("jeddah")
        XCTAssertTrue(app.buttons["prayer.manual.result.105343"].waitForExistence(timeout: 5), "Latin name")
        search.clearText()
        search.typeText("رياض")
        let riyadh = app.buttons["prayer.manual.result.108410"]
        XCTAssertTrue(riyadh.waitForExistence(timeout: 5))
        riyadh.tap()
        let city = app.staticTexts["prayer.city"]
        XCTAssertTrue(city.waitForExistence(timeout: 5))
        XCTAssertTrue(city.label.hasPrefix("الرياض"), city.label)
        XCTAssertTrue(app.staticTexts["prayer.location"].label.contains("٢٤٫٦٩"), app.staticTexts["prayer.location"].label)
        XCTAssertTrue(time("fajr").exists)
    }
}

private extension XCUIElement {
    func clearText() {
        guard let text = value as? String, !text.isEmpty else { return }
        typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: text.count))
    }
}
