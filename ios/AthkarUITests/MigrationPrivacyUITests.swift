import XCTest

/// Slice 7 in الإعدادات and from outside the app: «تصدير نسخة احتياطية» reaches the share sheet, «حذف كل البيانات» asks
/// twice and leaves the day's adhkar empty, «الخصوصية» and «حول التطبيق» show their content, an `athkar://` URL opens its
/// deck, the first-launch import offer can be closed, and «ما الجديد» shows once after an update.
final class MigrationPrivacyUITests: DeckTestCase {
    /// Scrolls the settings form until `element` can be tapped.
    private func scrolledTo(_ element: XCUIElement) -> XCUIElement {
        let form = app.collectionViews.firstMatch
        for _ in 0..<12 where !(element.exists && element.isHittable) { form.swipeUp() }
        XCTAssertTrue(element.exists, element.identifier)
        return element
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier]
    }

    func testExportStartsWithoutTheLocationAndReachesTheShareSheet() {
        launch()
        openSettings()
        scrolledTo(app.buttons["settings.backupExport"]).tap()
        XCTAssertTrue(app.navigationBars["النسخة الاحتياطية"].waitForExistence(timeout: 3))
        let location = app.switches["export.includeLocation"]
        XCTAssertTrue(location.waitForExistence(timeout: 3))
        XCTAssertEqual(location.value as? String, "0", "the location is left out unless switched on")
        app.buttons["export.share"].tap()
        let sheet = app.otherElements["export.shareSheet"]
        let activity = app.otherElements["ActivityListView"]
        XCTAssertTrue(wait(timeout: 10) { sheet.exists || activity.exists }, "the share sheet")
        XCTAssertFalse(element("export.error").exists)
    }

    func testDeleteAllAsksTwiceThenLeavesTheDayEmpty() {
        launch()
        expectLabel(summary, "٠ من ٢٦ ذكرًا")
        tapCard()
        expectLabel(summary, "١ من ٢٦ ذكرًا")

        openSettings()
        let delete = scrolledTo(app.buttons["settings.deleteAll"])
        // The first question can be cancelled, and nothing is deleted.
        delete.tap()
        let first = app.alerts["حذف كل البيانات؟"]
        XCTAssertTrue(first.waitForExistence(timeout: 3))
        first.buttons["إلغاء"].tap()
        XCTAssertTrue(wait { !first.exists })

        delete.tap()
        XCTAssertTrue(first.waitForExistence(timeout: 3))
        first.buttons["متابعة"].tap()
        let second = app.alerts["تأكيد الحذف"]
        XCTAssertTrue(second.waitForExistence(timeout: 3), "a second confirmation")
        second.buttons["حذف كل البيانات"].tap()
        XCTAssertTrue(wait(timeout: 6) { !self.app.navigationBars["الإعدادات"].exists }, "settings close")

        expectLabel(summary, "٠ من ٢٦ ذكرًا")
        expectPosition(1, of: 26)
        // Nothing comes back after a relaunch.
        launch(reset: false, answer: "لا، أبقِ الترتيب")
        expectLabel(summary, "٠ من ٢٦ ذكرًا")
    }

    func testPrivacyAndAboutShowTheirContent() {
        launch()
        openSettings()
        scrolledTo(app.buttons["settings.privacy"]).tap()
        XCTAssertTrue(app.navigationBars["الخصوصية"].waitForExistence(timeout: 3))
        // In order down the page, which can be longer than the screen.
        for id in ["device", "location", "reminders", "widget", "backups", "delete"] {
            let section = scrolledTo(element("privacy.\(id)"))
            if id == "location" { XCTAssertTrue(section.label.contains("منزلتين عشريتين")) }
        }
        app.navigationBars["الخصوصية"].buttons.firstMatch.tap()

        scrolledTo(app.buttons["settings.about"]).tap()
        XCTAssertTrue(app.navigationBars["حول التطبيق"].waitForExistence(timeout: 3))
        XCTAssertTrue(element("about.content.adhkar").waitForExistence(timeout: 3))
        XCTAssertFalse((element("about.content.adhkar").value as? String ?? "").isEmpty)
        // In order down the page: each pack has a row, so the sources below them can start past the screen.
        for id in ["appVersion", "content.adhkar", "content.library", "content.occasions", "content.ruqyah", "content.salawat", "content.sleep", "content.suwar",
                   "adhkar", "quran", "fonts", "prayerTimes", "adhan", "prohibitedTimes"] {
            XCTAssertTrue(scrolledTo(element("about.\(id)")).exists, id)
        }
    }

    /// `athkar://ruqyah` opens the ruqyah deck over the settings sheet.
    func testADeepLinkOpensItsDeck() {
        launch()
        openSettings()
        app.open(URL(string: "athkar://ruqyah")!)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let confirm = springboard.buttons.matching(NSPredicate(format: "label IN %@", ["Open", "فتح"])).firstMatch
        if confirm.waitForExistence(timeout: 3) { confirm.tap() }
        let back = app.buttons["header.back"]
        XCTAssertTrue(back.waitForExistence(timeout: 6), "a section of أخرى")
        XCTAssertEqual(back.value as? String, "رقية القرين")
        XCTAssertTrue(wait { !self.app.navigationBars["الإعدادات"].exists }, "the settings sheet closed")
    }

    /// On a fresh install the أخرى list offers the web import once; closing it keeps it closed after a relaunch.
    func testTheFirstLaunchImportOfferCanBeClosed() {
        launch(environment: ["ATHKAR_UITEST_IMPORT_OFFER": "1"])
        app.buttons["tab.other"].tap()
        let offer = app.buttons["other.importOffer"]
        XCTAssertTrue(offer.waitForExistence(timeout: 3))
        app.buttons["other.importOffer.close"].tap()
        XCTAssertTrue(wait { !offer.exists })
        launch(reset: false, answer: nil, environment: ["ATHKAR_UITEST_IMPORT_OFFER": "1"])
        app.buttons["tab.other"].tap()
        XCTAssertTrue(app.buttons["other.ruqyah"].waitForExistence(timeout: 3))
        XCTAssertFalse(offer.waitForExistence(timeout: 2))
    }

    /// After an update «ما الجديد» shows the version's notes over the app; the long-order question waits for it, and
    /// «تم» closes it until the next update.
    func testWhatsNewShowsTheVersionsNotesOnceAfterAnUpdate() {
        launch(answer: nil, environment: ["ATHKAR_UITEST_WHATS_NEW": "1"])
        let title = app.navigationBars["ما الجديد"]
        XCTAssertTrue(title.waitForExistence(timeout: 5), "«ما الجديد»")
        XCTAssertTrue(element("whatsNew.intro").exists)
        XCTAssertTrue(element("whatsNew.note.0").waitForExistence(timeout: 3))
        app.buttons["whatsNew.done"].tap()
        XCTAssertTrue(wait { !title.exists }, "closed")
        let question = app.alerts["تأجيل الأذكار الطويلة؟"]
        XCTAssertTrue(question.waitForExistence(timeout: 6), "the long-order question, after it")
        question.buttons[Self.keepOrder].tap()

        launch(reset: false, answer: nil)
        XCTAssertFalse(app.navigationBars["ما الجديد"].waitForExistence(timeout: 2), "closed for good")
    }
}
