import XCTest

/// The App Store screenshot set (plans/app-store-release.md, slice 2): the morning deck part-read, a ruqyah page, the
/// أخرى list, the المواقيت and القبلة tabs and «التقويم» in المزيد, in light and dark, for Riyadh entered by hand so no
/// shot shows where it was taken. It runs only when the workflow asks for it (`TEST_RUNNER_ATHKAR_STORE_SHOTS=1`, the
/// `store_screenshots` input of ios-ipa.yml), and writes `/tmp/store-shots/<device>/NN-<screen>-<theme>.png`; the
/// workflow drops the alpha channel and uploads them. The date and the times follow the day it runs, in Riyadh's time
/// zone (`TZ`); the compass faces the Qibla (`ATHKAR_UITEST_HEADING`), and three earlier days with the morning adhkar
/// read in full give «التقويم» days to show. In the first three days of a month the app's date moves on to the 4th,
/// so those days are in the month the calendar shows.
final class StoreScreenshotUITests: DeckTestCase {
    private var directory: URL!

    override func setUp() async throws {
        try await super.setUp()
        guard ProcessInfo.processInfo.environment["ATHKAR_STORE_SHOTS"] == "1" else {
            throw XCTSkip("The store screenshots run only from ios-ipa.yml's store_screenshots input.")
        }
        let device = (ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "device")
            .lowercased().replacingOccurrences(of: " ", with: "-")
        directory = URL(fileURLWithPath: "/tmp/store-shots/\(device)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func testCaptureTheStoreSet() throws {
        let clock = try makeDayClock()
        launch(environment: ["ATHKAR_UITEST_DAY_OFFSET_FILE": clock.path, "TZ": "Asia/Riyadh",
                             "ATHKAR_UITEST_HEADING": "244"])

        // The morning adhkar read in full on the three days before the app's date, for the calendar.
        var riyadh = Calendar(identifier: .gregorian)
        riyadh.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Riyadh"))
        let shown = max(0, 4 - riyadh.component(.day, from: Date()))
        for day in shown - 3 ..< shown {
            XCUIDevice.shared.press(.home)
            try setDayOffset(day, clock)
            app.activate()
            selectTab("morning")
            readMorning(through: 26)
            // The completion sheet covers the tab bar until it is closed.
            XCTAssertTrue(app.buttons["completion.dismiss"].waitForExistence(timeout: 4), "the completion sheet")
            app.buttons["completion.dismiss"].tap()
            XCTAssertTrue(wait { !app.buttons["completion.dismiss"].exists })
        }
        XCUIDevice.shared.press(.home)
        try setDayOffset(shown, clock)
        app.activate()

        // Riyadh, entered by hand, so the prayer times, qibla and calendar have a place.
        openRootTab("المواقيت")
        XCTAssertTrue(app.buttons["prayer.manual"].waitForExistence(timeout: 3))
        app.buttons["prayer.manual"].tap()
        let latitude = app.textFields["prayer.manual.latitude"]
        XCTAssertTrue(latitude.waitForExistence(timeout: 3))
        latitude.tap()
        latitude.typeText("24.71")
        let longitude = app.textFields["prayer.manual.longitude"]
        longitude.tap()
        longitude.typeText("46.68")
        app.buttons["prayer.manual.save"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["prayer.time.fajr"].waitForExistence(timeout: 4))

        // Progress to show: the first five morning adhkar read, and three ruqyah segments.
        openRootTab("الأذكار")
        selectTab("morning")
        readMorning(through: 5)
        selectTab("ruqyah")
        for segment in 1...3 {
            expectPosition(segment, of: 6, noun: "المقطع")
            tapCard()
        }

        for (theme, themeName) in [("فاتح", "light"), ("داكن", "dark")] {
            openSettings()
            choose(theme, in: "settings.theme")
            choose("متوسط", in: "settings.textSize")
            closeSettings()

            selectTab("morning")
            shot("01-adhkar-\(themeName)")
            selectTab("ruqyah")
            expectPosition(4, of: 6, noun: "المقطع")
            shot("02-ruqyah-\(themeName)")
            app.buttons["header.back"].tap()
            XCTAssertTrue(app.buttons["other.ruqyah"].waitForExistence(timeout: 3))
            shot("03-other-\(themeName)")
            openRootTab("المواقيت")
            XCTAssertTrue(app.descendants(matching: .any)["prayer.time.fajr"].waitForExistence(timeout: 4))
            shot("04-prayerTimes-\(themeName)")
            openRootTab("القبلة")
            XCTAssertTrue(app.descendants(matching: .any)["qibla.compass"].waitForExistence(timeout: 4))
            shot("05-qibla-\(themeName)")
            openMoreSection("calendar")
            XCTAssertTrue(app.buttons["calendar.previous"].waitForExistence(timeout: 4))
            shot("06-calendar-\(themeName)")
            openRootTab("الأذكار")
            selectTab("morning")
        }
    }

    /// Reads the morning adhkar from the first through `last`, a target of one where an item offers a choice. A run of a
    /// hundred taps can lose one, so an item still unfinished after its taps gets the taps it still lacks.
    private func readMorning(through last: Int) {
        for index in 1...last {
            expectPosition(index, of: 26)
            if app.buttons["deck.card.target"].exists { chooseTarget(1) }
            for _ in 0..<3 {
                tapCard(remainingTaps())
                let finished = index == 26
                    ? app.buttons["completion.dismiss"].waitForExistence(timeout: 2)
                    : wait(timeout: 2) { position.label == "الذكر \(ar(index + 1)) من \(ar(26))" }
                if finished { break }
            }
        }
    }

    /// From the counter's spoken label: «ذكر ٢، كُرّر ١ من أصل ٣ مرات» leaves 2; a single item leaves 1.
    private func remainingTaps() -> Int {
        let label = counter.label
        guard let done = label.range(of: "كُرّر "), let of = label.range(of: " من أصل "),
              let times = label.range(of: " مرات")
        else { return 1 }
        return max(0, number(label[of.upperBound..<times.lowerBound]) - number(label[done.upperBound..<of.lowerBound]))
    }

    private func number(_ digits: Substring) -> Int {
        Int(String(digits.map { character in
            character.unicodeScalars.first.map { scalar in
                (0x0660...0x0669).contains(scalar.value) ? Character(String(scalar.value - 0x0660)) : character
            } ?? character
        })) ?? 0
    }

    private func shot(_ name: String) {
        RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertNoThrow(try screenshot.pngRepresentation.write(to: directory.appendingPathComponent("\(name).png")))
    }
}
