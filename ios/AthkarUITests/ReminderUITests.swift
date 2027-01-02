import XCTest

/// Reminders (NATIVE_APP_PLAN.md §7.5): turning one on asks for notification permission, and the status note then
/// shows the earliest request iOS holds, so the test checks the real pending requests rather than the plan.
final class ReminderUITests: DeckTestCase {
    private func allowNotificationsIfAsked() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons.matching(NSPredicate(format: "label IN %@", ["Allow", "السماح"]))
            .firstMatch
        if allow.waitForExistence(timeout: 4) { allow.tap() }
    }

    private var nextReminderNote: XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "التذكير القادم")).firstMatch
    }

    private func enterRiyadh() {
        openRootTab("المواقيت")
        XCTAssertTrue(app.buttons["prayer.manual"].waitForExistence(timeout: 3))
        app.buttons["prayer.manual"].tap()
        let lat = app.textFields["prayer.manual.latitude"]
        XCTAssertTrue(lat.waitForExistence(timeout: 3))
        lat.tap()
        lat.typeText("24.71")
        let lon = app.textFields["prayer.manual.longitude"]
        lon.tap()
        lon.typeText("46.68")
        app.buttons["prayer.manual.save"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["prayer.time.fajr"].waitForExistence(timeout: 4))
    }

    /// A prayer reminder and both adhkar reminders are planned with iOS; the toggles survive a relaunch.
    func testRemindersArePlannedAndPersist() {
        launch()
        enterRiyadh()

        app.buttons["prayer.reminders"].tap()
        XCTAssertTrue(app.switches["prayer.reminder.fajr"].waitForExistence(timeout: 3))
        toggle("prayer.reminder.fajr", to: true)
        allowNotificationsIfAsked()
        XCTAssertTrue(app.buttons["prayer.reminder.fajr.offset"].waitForExistence(timeout: 3), "offset picker")
        // The note is at the foot of the page, below «صوت الأذان» and «خروج الوقت».
        reveal(app.descendants(matching: .any)["reminders.status"])
        XCTAssertTrue(nextReminderNote.waitForExistence(timeout: 5), "a pending prayer reminder")
        XCTAssertTrue(nextReminderNote.label.contains("صلاة الفجر"), nextReminderNote.label)
        app.buttons["prayer.reminders.done"].tap()

        openRootTab("الأذكار")
        openSettings()
        toggle("settings.reminder.morning", to: true)
        toggle("settings.reminder.evening", to: true)
        XCTAssertTrue(nextReminderNote.waitForExistence(timeout: 5), "a pending reminder")
        closeSettings()

        launch(reset: false, answer: nil)
        openSettings()
        XCTAssertTrue(isOn(reveal(app.switches["settings.reminder.morning"])))
        XCTAssertTrue(isOn(reveal(app.switches["settings.reminder.evening"])))
        closeSettings()
    }

    /// «قبل منتصف الليل» is planned with iOS, offers its minutes, and is still on after a relaunch; so is «عدّاد الصلاة».
    func testTheMidnightReminderIsPlannedAndPersists() {
        launch()
        enterRiyadh()

        app.buttons["prayer.reminders"].tap()
        XCTAssertTrue(app.switches["prayer.reminder.fajr"].waitForExistence(timeout: 3))
        // «عدّاد الصلاة» comes first on the page; it needs iOS 26, which the newest simulator has.
        toggle("prayer.activity", to: true)
        XCTAssertTrue(reveal(app.buttons["prayer.activity.lead"]).exists, "its minutes picker")
        toggle("prayer.reminder.exit.midnight", to: true)
        allowNotificationsIfAsked()
        XCTAssertTrue(reveal(app.buttons["prayer.reminder.exit.midnight.offset"]).exists, "minutes picker")
        reveal(app.descendants(matching: .any)["reminders.status"])
        XCTAssertTrue(nextReminderNote.waitForExistence(timeout: 5), "a pending reminder")
        app.buttons["prayer.reminders.done"].tap()

        launch(reset: false, answer: nil)
        openRootTab("المواقيت")
        XCTAssertTrue(app.buttons["prayer.reminders"].waitForExistence(timeout: 3))
        app.buttons["prayer.reminders"].tap()
        XCTAssertTrue(app.switches["prayer.reminder.fajr"].waitForExistence(timeout: 3))
        XCTAssertTrue(isOn(reveal(app.switches["prayer.activity"])))
        XCTAssertTrue(isOn(reveal(app.switches["prayer.reminder.exit.midnight"])))
        XCTAssertFalse(isOn(reveal(app.switches["prayer.reminder.exit.asr"])))
    }
}
