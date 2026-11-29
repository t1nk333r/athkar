import XCTest

/// The App Store screenshot set (plans/app-store-release.md, slice 2): the morning deck part-read, a ruqyah page, the
/// أخرى list, أوقات الصلاة, القبلة and التقويم, in light and dark, for Riyadh entered by hand so no shot shows where
/// it was taken. It runs only when the workflow asks for it (`TEST_RUNNER_ATHKAR_STORE_SHOTS=1`, the
/// `store_screenshots` input of ios-ipa.yml), and writes `/tmp/store-shots/<device>/NN-<screen>-<theme>.png`; the
/// workflow drops the alpha channel and uploads them. The date and the times follow the day it runs.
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

    func testCaptureTheStoreSet() {
        launch()
        // Riyadh, entered by hand, so the prayer times, qibla and calendar have a place.
        app.buttons["tab.other"].tap()
        let prayerRow = app.buttons["other.prayerTimes"]
        XCTAssertTrue(prayerRow.waitForExistence(timeout: 3))
        prayerRow.tap()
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
        selectTab("morning")
        for index in 1...5 {
            expectPosition(index, of: 26)
            if app.buttons["deck.card.target"].exists { chooseTarget(1) }
            tapCard(remainingTaps())
        }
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
            XCTAssertTrue(prayerRow.waitForExistence(timeout: 3))
            shot("03-other-\(themeName)")
            for (number, section, ready) in [("04", "prayerTimes", "prayer.time.fajr"),
                                             ("05", "qibla", "qibla.compass"),
                                             ("06", "calendar", "")] {
                app.buttons["other.\(section)"].tap()
                if !ready.isEmpty {
                    XCTAssertTrue(app.descendants(matching: .any)[ready].waitForExistence(timeout: 4), section)
                }
                shot("\(number)-\(section)-\(themeName)")
                app.buttons["header.back"].tap()
                XCTAssertTrue(prayerRow.waitForExistence(timeout: 3))
            }
            selectTab("morning")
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
