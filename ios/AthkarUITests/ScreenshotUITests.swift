import XCTest

/// Light and dark RTL screenshots of the adhkar deck, a ruqyah page (at the three text sizes), the completion dialog,
/// الإعدادات (and in each of «الألوان»), أوقات الصلاة, أخرى and «التقويم», written to /tmp/slice4-shots/ and attached to the test result.
final class ScreenshotUITests: DeckTestCase {
    private let directory = URL(fileURLWithPath: "/tmp/slice4-shots", isDirectory: true)

    func testCaptureDeckRuqyahAndCompletion() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        launch()

        // A ruqyah page mid-count: segment 4 (سورة ق ٢٣–٢٩, seven readings), three read once 1–3 are read.
        selectTab("ruqyah")
        for segment in 1...3 {
            expectPosition(segment, of: 6, noun: "المقطع")
            tapCard()
        }
        expectPosition(4, of: 6, noun: "المقطع")
        tapCard(3)
        selectTab("morning")

        for (theme, themeName) in [("فاتح", "light"), ("داكن", "dark")] {
            for (size, sizeName) in [("صغير", "small"), ("متوسط", "medium"), ("كبير", "large")] {
                openSettings()
                choose(theme, in: "settings.theme")
                choose(size, in: "settings.textSize")
                closeSettings()
                selectTab("morning")
                shot("adhkar-deck-\(themeName)-\(sizeName)")
                selectTab("ruqyah")
                expectPosition(4, of: 6, noun: "المقطع")
                shot("ruqyah-page-\(themeName)-\(sizeName)")
            }
        }

        openSettings()
        choose("فاتح", in: "settings.theme")
        choose("متوسط", in: "settings.textSize")
        closeSettings()
        selectTab("morning")
        completeDeck(count: 26)
        XCTAssertTrue(app.staticTexts["completion.title"].waitForExistence(timeout: 4))
        shot("completion-morning-light")
        app.buttons["completion.primary"].tap()

        openSettings()
        choose("داكن", in: "settings.theme")
        closeSettings()
        expectLabel(summary, "٠ من ٢٤ ذكرًا")
        completeDeck(count: 24)
        XCTAssertTrue(app.staticTexts["completion.title"].waitForExistence(timeout: 4))
        shot("completion-evening-dark")
    }

    /// الإعدادات in light and dark: the top of the page, its middle and its end.
    func testCaptureSettings() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        launch()
        for (theme, themeName) in [("فاتح", "light"), ("داكن", "dark")] {
            openSettings()
            choose(theme, in: "settings.theme")
            shot("settings-\(themeName)-top")
            let form = app.collectionViews.firstMatch
            form.swipeUp()
            shot("settings-\(themeName)-middle")
            for _ in 0..<3 { form.swipeUp() }
            shot("settings-\(themeName)-end")
            closeSettings()
        }
    }

    /// «الألوان»: الإعدادات and the morning deck in «الكلاسيكي» (the default) light and dark, «أسود» dark and light (where
    /// it shows the classic colours) and «الأزرق» dark; the choice survives a relaunch.
    func testCaptureColourThemes() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        launch()
        openSettings()
        let colours = app.segmentedControls["settings.colourTheme"]
        XCTAssertTrue(colours.waitForExistence(timeout: 3))
        XCTAssertTrue(colours.buttons["الكلاسيكي"].isSelected, "«الكلاسيكي» is the default")
        XCTAssertTrue(app.descendants(matching: .any)["settings.colourTheme.note"].exists)
        closeSettings()
        for (colour, colourName, theme, themeName) in [("الكلاسيكي", "classic", "داكن", "dark"),
                                                       ("الكلاسيكي", "classic", "فاتح", "light"),
                                                       ("أسود", "amoled", "داكن", "dark"),
                                                       ("أسود", "amoled", "فاتح", "light"),
                                                       ("الأزرق", "navy", "داكن", "dark")] {
            openSettings()
            choose(theme, in: "settings.theme")
            choose(colour, in: "settings.colourTheme")
            shot("colours-\(colourName)-\(themeName)-settings")
            closeSettings()
            selectTab("morning")
            shot("colours-\(colourName)-\(themeName)-deck")
        }

        launch(reset: false, answer: nil)
        openSettings()
        XCTAssertTrue(app.segmentedControls["settings.colourTheme"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.segmentedControls["settings.colourTheme"].buttons["الأزرق"].isSelected,
                      "the choice survives a relaunch")
        choose("الكلاسيكي", in: "settings.colourTheme")
        closeSettings()
    }

    /// أوقات الصلاة in light and dark, for Riyadh entered by hand: the day, the prayer counted to and the times.
    func testCapturePrayerTimes() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        launch()
        for (index, (theme, themeName)) in [("فاتح", "light"), ("داكن", "dark")].enumerated() {
            openRootTab("الأذكار")
            openSettings()
            choose(theme, in: "settings.theme")
            closeSettings()
            openRootTab("المواقيت")
            if index == 0 {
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
            }
            XCTAssertTrue(app.descendants(matching: .any)["prayer.time.fajr"].waitForExistence(timeout: 4))
            shot("prayer-times-\(themeName)")
        }
    }

    /// أخرى as a list and as a grid and «التقويم», in light and dark; «التقويم» again at the largest accessibility
    /// text size.
    func testCaptureOtherAndCalendar() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        launch()
        for (theme, themeName) in [("فاتح", "light"), ("داكن", "dark")] {
            openRootTab("الأذكار")
            openSettings()
            choose(theme, in: "settings.theme")
            closeSettings()
            selectTab("other")
            for (layout, layoutName) in [("قائمة", "list"), ("شبكة", "grid")] {
                app.buttons["header.more"].firstMatch.tap()
                let option = app.buttons[layout]
                XCTAssertTrue(option.waitForExistence(timeout: 3), layout)
                option.tap()
                XCTAssertTrue(wait { !option.exists }, "the menu closes")
                XCTAssertTrue(app.buttons["other.tasbih"].waitForExistence(timeout: 3))
                shot("other-\(layoutName)-\(themeName)")
            }
            openMoreSection("calendar")
            XCTAssertTrue(app.buttons["calendar.previous"].waitForExistence(timeout: 3))
            shot("calendar-\(themeName)")
            // The months before, whose Hijri months start with two-word names («جمادى الآخرة», «جمادى الأولى»,
            // «ربيع الآخر»).
            for back in 1...2 {
                app.buttons["calendar.previous"].tap()
                shot("calendar-\(themeName)-previous\(back)")
            }
            app.buttons["calendar.next"].tap()
            app.buttons["calendar.next"].tap()
        }

        launch(reset: false, answer: nil,
               arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        openMoreSection("calendar")
        XCTAssertTrue(app.buttons["calendar.previous"].waitForExistence(timeout: 3))
        shot("calendar-dark-ax5")
        app.buttons["calendar.previous"].tap()
        shot("calendar-dark-ax5-previous1")
        app.buttons["calendar.next"].tap()
        app.swipeUp()
        shot("calendar-dark-ax5-totals")
    }

    /// Reads every card of the current adhkar deck to its target, choosing 1 where the reader may.
    private func completeDeck(count: Int) {
        for index in 1...count {
            expectPosition(index, of: count)
            if app.buttons["deck.card.target"].exists {
                chooseTarget(1)
            }
            tapCard(remainingTaps())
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
        RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        let device = (ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? "device")
            .lowercased().replacingOccurrences(of: " ", with: "-")
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "\(device)-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
        let file = directory.appendingPathComponent("\(device)-\(name).png")
        XCTAssertNoThrow(try screenshot.pngRepresentation.write(to: file))
    }
}
