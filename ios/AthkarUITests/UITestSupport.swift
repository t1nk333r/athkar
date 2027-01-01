import CryptoKit
import XCTest

/// Arabic-Indic digits, as the app writes every number (`Intl.NumberFormat("ar-EG")`).
func ar(_ value: Int) -> String {
    String(String(value).map { character in
        guard let digit = character.wholeNumberValue else { return character }
        return Character(Unicode.Scalar(0x0660 + UInt32(digit))!)
    })
}

/// Launching, answering the long-order question and reading the deck, shared by the deck UI tests.
@MainActor
class DeckTestCase: XCTestCase {
    var app: XCUIApplication!

    static let keepOrder = "لا، أبقِ الترتيب"
    static let moveLongLast = "نعم، أخّرها"

    override func setUp() async throws {
        continueAfterFailure = false
    }

    /// Launches the app on الأذكار, from an empty database unless `reset` is false, and answers the one-time
    /// long-order question when `answer` is given (it is asked 0.7 s after the first launch). A relaunch reopens on the
    /// tab last used, so it is brought back to الأذكار. `arguments` are added to the launch arguments. الأذكار opens on
    /// الصباح at any time of day unless `environment` sets `ATHKAR_UITEST_PERIOD`.
    func launch(reset: Bool = true, answer: String? = keepOrder, environment: [String: String] = [:],
                arguments: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = (reset ? ["--reset-data"] : []) + arguments
        app.launchEnvironment = ["ATHKAR_UITEST_PERIOD": "morning"].merging(environment) { _, given in given }
        app.launch()
        if !reset {
            let adhkar = app.tabBars.buttons["الأذكار"]
            XCTAssertTrue(adhkar.waitForExistence(timeout: 10), "the tab bar")
            if !adhkar.isSelected { adhkar.tap() }
        }
        XCTAssertTrue(app.buttons["header.more"].firstMatch.waitForExistence(timeout: 10))
        if let answer {
            let alert = app.alerts["تأجيل الأذكار الطويلة؟"]
            XCTAssertTrue(alert.waitForExistence(timeout: 5), "long-order question")
            alert.buttons[answer].tap()
            XCTAssertTrue(wait { !alert.exists })
        }
    }

    // MARK: Elements

    var tapTarget: XCUIElement { app.buttons["deck.card.tap"] }
    var counter: XCUIElement { app.descendants(matching: .any).matching(identifier: "deck.card.counter").firstMatch }
    var position: XCUIElement { app.buttons["deck.position"] }
    var summary: XCUIElement { app.staticTexts["summary.copy"] }
    var nextButton: XCUIElement { app.buttons["deck.next"] }
    var previousButton: XCUIElement { app.buttons["deck.previous"] }
    var resetCardButton: XCUIElement { app.buttons["deck.card.reset"] }
    /// «إعادة» in the «⋯» menu, which this opens.
    var headerReset: XCUIElement {
        openMoreMenu()
        return app.buttons["header.reset"]
    }

    func openMoreMenu() {
        guard !app.buttons["header.reset"].exists else { return }
        app.buttons["header.more"].firstMatch.tap()
        XCTAssertTrue(app.buttons["header.reset"].waitForExistence(timeout: 3), "«⋯» menu")
    }

    /// Whether «إعادة» is enabled; opens the «⋯» menu to read it and closes it again.
    func resetEnabled() -> Bool {
        openMoreMenu()
        let enabled = app.buttons["header.reset"].isEnabled
        // An open menu takes a tap anywhere to close itself, without passing it on.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        _ = wait { !self.app.buttons["header.reset"].exists }
        return enabled
    }

    func card(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "deck.card.\(id)").firstMatch
    }

    // MARK: Waiting

    /// Polls `condition` every 50 ms (XCTest predicate expectations poll once a second).
    @discardableResult
    func wait(timeout: TimeInterval = 4, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        return condition()
    }

    func expectLabel(_ element: XCUIElement, _ label: String, timeout: TimeInterval = 4,
                     file: StaticString = #filePath, line: UInt = #line) {
        let matched = wait(timeout: timeout) { element.exists && element.label == label }
        XCTAssertTrue(matched, "expected «\(label)», found «\(element.exists ? element.label : "<missing>")»",
                      file: file, line: line)
    }

    func expectPosition(_ index: Int, of count: Int, noun: String = "الذكر", file: StaticString = #filePath,
                        line: UInt = #line) {
        expectLabel(position, "\(noun) \(ar(index)) من \(ar(count))", file: file, line: line)
    }

    // MARK: Actions

    /// Taps the current card `times` times.
    func tapCard(_ times: Int = 1) {
        for _ in 0..<times { tapTarget.tap() }
    }

    func openSettings() {
        openMoreMenu()
        app.buttons["header.settings"].tap()
        XCTAssertTrue(app.navigationBars["الإعدادات"].waitForExistence(timeout: 3))
    }

    func closeSettings() {
        app.buttons["settings.close"].tap()
        XCTAssertTrue(wait { !app.navigationBars["الإعدادات"].exists })
    }

    /// Flips a settings switch (the control itself, not its row) and waits for the new value.
    func toggle(_ identifier: String, to on: Bool) {
        let row = reveal(app.switches[identifier])
        XCTAssertTrue(row.exists, identifier)
        if isOn(row) == on { return }
        let control = row.switches.firstMatch.exists ? row.switches.firstMatch : row
        control.tap()
        XCTAssertTrue(wait { isOn(row) == on }, "\(identifier) did not switch")
    }

    func isOn(_ element: XCUIElement) -> Bool {
        (element.value as? String) == "1"
    }

    /// Scrolls the settings form until `element` is on screen (the form builds rows lazily).
    @discardableResult
    func reveal(_ element: XCUIElement) -> XCUIElement {
        let form = app.collectionViews.firstMatch
        for _ in 0..<6 where !(element.exists && element.isHittable) {
            form.swipeUp()
        }
        return element
    }

    func choose(_ option: String, in identifier: String) {
        let control = app.segmentedControls[identifier]
        XCTAssertTrue(control.waitForExistence(timeout: 3), identifier)
        control.buttons[option].tap()
        XCTAssertTrue(wait { control.buttons[option].isSelected }, "\(identifier) → \(option)")
    }

    /// `morning`, `evening`, `other` (its list or last section), or a section of أخرى (`ruqyah`, `suwar`, `tasbih`,
    /// `sleep`, `salawat`, `afterPrayer`, `waking`, a reference group):
    /// أخرى, then its row when the list shows. A section of أخرى hides the switch, so its title leads back first.
    func selectTab(_ id: String) {
        let back = app.buttons["header.back"]
        if back.exists {
            back.tap()
            XCTAssertTrue(app.buttons["tab.other"].waitForExistence(timeout: 3), "the list shows the switch")
        }
        guard ["ruqyah", "suwar", "tasbih", "sleep", "salawat", "afterPrayer", "waking",
               "prayer", "travel", "daily", "hardship", "people", "remembrance", "quran", "duas", "healing"].contains(id) else {
            app.buttons["tab.\(id)"].tap()
            return
        }
        app.buttons["tab.other"].tap()
        let row = app.buttons["other.\(id)"]
        if row.waitForExistence(timeout: 1) { row.tap() }
    }

    /// A tab of the tab bar by its title: «المواقيت», «الأذكار», «القبلة», «رمضان» (in its season) or «المزيد».
    func openRootTab(_ title: String) {
        let tab = app.tabBars.buttons[title]
        XCTAssertTrue(tab.waitForExistence(timeout: 3), title)
        tab.tap()
    }

    /// A section of المزيد (`today`, `calendar`, `occasions`, `ramadan` out of its season), from its list: a section
    /// already open there leads back to the list first.
    func openMoreSection(_ id: String) {
        openRootTab("المزيد")
        let row = app.buttons["more.\(id)"]
        if !row.waitForExistence(timeout: 2), app.buttons["header.back"].exists {
            app.buttons["header.back"].tap()
        }
        XCTAssertTrue(row.waitForExistence(timeout: 3), id)
        row.tap()
    }

    /// A sura's chip above the summary: ruqyah (`qaf`, `jinn`, `takwir`, `kafirun`, `nas`) or «سور» (`kahf`, `yasin`,
    /// `saffat`, `waqiah`, `mulk`).
    func sectionChip(_ id: String) -> XCUIElement {
        app.buttons["deck.section.\(id)"]
    }

    /// Shows a sura through its chip and waits for the chip to be selected.
    func selectSection(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        let chip = sectionChip(id)
        XCTAssertTrue(chip.waitForExistence(timeout: 3), "chip \(id)", file: file, line: line)
        chip.tap()
        XCTAssertTrue(wait { chip.isSelected }, "chip \(id) not selected", file: file, line: line)
    }

    /// Settings → manual completion of the morning, so the deck can be browsed freely.
    func markMorningCompleteManually() {
        openSettings()
        toggle("settings.manual.morning", to: true)
        closeSettings()
    }

    /// «التالي» `times` times, waiting for each card.
    func next(_ times: Int, count: Int, from start: Int, noun: String = "الذكر") {
        for step in 1...times {
            nextButton.tap()
            expectPosition(start + step, of: count, noun: noun)
        }
    }

    func chooseTarget(_ target: Int) {
        app.buttons["deck.card.target"].tap()
        let option = app.buttons[ar(target)].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 3), "target \(target)")
        option.tap()
    }

    // MARK: Test hooks (Debug builds only)

    /// A file whose number of days the app adds to today (`ATHKAR_UITEST_DAY_OFFSET_FILE`), starting at 0 and
    /// removed after the test. Pass `["ATHKAR_UITEST_DAY_OFFSET_FILE": clock.path]` to `launch`.
    func makeDayClock() throws -> URL {
        let clock = URL(fileURLWithPath: "/tmp/athkar-uitest-day-\(UUID().uuidString).txt")
        try setDayOffset(0, clock)
        addTeardownBlock { try? FileManager.default.removeItem(at: clock) }
        return clock
    }

    /// Moves the running app's date; it notices at the next rollover check (tap, reset, foreground…).
    func setDayOffset(_ days: Int, _ clock: URL) throws {
        try String(days).write(to: clock, atomically: true, encoding: .utf8)
    }

    /// Writes a small content pack built from the repository's packs (`ATHKAR_UITEST_CONTENT_DIR`), removed after
    /// the test. `morning`, `evening` and `ruqyah` pick items and segments by ID, in that order; an entry of
    /// `review` puts the review item `morning-90` there. Every other pack the manifest lists is copied unchanged.
    func makeContentPack(morning: [String], evening: [String], ruqyah: [String]) throws -> URL {
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("content")
        func object(_ name: String) throws -> [String: Any] {
            let data = try Data(contentsOf: source.appendingPathComponent(name))
            return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any], name)
        }
        func pick(_ ids: [String], from items: [[String: Any]]) throws -> [[String: Any]] {
            try ids.map { id in
                if id == "review" { return Self.reviewItem }
                return try XCTUnwrap(items.first { $0["id"] as? String == id }, id)
            }
        }

        var manifest = try object("manifest.json")
        var packs = try XCTUnwrap(manifest["packs"] as? [String: [String: Any]])
        var adhkar = try object(try XCTUnwrap(packs["adhkar"]?["file"] as? String))
        var periods = try XCTUnwrap(adhkar["periods"] as? [String: [[String: Any]]])
        periods["morning"] = try pick(morning, from: periods["morning"] ?? [])
        periods["evening"] = try pick(evening, from: periods["evening"] ?? [])
        adhkar["periods"] = periods
        var ruqyahPack = try object(try XCTUnwrap(packs["ruqyah"]?["file"] as? String))
        ruqyahPack["segments"] = try pick(ruqyah, from: ruqyahPack["segments"] as? [[String: Any]] ?? [])

        let directory = URL(fileURLWithPath: "/tmp/athkar-uitest-pack-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        for (packId, pack) in [("adhkar", adhkar), ("ruqyah", ruqyahPack)] {
            let data = try JSONSerialization.data(withJSONObject: pack)
            let file = try XCTUnwrap(packs[packId]?["file"] as? String)
            try data.write(to: directory.appendingPathComponent(file))
            packs[packId]?["sha256"] = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        }
        for (packId, pack) in packs where packId != "adhkar" && packId != "ruqyah" {
            let file = try XCTUnwrap(pack["file"] as? String, packId)
            try FileManager.default.copyItem(at: source.appendingPathComponent(file),
                                            to: directory.appendingPathComponent(file))
        }
        manifest["packs"] = packs
        try JSONSerialization.data(withJSONObject: manifest).write(to: directory.appendingPathComponent("manifest.json"))
        return directory
    }

    static let reviewTitle = "ذكر قيد المراجعة"
    static let reviewCopy = "يُراجَع نصه ومصدره قبل اعتماده."

    /// A review item as `content/schema/adhkar.schema.json` allows it: `text` and `details` are required of every
    /// item, but the card shows `reviewTitle` and `reviewCopy`.
    static let reviewItem: [String: Any] = [
        "id": "morning-90", "kind": "review", "review": true, "text": "نص لا يظهر على البطاقة", "details": [],
        "reviewTitle": reviewTitle, "reviewCopy": reviewCopy,
    ]
}
