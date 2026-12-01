import XCTest

/// The deck workflows of NATIVE_APP_PLAN.md §3.1 against the PWAs' behaviour and wording.
final class DeckUITests: DeckTestCase {
    /// Tap to count; a card at its target locks, fires auto-advance, and «التالي» waits for it.
    func testTapCountsCompletesAndAdvances() {
        launch()
        expectPosition(1, of: 26)
        XCTAssertTrue(card("morning-01").exists)
        expectLabel(counter, "ذكر ١، لم يُعلَّم كمقروء")
        XCTAssertFalse(nextButton.isEnabled, "next waits for the card to be read")
        expectLabel(summary, "٠ من ٢٦ ذكرًا")

        tapCard()
        expectPosition(2, of: 26)
        expectLabel(summary, "١ من ٢٦ ذكرًا")

        // A counted item: three taps, then it advances.
        expectLabel(counter, "ذكر ٢، كُرّر ٠ من أصل ٣ مرات")
        tapCard(2)
        expectLabel(counter, "ذكر ٢، كُرّر ٢ من أصل ٣ مرات")
        expectPosition(2, of: 26)
        XCTAssertFalse(nextButton.isEnabled)
        tapCard()
        expectPosition(3, of: 26)
        expectLabel(summary, "٢ من ٢٦ ذكرًا")

        // Back to the first card: read, locked, and resettable without a question (target below 50).
        previousButton.tap()
        previousButton.tap()
        expectPosition(1, of: 26)
        expectLabel(counter, "ذكر ١، قُرئ")
        XCTAssertFalse(tapTarget.isEnabled, "a completed card no longer counts")
        XCTAssertTrue(nextButton.isEnabled)
        resetCardButton.tap()
        expectLabel(counter, "ذكر ١، لم يُعلَّم كمقروء")
        expectLabel(summary, "١ من ٢٦ ذكرًا")
        XCTAssertFalse(resetCardButton.isEnabled)
    }

    /// Swipe with axis lock: rightward is forward (RTL), a card not yet read cannot be left forward, vertical
    /// drags never navigate.
    func testSwipeNavigatesWithAxisLock() {
        launch()
        swipe("morning-01", .right)
        expectPosition(1, of: 26)
        tapCard()
        expectPosition(2, of: 26)
        swipe("morning-02", .left)
        expectPosition(1, of: 26)
        swipe("morning-01", .up)
        swipe("morning-01", .down)
        expectPosition(1, of: 26)
        swipe("morning-01", .right)
        expectPosition(2, of: 26)
        swipe("morning-02", .right)
        expectPosition(2, of: 26)
    }

    /// «التنقل دون إكمال العدد» on: a forward swipe and «التالي» leave a card whose count is not finished, and nothing
    /// is counted; off again, the lock is back.
    func testAdvanceUnfinishedSwipesPastAnUnfinishedCard() {
        launch()
        expectPosition(1, of: 26)
        XCTAssertFalse(nextButton.isEnabled)
        openSettings()
        toggle("settings.advanceUnfinished", to: true)
        closeSettings()

        XCTAssertTrue(nextButton.isEnabled, "next no longer waits for the card")
        swipe("morning-01", .right)
        expectPosition(2, of: 26)
        expectLabel(summary, "٠ من ٢٦ ذكرًا")
        expectLabel(counter, "ذكر ٢، كُرّر ٠ من أصل ٣ مرات")
        nextButton.tap()
        expectPosition(3, of: 26)
        previousButton.tap()
        previousButton.tap()
        expectLabel(counter, "ذكر ١، لم يُعلَّم كمقروء")
        expectLabel(summary, "٠ من ٢٦ ذكرًا")

        openSettings()
        toggle("settings.advanceUnfinished", to: false)
        closeSettings()
        XCTAssertFalse(nextButton.isEnabled, "the lock is back")
        swipe("morning-01", .right)
        expectPosition(1, of: 26)
    }

    private enum Direction { case left, right, up, down }

    /// Swipes the card, then waits out the 450 ms in which the PWA ignores taps after a horizontal swipe.
    private func swipe(_ id: String, _ direction: Direction) {
        let element = card(id)
        switch direction {
        case .left: element.swipeLeft()
        case .right: element.swipeRight()
        case .up: element.swipeUp()
        case .down: element.swipeDown()
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.5))
    }

    /// The «الهدف» picker: 1, 10 or 100; the count is clamped to a lower target; reaching it advances.
    func testTargetChangeOneTenHundred() {
        launch()
        markMorningCompleteManually()
        next(19, count: 26, from: 1)
        XCTAssertTrue(card("morning-20").exists)
        expectLabel(counter, "ذكر ٢٠، كُرّر ٠ من أصل ١٠٠ مرات")

        chooseTarget(10)
        expectLabel(counter, "ذكر ٢٠، كُرّر ٠ من أصل ١٠ مرات")
        tapCard(10)
        expectPosition(21, of: 26)
        previousButton.tap()
        expectLabel(counter, "ذكر ٢٠، كُرّر ١٠ من أصل ١٠ مرات، اكتمل")

        chooseTarget(1)
        expectLabel(counter, "ذكر ٢٠، كُرّر ١ من أصل ١ مرات، اكتمل")
        chooseTarget(100)
        expectLabel(counter, "ذكر ٢٠، كُرّر ١ من أصل ١٠٠ مرات")
        XCTAssertTrue(tapTarget.isEnabled)
    }

    /// Manual completion: the period reads complete outside the app and the deck can be browsed; turning it off
    /// restores the counters' view.
    func testManualCompletion() {
        launch()
        XCTAssertFalse(nextButton.isEnabled)
        openSettings()
        // The form builds its rows lazily, and the reminders section puts this one below the first screen.
        reveal(app.switches["settings.manual.morning"])
        XCTAssertTrue(app.staticTexts["لم تُسجل كمكتملة"].exists)
        toggle("settings.manual.morning", to: true)
        XCTAssertTrue(app.staticTexts["اكتملت خارج التطبيق"].exists)
        closeSettings()

        expectLabel(summary, "اكتملت أذكار الصباح خارج التطبيق")
        XCTAssertEqual(app.buttons["tab.morning"].label, "أذكار الصباح، مكتملة اليوم")
        XCTAssertTrue(nextButton.isEnabled)
        nextButton.tap()
        expectPosition(2, of: 26)

        openSettings()
        toggle("settings.manual.morning", to: false)
        closeSettings()
        expectLabel(summary, "٠ من ٢٦ ذكرًا")
        XCTAssertEqual(app.buttons["tab.morning"].label, "أذكار الصباح")
        XCTAssertFalse(nextButton.isEnabled)
    }

    /// «تأخير الأذكار الطويلة» moves items of ten or more repetitions before the last one, keeps their numbers and
    /// the current card, and turning it off restores the content order.
    func testLongOrderReordersDeck() {
        launch()
        markMorningCompleteManually()
        next(19, count: 26, from: 1)
        XCTAssertTrue(card("morning-20").exists)

        openSettings()
        toggle("settings.longOrder", to: true)
        closeSettings()
        // The deck is m01…m19, m22, m23, m26, then the long m20, m21, m24, then m25 (still last).
        expectPosition(23, of: 26)
        XCTAssertTrue(card("morning-20").exists)
        previousButton.tap()
        expectPosition(22, of: 26)
        XCTAssertTrue(card("morning-26").exists)
        next(3, count: 26, from: 22)
        XCTAssertTrue(card("morning-24").exists)
        nextButton.tap()
        expectPosition(26, of: 26)
        XCTAssertTrue(card("morning-25").exists)

        openSettings()
        toggle("settings.longOrder", to: false)
        closeSettings()
        expectPosition(26, of: 26)
        XCTAssertTrue(card("morning-25").exists)
        previousButton.tap()
        XCTAssertTrue(card("morning-26").exists)
        expectPosition(25, of: 26)
    }

    /// The reset picker: today's counters at once; week and everything after a question that can be declined.
    func testScopedReset() {
        launch()
        XCTAssertFalse(resetEnabled(), "nothing to reset yet")
        tapCard()
        expectLabel(summary, "١ من ٢٦ ذكرًا")

        headerReset.tap()
        app.buttons["reset.day"].tap()
        expectLabel(summary, "٠ من ٢٦ ذكرًا")
        expectPosition(1, of: 26)
        XCTAssertTrue(wait { !self.resetEnabled() })

        tapCard()
        expectLabel(summary, "١ من ٢٦ ذكرًا")
        headerReset.tap()
        app.buttons["reset.week"].tap()
        let week = app.alerts["حذف سجل هذا الأسبوع؟"]
        XCTAssertTrue(week.waitForExistence(timeout: 3))
        XCTAssertTrue(week.staticTexts["ستُعاد عدادات اليوم، وسيُحذف سجل آخر سبعة أيام. لا يمكن التراجع."].exists)
        week.buttons["إلغاء"].tap()
        expectLabel(summary, "١ من ٢٦ ذكرًا")

        headerReset.tap()
        app.buttons["reset.everything"].tap()
        let everything = app.alerts["حذف كل شيء؟"]
        XCTAssertTrue(everything.waitForExistence(timeout: 3))
        XCTAssertTrue(everything.staticTexts["ستُعاد العدادات وسيُحذف السجل كاملًا. لا يمكن التراجع."].exists)
        everything.buttons["إعادة"].tap()
        expectLabel(summary, "٠ من ٢٦ ذكرًا")
        XCTAssertTrue(wait { !self.resetEnabled() })
    }

    /// Ruqyah: one section per sura, picked by its chip. Segments repeat 1 or 7 times, «التالي» waits for each, and
    /// the deck advances when one is done. Completing a sura records it and opens its dialog, whose «الانتقال إلى …»
    /// opens the next incomplete sura; the 33rd reading records the day and opens the day's dialog; «بدء رقية جديدة»
    /// restarts the counters on ق but keeps today's record; «كل شيء» removes it.
    func testRuqyahRepeatCountingToCompletion() {
        launch()
        selectTab("ruqyah")
        XCTAssertTrue(sectionChip("qaf").waitForExistence(timeout: 3))
        XCTAssertTrue(sectionChip("qaf").isSelected, "opens on ق")
        XCTAssertEqual(sectionChip("qaf").label, "سورة ق")
        expectPosition(1, of: 6, noun: "المقطع")
        expectLabel(summary, "٠ من ١٢ تكرارًا")
        expectLabel(app.staticTexts["summary.status"], "رقية اليوم: ٠ من ٣٣ تكرارًا")
        XCTAssertFalse(nextButton.isEnabled, "next waits for the segment to be read")

        let suwar: [(id: String, surah: String, repeats: [Int])] = [
            ("qaf", "سورة ق", [1, 1, 1, 7, 1, 1]),
            ("jinn", "سورة الجن", [1, 1, 1, 1]),
            ("takwir", "سورة التكوير", [1, 1, 1]),
            ("kafirun", "سورة الكافرون", [7]),
            ("nas", "سورة الناس", [7]),
        ]
        let title = app.staticTexts["completion.title"]
        var read = 0
        for (position, sura) in suwar.enumerated() {
            XCTAssertTrue(wait { self.sectionChip(sura.id).isSelected }, "\(sura.id) shown")
            expectLabel(summary, "٠ من \(ar(sura.repeats.reduce(0, +))) تكرارًا")
            for (index, times) in sura.repeats.enumerated() {
                expectPosition(index + 1, of: sura.repeats.count, noun: "المقطع")
                if times > 1 {
                    tapCard(times - 1)
                    XCTAssertTrue(counter.label.hasSuffix("تم \(ar(times - 1)) من \(ar(times))"), counter.label)
                    expectPosition(index + 1, of: sura.repeats.count, noun: "المقطع")
                    XCTAssertFalse(nextButton.isEnabled, "next waits for every repeat")
                }
                tapCard(times > 1 ? 1 : times)
                read += times
            }
            XCTAssertTrue(title.waitForExistence(timeout: 4), "\(sura.id) dialog")
            XCTAssertTrue(app.staticTexts["completion.time"].label.hasPrefix("وقت الإكمال: "))
            guard position + 1 < suwar.count else { break }
            XCTAssertEqual(title.label, "اكتملت قراءة \(sura.surah) بحمد الله")
            let next = app.buttons["completion.primary"]
            XCTAssertEqual(next.label, "الانتقال إلى \(suwar[position + 1].surah)")
            if position == 0 {
                // «تم» keeps the completed sura on screen; its chip then opens the next one.
                app.buttons["completion.dismiss"].tap()
                XCTAssertTrue(wait { !title.exists })
                expectLabel(summary, "اكتملت سورة ق اليوم")
                XCTAssertFalse(tapTarget.isEnabled, "a completed segment no longer counts")
                selectSection(suwar[position + 1].id)
            } else {
                next.tap()
                XCTAssertTrue(wait { !title.exists })
            }
            XCTAssertEqual(sectionChip(sura.id).label, "\(sura.surah)، مكتملة اليوم")
            expectLabel(app.staticTexts["summary.status"], "رقية اليوم: \(ar(read)) من ٣٣ تكرارًا")
        }

        XCTAssertEqual(title.label, "تمت الرقية بحمد الله")
        expectLabel(summary, "اكتملت سورة الناس اليوم")
        XCTAssertTrue(app.staticTexts["summary.status"].label.hasPrefix("تمت رقية اليوم في"))

        app.buttons["completion.primary"].tap()
        XCTAssertTrue(wait { self.sectionChip("qaf").isSelected }, "a new reading opens ق")
        expectLabel(summary, "٠ من ١٢ تكرارًا")
        expectPosition(1, of: 6, noun: "المقطع")
        XCTAssertTrue(app.staticTexts["summary.status"].label.hasPrefix("تمت رقية اليوم في"), "history kept")
        for sura in suwar {
            XCTAssertEqual(sectionChip(sura.id).label, sura.surah, "\(sura.id) restarted")
        }

        // The أخرى list marks the section done and gives the whole day's count; its row reopens the deck. The
        // section hides the switch; the list shows it again.
        XCTAssertFalse(app.buttons["tab.other"].exists, "a section of أخرى hides the switch")
        app.buttons["header.back"].tap()
        XCTAssertEqual(app.buttons["tab.other"].label, "أخرى")
        XCTAssertTrue(app.buttons["other.ruqyah"].waitForExistence(timeout: 3))
        XCTAssertEqual(app.buttons["other.ruqyah"].label, "رقية القرين، مكتملة اليوم")
        XCTAssertEqual(app.buttons["other.ruqyah"].value as? String, "٠ من ٣٣ تكرارًا")
        XCTAssertFalse(app.buttons["other.afterPrayer"].exists, "not built yet, so not listed")
        XCTAssertFalse(resetEnabled(), "nothing to reset on the list")
        app.buttons["other.ruqyah"].tap()
        expectPosition(1, of: 6, noun: "المقطع")
        XCTAssertTrue(sectionChip("qaf").isSelected)

        headerReset.tap()
        app.buttons["reset.everything"].tap()
        let everything = app.alerts["حذف كل شيء؟"]
        XCTAssertTrue(everything.waitForExistence(timeout: 3))
        XCTAssertTrue(everything.staticTexts["ستُعاد العدادات وسيُحذف السجل كاملًا (يوم واحد). لا يمكن التراجع."].exists)
        everything.buttons["إعادة"].tap()
        expectLabel(app.staticTexts["summary.status"], "رقية اليوم: ٠ من ٣٣ تكرارًا")
        XCTAssertTrue(wait { !self.resetEnabled() })
    }

    /// Counters, targets, settings (theme included) and the answered question survive a relaunch; each deck reopens
    /// on its first unread card.
    func testStateSurvivesRelaunch() {
        launch(answer: Self.moveLongLast)
        tapCard()
        expectPosition(2, of: 26)
        tapCard()
        expectLabel(counter, "ذكر ٢، كُرّر ١ من أصل ٣ مرات")
        openSettings()
        choose("داكن", in: "settings.theme")
        choose("كبير", in: "settings.textSize")
        choose("واسع", in: "settings.lineSpacing")
        // Down the page: «أثناء القراءة» comes before «إكمال الورد يدويًا».
        toggle("settings.haptics", to: false)
        toggle("settings.manual.evening", to: true)
        closeSettings()
        selectTab("ruqyah")
        tapCard()
        expectPosition(2, of: 6, noun: "المقطع")

        app.terminate()
        launch(reset: false, answer: nil)
        XCTAssertFalse(app.alerts["تأجيل الأذكار الطويلة؟"].waitForExistence(timeout: 2), "asked only once")
        expectPosition(2, of: 26)
        expectLabel(counter, "ذكر ٢، كُرّر ١ من أصل ٣ مرات")
        expectLabel(summary, "١ من ٢٦ ذكرًا")
        XCTAssertEqual(app.buttons["tab.evening"].label, "أذكار المساء، مكتملة اليوم")

        openSettings()
        XCTAssertTrue(app.segmentedControls["settings.theme"].buttons["داكن"].isSelected)
        XCTAssertTrue(app.segmentedControls["settings.textSize"].buttons["كبير"].isSelected)
        XCTAssertTrue(app.segmentedControls["settings.lineSpacing"].buttons["واسع"].isSelected)
        XCTAssertTrue(isOn(reveal(app.switches["settings.longOrder"])))
        XCTAssertFalse(isOn(reveal(app.switches["settings.haptics"])))
        XCTAssertTrue(isOn(reveal(app.switches["settings.manual.evening"])))
        closeSettings()

        selectTab("ruqyah")
        XCTAssertTrue(sectionChip("qaf").isSelected)
        expectPosition(2, of: 6, noun: "المقطع")
        expectLabel(summary, "١ من ١٢ تكرارًا")
        expectLabel(app.staticTexts["summary.status"], "رقية اليوم: ١ من ٣٣ تكرارًا")
    }
}
