import AthkarCore
import Foundation
import GRDB
import UIKit
import XCTest
@testable import Athkar

/// The one router (spec/routes.md) on the actual `AppModel`, the quick-action inbox, and «حذف كل البيانات» with its
/// notification adapter.
final class RoutingAndDeleteAllTests: XCTestCase {
    private static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    private var suites: [String] = []

    override func tearDown() {
        for suite in suites { UserDefaults().removePersistentDomain(forName: suite) }
        super.tearDown()
    }

    /// Flags of the test's own, so the import offer never reads or writes the app's.
    private func flags() -> UserDefaults {
        let suite = "athkar.tests.\(UUID().uuidString)"
        suites.append(suite)
        return UserDefaults(suiteName: suite)!
    }

    @MainActor
    private func makeApp(_ support: NativeTestSupport, center: RecordingReminderCenter = RecordingReminderCenter(),
                         diagnostics: MemoryDiagnosticsStore = MemoryDiagnosticsStore(),
                         widget: RecordingPrayerWidget = RecordingPrayerWidget(),
                         clock: @escaping () -> Date = { Date() }, adhan: RecordingAdhanAudio = RecordingAdhanAudio(),
                         flags: UserDefaults? = nil, openedAt: Date = Date()) throws -> AppModel {
        try AppModel(database: support.database, content: support.content, today: support.today,
                     notifications: center, reminderClock: clock, diagnosticsStore: diagnostics, widget: widget,
                     adhanAudio: adhan, flags: flags ?? self.flags(), openedAt: openedAt)
    }

    // MARK: «ما الجديد»

    /// A fresh install starts with «ما الجديد» seen. An update (an earlier version closed the import offer) shows it
    /// at every launch until it is closed, then never again.
    @MainActor
    func testWhatsNewShowsOnceAfterAnUpdateAndNeverOnAFreshInstall() throws {
        let fresh = flags()
        XCTAssertFalse(try makeApp(try NativeTestSupport(), flags: fresh).showsWhatsNew, "a fresh install")
        XCTAssertEqual(fresh.string(forKey: AppModel.whatsNewSeenKey), AppModel.whatsNewRelease)

        let updated = flags()
        updated.set(true, forKey: AppModel.importOfferClosedKey)
        let support = try NativeTestSupport()
        let app = try makeApp(support, flags: updated)
        XCTAssertTrue(app.showsWhatsNew)
        XCTAssertTrue(try makeApp(support, flags: updated).showsWhatsNew, "until it is closed")
        app.closeWhatsNew()
        XCTAssertFalse(app.showsWhatsNew)
        XCTAssertEqual(updated.string(forKey: AppModel.whatsNewSeenKey), AppModel.whatsNewRelease)
        XCTAssertFalse(try makeApp(support, flags: updated).showsWhatsNew, "closed for good")
    }

    /// It lists this version's notes, the store's What's New bundled with the app, and comes once more after each
    /// update: someone who closed the widgets' notes (1.21 to 1.26 stored `widgets`) sees this version's.
    @MainActor
    func testWhatsNewListsThisVersionsNotesOnceAfterEachUpdate() throws {
        XCTAssertEqual(WhatsNew.notes("• one\n\n  •  two  \nthree\n"), ["one", "two", "three"])
        XCTAssertFalse(AppModel.whatsNewRelease.isEmpty)
        let updated = flags()
        updated.set(true, forKey: AppModel.importOfferClosedKey)
        updated.set("widgets", forKey: AppModel.whatsNewSeenKey)
        let support = try NativeTestSupport()
        let app = try makeApp(support, flags: updated)
        XCTAssertTrue(app.showsWhatsNew)
        XCTAssertFalse(app.whatsNewNotes.isEmpty)
        XCTAssertEqual(app.whatsNewNotes, WhatsNew.bundledNotes())
        XCTAssertFalse(app.whatsNewNotes.contains { $0.hasPrefix("•") || $0.isEmpty })
        app.closeWhatsNew()
        XCTAssertEqual(updated.string(forKey: AppModel.whatsNewSeenKey), AppModel.whatsNewRelease)
        XCTAssertFalse(try makeApp(support, flags: updated).showsWhatsNew, "until the next update")
    }

    /// An update from a version that never closed the import offer is told apart by the data the database holds.
    @MainActor
    func testWhatsNewShowsWhenTheDatabaseHoldsData() throws {
        let support = try NativeTestSupport()
        try support.database.location.save(LocationProfile(latitude: 24.71, longitude: 46.68, zoneId: "Asia/Riyadh",
                                                           source: .manual, updatedAt: nil))
        let app = try makeApp(support, flags: flags())
        XCTAssertTrue(app.showsWhatsNew)
        XCTAssertFalse(app.offersWebImport)
    }

    // MARK: The أخرى layout

    /// The أخرى layout starts as the list and is kept for the next launch; a value the app does not know reads as
    /// the list.
    @MainActor
    func testOtherLayoutIsKeptForTheNextLaunch() throws {
        let support = try NativeTestSupport()
        let flags = flags()
        let first = try makeApp(support, flags: flags)
        XCTAssertEqual(first.otherLayout, .list)
        first.otherLayout = .grid
        XCTAssertEqual(flags.string(forKey: AppModel.otherLayoutKey), "grid")
        XCTAssertEqual(try makeApp(support, flags: flags).otherLayout, .grid)
        flags.set("tiles", forKey: AppModel.otherLayoutKey)
        XCTAssertEqual(try makeApp(support, flags: flags).otherLayout, .list)
        XCTAssertNil(first.failure)
    }

    /// A prayer time's time left shows in its row until «فقاعة» is chosen, and the choice is kept for the next launch;
    /// a value the app does not know reads as the row.
    @MainActor
    func testTimeLeftStyleIsKeptForTheNextLaunch() throws {
        let support = try NativeTestSupport()
        let flags = flags()
        let first = try makeApp(support, flags: flags)
        XCTAssertEqual(first.timeLeftStyle, .inline)
        first.timeLeftStyle = .bubble
        XCTAssertEqual(flags.string(forKey: AppModel.timeLeftStyleKey), "bubble")
        XCTAssertEqual(try makeApp(support, flags: flags).timeLeftStyle, .bubble)
        flags.set("toast", forKey: AppModel.timeLeftStyleKey)
        XCTAssertEqual(try makeApp(support, flags: flags).timeLeftStyle, .inline)
        XCTAssertNil(first.failure)
    }

    /// The tab bar opens on الأذكار the first time and on the last tab used afterwards; an unknown value reads as
    /// الأذكار.
    @MainActor
    func testTheLastTabIsKeptForTheNextLaunch() throws {
        let support = try NativeTestSupport()
        let flags = flags()
        let first = try makeApp(support, flags: flags)
        XCTAssertEqual(first.rootTab, .adhkar)
        first.rootTab = .qibla
        XCTAssertEqual(flags.string(forKey: AppModel.rootTabKey), "qibla")
        XCTAssertEqual(try makeApp(support, flags: flags).rootTab, .qibla)
        flags.set("tasbih", forKey: AppModel.rootTabKey)
        XCTAssertEqual(try makeApp(support, flags: flags).rootTab, .adhkar)
    }

    // MARK: The period of the time of day

    /// An instant of 14 October 2026, `NativeTestSupport`'s day, or a day after it, in Riyadh, where Asr is near 15:00.
    private func riyadh(day: Int = 14, _ hour: Int, _ minute: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        return calendar.date(from: DateComponents(year: 2026, month: 10, day: day, hour: hour, minute: minute))!
    }

    private func riyadhSupport() throws -> NativeTestSupport {
        let support = try NativeTestSupport()
        try support.database.location.save(LocationProfile(latitude: 24.71, longitude: 46.68, zoneId: "Asia/Riyadh",
                                                           source: .manual, updatedAt: nil))
        return support
    }

    /// The app opens on the morning until the day's Asr adhan and on the evening from it, whatever is complete.
    @MainActor
    func testTheAppOpensOnThePeriodOfTheTimeOfDay() throws {
        let support = try riyadhSupport()
        let app = try makeApp(support, openedAt: riyadh(9))
        XCTAssertEqual(app.selection, .morning)
        let asr = try XCTUnwrap(app.prayer.schedule(on: support.today)?.asr)
        XCTAssertEqual(try makeApp(support, openedAt: asr.addingTimeInterval(-1)).selection, .morning)
        XCTAssertEqual(try makeApp(support, openedAt: asr).selection, .evening)
        XCTAssertEqual(try makeApp(support, openedAt: riyadh(23, 59)).selection, .evening)
        XCTAssertEqual(try makeApp(support, openedAt: riyadh(day: 15, 0, 1)).selection, .morning)

        XCTAssertTrue(app.adhkar.setManualCompletion(.morning, completed: true))
        XCTAssertEqual(try makeApp(support, openedAt: riyadh(9)).selection, .morning, "the evening has not started")
        XCTAssertEqual(try makeApp(support, openedAt: riyadh(17)).selection, .evening)
    }

    /// Without a location the evening starts at 15:00 on the device.
    @MainActor
    func testWithoutALocationTheEveningStartsAtThree() throws {
        let app = try makeApp(NativeTestSupport())
        let day = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_792_000_000))
        let three = try XCTUnwrap(Calendar.current.date(bySettingHour: 15, minute: 0, second: 0, of: day))
        XCTAssertEqual(app.prayer.adhkarPeriod(at: three.addingTimeInterval(-1)), .morning)
        XCTAssertEqual(app.prayer.adhkarPeriod(at: three), .evening)
    }

    /// Left on the finished morning and opened again after Asr, the app shows the evening. A deck chosen by hand stays
    /// while it is being read, and a finished one gives way to the period's own.
    @MainActor
    func testComingBackTurnsToThePeriodOfTheTimeOfDay() throws {
        let app = try makeApp(riyadhSupport(), openedAt: riyadh(6))
        XCTAssertTrue(app.adhkar.setManualCompletion(.morning, completed: true))
        app.didEnterBackground()
        app.turnToCurrentPeriod(now: riyadh(9))
        XCTAssertEqual(app.selection, .morning, "the evening has not started")
        app.didEnterBackground()
        app.turnToCurrentPeriod(now: riyadh(17))
        XCTAssertEqual(app.selection, .evening)

        // The finished morning, looked at again in the evening.
        app.selection = .morning
        app.turnToCurrentPeriod(now: riyadh(17, 5))
        XCTAssertEqual(app.selection, .morning, "the app was not left")
        app.didEnterBackground()
        app.turnToCurrentPeriod(now: riyadh(17, 10))
        XCTAssertEqual(app.selection, .evening)

        // A late morning, still being read.
        XCTAssertTrue(app.adhkar.setManualCompletion(.morning, completed: false))
        app.selection = .morning
        app.didEnterBackground()
        app.turnToCurrentPeriod(now: riyadh(17, 20))
        XCTAssertEqual(app.selection, .morning)

        // The next day starts on its morning.
        app.selection = .evening
        app.didEnterBackground()
        app.turnToCurrentPeriod(now: riyadh(day: 15, 6))
        XCTAssertEqual(app.selection, .morning)
    }

    /// The place a route opened, and أخرى, stay when the app comes back in another period.
    @MainActor
    func testComingBackKeepsARouteAndOther() throws {
        let app = try makeApp(riyadhSupport(), openedAt: riyadh(6))
        XCTAssertTrue(app.adhkar.setManualCompletion(.morning, completed: true))
        app.didEnterBackground()
        app.open(.morning)
        app.turnToCurrentPeriod(now: riyadh(17))
        XCTAssertEqual(app.selection, .morning, "the route's deck")

        app.open(.ruqyah)
        app.didEnterBackground()
        app.turnToCurrentPeriod(now: riyadh(day: 15, 6))
        XCTAssertEqual(app.selection, .ruqyah)
    }

    /// Opened after Asr at أوقات الصلاة, by a widget or an adhan's notification, the unfinished morning behind it gives
    /// way to the evening. A morning chosen by hand after that stays.
    @MainActor
    func testARouteToPrayerTimesDoesNotHoldTheUnfinishedMorning() throws {
        let adhan = ReminderPayload(ruleId: "prayer_asr", requestId: "prayer.asr.2026-10-14")
        for open in [{ $0.open(.prayers) }, { $0.open(adhan) }] as [@MainActor (AppModel) -> Void] {
            let app = try makeApp(riyadhSupport(), openedAt: riyadh(6))
            XCTAssertFalse(app.adhkar.isComplete(.morning))
            app.didEnterBackground()
            open(app)
            app.turnToCurrentPeriod(now: riyadh(17))
            XCTAssertEqual(app.rootTab, .prayer, "the route's tab stays")
            XCTAssertEqual(app.selection, .evening)

            app.selection = .morning
            app.didEnterBackground()
            open(app)
            app.turnToCurrentPeriod(now: riyadh(17, 10))
            XCTAssertEqual(app.selection, .morning, "chosen in the evening")
        }
    }

    /// Asr came while the app was open on another tab: الأذكار opens on the evening. On الأذكار itself the deck stays.
    @MainActor
    func testChoosingTheAdhkarTabTurnsToThePeriodOfTheTimeOfDay() throws {
        let app = try makeApp(riyadhSupport(), openedAt: riyadh(6))
        app.chooseRootTab(.adhkar, now: riyadh(17))
        XCTAssertEqual(app.selection, .morning, "the tab was already open")
        app.chooseRootTab(.prayer, now: riyadh(17))
        XCTAssertEqual(app.rootTab, .prayer)
        app.chooseRootTab(.adhkar, now: riyadh(17, 1))
        XCTAssertEqual(app.rootTab, .adhkar)
        XCTAssertEqual(app.selection, .evening)

        // A morning chosen by hand in the evening stays across tabs.
        app.selection = .morning
        app.chooseRootTab(.qibla, now: riyadh(17, 2))
        app.chooseRootTab(.adhkar, now: riyadh(17, 3))
        XCTAssertEqual(app.selection, .morning)

        // أخرى stays too.
        app.selection = .sleep
        app.chooseRootTab(.prayer, now: riyadh(23))
        app.chooseRootTab(.adhkar, now: riyadh(day: 15, 6))
        XCTAssertEqual(app.selection, .sleep)
    }

    // MARK: Routes

    /// A deck's route opens it in الأذكار; `prayers` opens أوقات الصلاة in its tab.
    @MainActor
    func testEachRouteOpensItsPlace() throws {
        let app = try makeApp(NativeTestSupport())
        app.rootTab = .qibla
        app.tab = .other
        app.otherSection = .tasbih
        let opened: [(AppRoute, RootTab, HomeTab?, DeckID?)] = [
            (.morning, .adhkar, .morning, .morning), (.prayers, .prayer, nil, nil),
            (.evening, .adhkar, .evening, .evening), (.ruqyah, .adhkar, .other, .ruqyah),
        ]
        for (index, (route, rootTab, tab, deck)) in opened.enumerated() {
            app.open(route)
            XCTAssertEqual(app.rootTab, rootTab, "\(route)")
            if let tab { XCTAssertEqual(app.tab, tab, "\(route)") }
            if let deck { XCTAssertEqual(app.selection, deck, "\(route)") }
            XCTAssertEqual(app.routesOpened, index + 1, "each route asks the home screen to close its sheets")
        }
        XCTAssertEqual(app.otherSection, .ruqyah)
        XCTAssertNil(app.failure)
    }

    @MainActor
    func testURLsOpenTheirRoutesAndOthersChangeNothing() throws {
        let app = try makeApp(NativeTestSupport())
        XCTAssertTrue(app.open(url: URL(string: "athkar://ruqyah")!))
        XCTAssertEqual(app.selection, .ruqyah)
        XCTAssertTrue(app.open(url: URL(string: "athkar://prayers")!))
        XCTAssertEqual(app.rootTab, .prayer)
        XCTAssertFalse(app.open(url: URL(string: "athkar://suwar")!))
        XCTAssertFalse(app.open(url: URL(string: "https://example.com/morning")!))
        XCTAssertEqual(app.rootTab, .prayer)
        XCTAssertEqual(app.routesOpened, 2)
        XCTAssertNil(app.pendingTransferFile)
    }

    /// An adhkar reminder opens its deck through the router; a prayer reminder opens the المواقيت tab.
    @MainActor
    func testRemindersOpenTheirDeckOrPrayerTimes() throws {
        let app = try makeApp(NativeTestSupport())
        app.open(ReminderPayload(ruleId: "adhkar_evening", requestId: "adhkar.evening.2026-10-14"))
        XCTAssertEqual(app.selection, .evening)
        app.open(ReminderPayload(ruleId: "prayer_fajr", requestId: "prayer.fajr.2026-10-14"))
        XCTAssertEqual(app.rootTab, .prayer)
        app.open(ReminderPayload(ruleId: "adhkar_morning", requestId: "adhkar.morning.2026-10-14"))
        XCTAssertEqual(app.rootTab, .adhkar)
        XCTAssertEqual(app.selection, .morning)
        XCTAssertEqual(app.routesOpened, 3)
    }

    /// A reminder planned with «الأذان كاملًا» plays the whole adhan when shown on screen or tapped, while that is still
    /// the choice; once it plays, another tap does not start it again, and «إيقاف» stops it. Any other reminder, or
    /// another choice, plays nothing.
    @MainActor
    func testAnAdhanReminderPlaysTheWholeAdhanWhileThatIsTheChoice() throws {
        let audio = RecordingAdhanAudio()
        let app = try makeApp(NativeTestSupport(), adhan: audio)
        let adhan = ReminderPayload(ruleId: "prayer_isha", requestId: "prayer.isha.2026-10-14", playsAdhan: true)
        XCTAssertFalse(app.playAdhan(for: adhan), "«الافتراضي» since it was planned")
        XCTAssertTrue(app.prayer.setAdhanSound(.takbeer))
        XCTAssertFalse(app.playAdhan(for: adhan))
        XCTAssertEqual(audio.offsets, [])

        XCTAssertTrue(app.prayer.setAdhanSound(.full))
        XCTAssertFalse(app.playAdhan(for: ReminderPayload(ruleId: "prayer_isha", requestId: "prayer.isha.2026-10-14")))
        // Shown on screen: from the beginning, instead of the notification's takbeer.
        XCTAssertTrue(app.playAdhan(for: adhan))
        XCTAssertTrue(app.adhan.isPlaying)
        let delivered = Date(timeIntervalSince1970: 1_760_450_000)
        app.open(adhan, deliveredAt: delivered, openedAt: delivered.addingTimeInterval(5))
        XCTAssertEqual(app.rootTab, .prayer)
        XCTAssertEqual(audio.offsets, [0], "a tap while it plays does not start it again")
        app.adhan.stop()
        XCTAssertFalse(app.adhan.isPlaying)
        XCTAssertEqual(audio.stops, 1)

        // Ending by itself, or iOS stopping it, takes «إيقاف» away too.
        XCTAssertTrue(app.playAdhan(for: adhan))
        audio.end()
        XCTAssertFalse(app.adhan.isPlaying)
        XCTAssertEqual(audio.stops, 1)
    }

    /// A tapped reminder carries on from where the notification's takbeer has reached, starts from the beginning after
    /// the takbeer, and only opens المواقيت once it is more than ten minutes old.
    @MainActor
    func testATappedAdhanStartsWhereTheTakbeerIsAndNotWhenStale() throws {
        let audio = RecordingAdhanAudio()
        let app = try makeApp(NativeTestSupport(), adhan: audio)
        XCTAssertTrue(app.prayer.setAdhanSound(.full))
        let adhan = ReminderPayload(ruleId: "prayer_isha", requestId: "prayer.isha.2026-10-14", playsAdhan: true)
        let delivered = Date(timeIntervalSince1970: 1_760_450_000)
        for (seconds, offset) in [(12.0, 12.0), (27.0, 0.0), (600.0, 0.0)] {
            app.open(adhan, deliveredAt: delivered, openedAt: delivered.addingTimeInterval(seconds))
            XCTAssertTrue(app.adhan.isPlaying, "\(seconds)")
            XCTAssertEqual(audio.offsets.last, offset, "\(seconds)")
            app.adhan.stop()
        }
        app.open(adhan, deliveredAt: delivered, openedAt: delivered.addingTimeInterval(601))
        XCTAssertFalse(app.adhan.isPlaying)
        app.open(adhan)
        XCTAssertFalse(app.adhan.isPlaying, "a tap without its delivery date is not placed")
        XCTAssertEqual(audio.offsets.count, 3)
        XCTAssertEqual(app.rootTab, .prayer)
    }

    /// The tap that cold-launches the app waits for the app to attach, then plays the whole adhan; one shown while the
    /// app is on screen plays it and silences the notification.
    @MainActor
    func testAColdLaunchTapPlaysTheAdhanOnceTheAppAttaches() throws {
        let audio = RecordingAdhanAudio()
        let app = try makeApp(NativeTestSupport(), adhan: audio)
        XCTAssertTrue(app.prayer.setAdhanSound(.full))
        let adhan = ReminderPayload(ruleId: "prayer_isha", requestId: "prayer.isha.2026-10-14", playsAdhan: true)
        let taps = ReminderTaps()
        taps.open(adhan, deliveredAt: Date().addingTimeInterval(-60))
        XCTAssertFalse(app.adhan.isPlaying)
        var shown: [ReminderPayload] = []
        taps.attach(onShown: { payload, _ in shown.append(payload) },
                    onOpen: { payload, date in app.open(payload, deliveredAt: date) },
                    onAdhan: { payload in app.playAdhan(for: payload) })
        XCTAssertTrue(app.adhan.isPlaying)
        XCTAssertEqual(audio.offsets, [0])
        XCTAssertEqual(app.rootTab, .prayer)
        XCTAssertEqual(shown, [], "nothing was attached to mark it shown when it arrived")

        app.adhan.stop()
        XCTAssertTrue(taps.present(adhan, deliveredAt: Date()))
        XCTAssertEqual(shown, [adhan])
        XCTAssertTrue(app.adhan.isPlaying)
        let other = ReminderPayload(ruleId: "prayer_isha", requestId: "prayer.isha.2026-10-15")
        XCTAssertFalse(taps.present(other, deliveredAt: Date()))
    }

    /// The setting is stored, so the next launch plans with it.
    @MainActor
    func testTheAdhanSoundIsKeptForTheNextLaunch() throws {
        let support = try NativeTestSupport()
        XCTAssertEqual(try makeApp(support).prayer.adhanSound, .system)
        XCTAssertTrue(try makeApp(support).prayer.setAdhanSound(.full))
        XCTAssertEqual(try makeApp(support).prayer.adhanSound, .full)
        XCTAssertEqual(try support.database.settings.value(for: .adhanSound), .full)
    }

    /// «رمضان» has its tab from 1 Sha'ban to the end of Shawwal (Umm al-Qura: Sha'ban 1448 from 2027-01-09, Shawwal
    /// to 2027-04-07), and is in المزيد otherwise; a kept رمضان tab shows الأذكار out of season.
    @MainActor
    func testRamadanHasItsTabInSeasonAndARowInMoreOtherwise() throws {
        let app = try makeApp(NativeTestSupport())
        func noon(_ date: String) -> Date { ISO8601DateFormatter().date(from: date + "T12:00:00Z")! }
        let season: [(String, Bool)] = [("2026-12-25", false), ("2027-01-20", true), ("2027-02-20", true),
                                        ("2027-03-20", true), ("2027-04-20", false)]
        for (date, shown) in season {
            XCTAssertEqual(app.showsRamadanTab(at: noon(date)), shown, date)
        }
        app.showRamadan(at: noon("2027-02-20"))
        XCTAssertEqual(app.rootTab, .ramadan)
        app.moreSection = nil
        app.showRamadan(at: noon("2026-12-25"))
        XCTAssertEqual(app.rootTab, .more)
        XCTAssertEqual(app.moreSection, .ramadan)

        app.rootTab = .ramadan
        XCTAssertEqual(app.shownRootTab, app.showsRamadanTab() ? .ramadan : .adhkar)
        app.open(ReminderPayload(ruleId: "ramadan_iftar", requestId: "ramadan.iftar.2027-02-10"))
        XCTAssertEqual(app.rootTab, app.showsRamadanTab() ? .ramadan : .more)
        XCTAssertEqual(app.routesOpened, 1)
    }

    /// أوقات الصلاة opens its tab and «التقويم» its row in المزيد, from wherever they are asked for (أخرى has neither);
    /// a deck opens in الأذكار.
    @MainActor
    func testTheTabHelpersOpenInTheRightTab() throws {
        let app = try makeApp(NativeTestSupport())
        app.rootTab = .more
        app.moreSection = .occasions
        app.showCalendar()
        XCTAssertEqual(app.rootTab, .more)
        XCTAssertEqual(app.moreSection, .calendar)
        app.showPrayerTimes()
        XCTAssertEqual(app.rootTab, .prayer)

        app.tab = .other
        app.rootTab = .adhkar
        app.showCalendar()
        XCTAssertEqual(app.rootTab, .more)
        XCTAssertEqual(app.moreSection, .calendar)
        app.tab = .morning
        app.rootTab = .adhkar
        app.showPrayerTimes()
        XCTAssertEqual(app.rootTab, .prayer, "the home screen's prayer row opens the المواقيت tab")
        app.showDeck(.sleep)
        XCTAssertEqual(app.rootTab, .adhkar)
        XCTAssertEqual(app.selection, .sleep)
    }

    /// A backup file opened from another tab brings الأذكار forward, where its import sheet shows.
    @MainActor
    func testAnOpenedFileShowsInTheAdhkarTab() throws {
        let app = try makeApp(NativeTestSupport())
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("athkar-\(UUID().uuidString).json")
        try Data("{}".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        app.rootTab = .qibla
        XCTAssertTrue(app.open(url: file))
        XCTAssertEqual(app.rootTab, .adhkar)
        XCTAssertNotNil(app.pendingTransferFile)
    }

    /// A quick action that arrives before the router waits for it; later ones open at once; unknown types do nothing.
    @MainActor
    func testQuickActionsWaitForTheRouter() {
        let inbox = QuickActions()
        var opened: [AppRoute] = []
        func item(_ type: String) -> UIApplicationShortcutItem {
            UIApplicationShortcutItem(type: type, localizedTitle: type)
        }
        XCTAssertTrue(inbox.perform(item(AppRoute.prayers.shortcutType)))
        XCTAssertEqual(opened, [])
        inbox.attach { opened.append($0) }
        XCTAssertEqual(opened, [.prayers])
        XCTAssertTrue(inbox.perform(item(AppRoute.morning.shortcutType)))
        XCTAssertFalse(inbox.perform(item("athkar.route.unknown")))
        XCTAssertEqual(opened, [.prayers, .morning])
    }

    /// Every shortcut item in Info.plist names a route, in the routes' order.
    func testInfoPlistDeclaresTheSchemeAndTheQuickActions() throws {
        let info = try XCTUnwrap(Bundle.main.infoDictionary)
        let items = try XCTUnwrap(info["UIApplicationShortcutItems"] as? [[String: Any]])
        XCTAssertEqual(items.compactMap { $0["UIApplicationShortcutItemType"] as? String },
                       AppRoute.allCases.map(\.shortcutType))
        let types = try XCTUnwrap(info["CFBundleURLTypes"] as? [[String: Any]])
        XCTAssertEqual(types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }, [AppRoute.scheme])
    }

    // MARK: «حذف كل البيانات»

    /// After a restore, a recorded prayer and a planned week of reminders, «حذف كل البيانات» leaves no user row, no
    /// pending request or banner of the app's, no diagnostics time, no times for the lock-screen widget, every section
    /// on its defaults, the import offer back and the أخرى list a list again. The installed content versions stay.
    @MainActor
    func testDeleteAllLeavesNoRowsAndNothingPending() async throws {
        let riyadh = TimeZone(identifier: "Asia/Riyadh")!
        let support = try NativeTestSupport()
        let file = try Data(contentsOf: Self.repo.appendingPathComponent("spec/backup/examples/native.athkarbackup"))
        try BackupImporter(database: support.database, content: support.content.packs)
            .importFile(BackupFile.decode(file))
        try support.database.location.save(LocationProfile(latitude: 24.71, longitude: 46.68, zoneId: "Asia/Riyadh",
                                                           source: .manual, updatedAt: nil))
        try support.database.reminders.save(.prayer(.isha, offsetMinutes: 0, enabled: true,
                                                    updatedAt: Date(timeIntervalSince1970: 0)))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = riyadh
        let midnight = calendar.startOfDay(for: AppModel.now())
        let center = RecordingReminderCenter()
        let diagnostics = MemoryDiagnosticsStore()
        let widget = RecordingPrayerWidget()
        let flags = flags()
        let app = try makeApp(support, center: center, diagnostics: diagnostics, widget: widget,
                              clock: { midnight.addingTimeInterval(30 * 60) }, flags: flags)
        XCTAssertNotNil(widget.published.last ?? nil, "the widget has the location's times")
        XCTAssertFalse(app.offersWebImport, "a launch with user data closes the offer")
        await app.reminders.replanAndWait()
        XCTAssertFalse(center.pendingIDs.isEmpty)
        // Today in Riyadh, read before the deletion: deleting the location moves the calendar to the device's zone,
        // where the date differs between 21:00 and 24:00 UTC.
        let today = app.calendar.today
        center.delivered = [DeliveredReminder(id: "prayer.isha.\(today)", ruleId: "prayer_isha", date: Date())]
        app.tab = .other
        app.otherSection = .tasbih
        app.otherLayout = .grid
        app.timeLeftStyle = .bubble
        app.rootTab = .more
        app.moreSection = .occasions

        let deleted = await app.deleteAllData()
        XCTAssertTrue(deleted)
        for table in AppDatabase.userTables {
            let count = try await support.database.writer.read {
                try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM \(table)")
            }
            XCTAssertEqual(count, 0, table)
        }
        XCTAssertFalse(try support.database.contentInstalls.installs().isEmpty, "content_installs stays")
        XCTAssertTrue(center.pendingIDs.isEmpty, "nothing pending")
        XCTAssertTrue(center.removedDelivered.contains("prayer.isha.\(today)"), "banners removed")
        XCTAssertNil(diagnostics.lastReplanAt)
        XCTAssertNil(diagnostics.lastBackgroundRefreshAt)
        XCTAssertTrue(app.reminders.rules.isEmpty)
        XCTAssertNil(app.prayer.location)
        XCTAssertEqual(widget.published.last, .some(nil), "the widget's times are deleted")
        XCTAssertTrue(try support.database.prayerRecords.records(on: today).isEmpty)
        XCTAssertEqual(app.settings.theme, .system)
        XCTAssertNotEqual(app.tab, .other, "back on the time of day's deck")
        XCTAssertNil(app.otherSection)
        XCTAssertEqual(app.rootTab, .adhkar)
        XCTAssertNil(app.moreSection)
        XCTAssertNil(flags.string(forKey: AppModel.rootTabKey))
        XCTAssertTrue(app.offersWebImport)
        XCTAssertEqual(app.otherLayout, .list)
        XCTAssertNil(flags.string(forKey: AppModel.otherLayoutKey))
        XCTAssertEqual(app.timeLeftStyle, .inline)
        XCTAssertNil(flags.string(forKey: AppModel.timeLeftStyleKey))
        XCTAssertNil(app.failure)

        // A replan afterwards still plans nothing.
        await app.reminders.replanAndWait()
        XCTAssertTrue(center.pendingIDs.isEmpty)
    }
}

/// Plays nothing: records where each start begins and counts the stops, and ends the adhan when a test says.
@MainActor
final class RecordingAdhanAudio: AdhanAudio {
    private(set) var offsets: [TimeInterval] = []
    private(set) var stops = 0
    private var onEnd: (@MainActor () -> Void)?

    func start(at offset: TimeInterval, onEnd: @escaping @MainActor () -> Void) -> Bool {
        offsets.append(offset)
        self.onEnd = onEnd
        return true
    }

    func stop() {
        stops += 1
        onEnd = nil
    }

    /// The adhan reaches its end.
    func end() {
        let onEnd = onEnd
        self.onEnd = nil
        onEnd?()
    }
}
