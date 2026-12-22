import AthkarCore
import Foundation
import UserNotifications
import XCTest
@testable import Athkar

/// The prayer reminders and the background refresh on the actual `AppModel`: a prayer reminder fires as scheduled
/// whatever the database's prayer records say, and a refresh replans against what the centre holds.
final class ReminderActionTests: XCTestCase {
    private let riyadh = TimeZone(identifier: "Asia/Riyadh")!

    /// A Riyadh location, Isha's reminder on, and the reminders' clock at 00:30 of today there, so every prayer of
    /// today is still ahead whatever the time the test runs.
    @MainActor
    private func makeApp(center: RecordingReminderCenter) throws -> (AppModel, today: String, database: AppDatabase) {
        let support = try NativeTestSupport()
        try support.database.location.save(LocationProfile(latitude: 24.71, longitude: 46.68, zoneId: "Asia/Riyadh",
                                                           source: .manual, updatedAt: nil))
        try support.database.reminders.save(.prayer(.isha, offsetMinutes: 0, enabled: true,
                                                    updatedAt: Date(timeIntervalSince1970: 0)))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = riyadh
        let midnight = calendar.startOfDay(for: AppModel.now())
        let app = try support.makeAppModel(notifications: center,
                                           reminderClock: { midnight.addingTimeInterval(30 * 60) })
        XCTAssertEqual(app.prayer.zone, riyadh)
        return (app, app.calendar.today, support.database)
    }

    /// A prayer recorded by an earlier version stays in the database and its reminder stays planned: nothing takes
    /// today's Isha off the plan or its banner down.
    @MainActor
    func testARecordedPrayerKeepsItsReminder() async throws {
        let center = RecordingReminderCenter()
        let (app, today, database) = try makeApp(center: center)
        let context = PrayerCommandContext(now: AppModel.now(), zone: riyadh, scheduledAt: nil, profileVersion: "-")
        _ = try database.prayerRecords.apply(.record(noon: nil), to: PrayerOccurrence(date: today, prayer: .isha),
                                             context: context)
        await app.reminders.replanAndWait()
        XCTAssertTrue(center.pendingIDs.contains("prayer.isha.\(today)"))
        XCTAssertEqual(app.reminders.diagnostics.planned, ReminderPlanner.horizonDays)
        XCTAssertFalse(center.removedDelivered.contains("prayer.isha.\(today)"))
        XCTAssertNil(app.failure)
    }

    /// A background refresh asks for the next one after Riyadh's next midnight, then replans and records its run.
    @MainActor
    func testBackgroundRefreshReplansAndAsksForTheNext() async throws {
        let center = RecordingReminderCenter()
        let (app, _, _) = try makeApp(center: center)
        let scheduler = RecordingRefreshScheduler()
        app.reminders.refreshScheduler = scheduler
        await app.reminders.replanAndWait()
        let reads = center.pendingReads

        await app.reminders.runBackgroundRefresh()
        XCTAssertNil(app.reminders.replanTask)
        XCTAssertGreaterThan(center.pendingReads, reads)
        XCTAssertEqual(center.pendingIDs.count, ReminderPlanner.horizonDays)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = riyadh
        let next = try XCTUnwrap(calendar.date(byAdding: .day, value: 1,
                                               to: calendar.startOfDay(for: AppModel.now())))
        XCTAssertEqual(scheduler.requests, [next.addingTimeInterval(300)])
        XCTAssertNotNil(app.reminders.diagnostics.lastBackgroundRefreshAt)
    }

    /// A prayer reminder carries no action: «سجّل الصلاة» is gone with the prayer log, so its category is empty, as
    /// an adhkar reminder's is.
    @MainActor
    func testPrayerRemindersCarryNoAction() throws {
        let prayer = PlannedNotification(id: "prayer.isha.2100-01-01", target: .prayer(.isha),
                                         localDate: "2100-01-01", fireAt: Date(timeIntervalSince1970: 4_102_500_000),
                                         offsetMinutes: 0, isCatchUp: false)
        XCTAssertEqual(ReminderModel.content(prayer, ruleId: "prayer_isha").categoryIdentifier, "")
        let adhkar = PlannedNotification(id: "adhkar.morning.2100-01-01", target: .adhkar(.morning),
                                         localDate: "2100-01-01", fireAt: Date(timeIntervalSince1970: 4_102_500_000),
                                         offsetMinutes: 60, isCatchUp: false)
        XCTAssertEqual(ReminderModel.content(adhkar, ruleId: "adhkar_morning").categoryIdentifier, "")
    }

    /// «إعادة التذكير» on the morning reminder: its follow-ups today and tomorrow are notifications; with «منبّه»
    /// allowed they ring as alarms and leave the notifications, the first reminder staying one; completing the morning
    /// removes today's.
    @MainActor
    func testFollowUpsAreNotificationsOrAlarms() async throws {
        let center = RecordingReminderCenter()
        let (app, today, database) = try makeApp(center: center)
        try database.reminders.save(.adhkar(.morning, enabled: true, updatedAt: Date(timeIntervalSince1970: 0)))
        app.reminders.reload()
        XCTAssertTrue(app.prayer.setAdhkarFollowUps(AdhkarFollowUps(count: 2, interval: 30)))
        await app.reminders.replanAndWait()
        let tomorrow = try XCTUnwrap(LocalDate.adding(1, to: today))
        let followUps: Set = ["adhkar.morning.\(today).1", "adhkar.morning.\(today).2",
                              "adhkar.morning.\(tomorrow).1", "adhkar.morning.\(tomorrow).2"]
        XCTAssertTrue(followUps.isSubset(of: center.pendingIDs))
        XCTAssertTrue(center.pendingIDs.contains("adhkar.morning.\(today)"))

        let alarms = RecordingAlarmScheduler(state: .denied)
        app.reminders.alarms = alarms
        XCTAssertEqual(app.reminders.alarmAuthorization, .denied)
        XCTAssertTrue(app.prayer.setAdhkarFollowUps(AdhkarFollowUps(count: 2, interval: 30, alarm: true)))
        await app.reminders.replanAndWait()
        // Not allowed: they stay notifications, and AlarmKit is not asked.
        XCTAssertTrue(followUps.isSubset(of: center.pendingIDs))
        XCTAssertTrue(alarms.synced.isEmpty)

        alarms.state = .allowed
        await app.reminders.replanAndWait()
        XCTAssertEqual(Set(try XCTUnwrap(alarms.synced.last).map(\.id)), followUps)
        XCTAssertTrue(followUps.isDisjoint(with: center.pendingIDs))
        XCTAssertTrue(center.pendingIDs.contains("adhkar.morning.\(today)"))
        XCTAssertNil(app.failure)
    }

    /// «منبّه» in «تنبيهات الصلاة»: the week's Isha reminders stay notifications until AlarmKit is allowed, then ring
    /// as alarms in the same sync as the follow-ups' (a second sync would cancel the first's), with «صوت الأذان»;
    /// turned off, they are notifications again and the sync holds the follow-ups alone.
    @MainActor
    func testPrayerRemindersRingAsAlarmsWithTheFollowUps() async throws {
        let center = RecordingReminderCenter()
        let (app, today, database) = try makeApp(center: center)
        try database.reminders.save(.adhkar(.morning, enabled: true, updatedAt: Date(timeIntervalSince1970: 0)))
        app.reminders.reload()
        XCTAssertTrue(app.prayer.setAdhkarFollowUps(AdhkarFollowUps(count: 1, interval: 30, alarm: true)))
        XCTAssertTrue(app.prayer.setAdhanSound(.takbeer))
        let alarms = RecordingAlarmScheduler(state: .denied)
        app.reminders.alarms = alarms
        XCTAssertTrue(app.prayer.setPrayerAlarm(true))
        await app.reminders.replanAndWait()
        let isha = Set(center.pendingIDs.filter { $0.hasPrefix("prayer.isha.") })
        XCTAssertEqual(isha.count, ReminderPlanner.horizonDays)
        XCTAssertTrue(isha.contains("prayer.isha.\(today)"))
        // Not allowed: they stay notifications, and AlarmKit is not asked.
        XCTAssertTrue(alarms.synced.isEmpty)

        alarms.state = .allowed
        await app.reminders.replanAndWait()
        let tomorrow = try XCTUnwrap(LocalDate.adding(1, to: today))
        let followUps: Set = ["adhkar.morning.\(today).1", "adhkar.morning.\(tomorrow).1"]
        XCTAssertEqual(alarms.synced.count, 1)
        XCTAssertEqual(Set(try XCTUnwrap(alarms.synced.last).map(\.id)), isha.union(followUps))
        XCTAssertEqual(alarms.sounds.last, .takbeer)
        XCTAssertTrue(isha.isDisjoint(with: center.pendingIDs))
        XCTAssertTrue(center.pendingIDs.contains("adhkar.morning.\(today)"))

        XCTAssertTrue(app.prayer.setPrayerAlarm(false))
        await app.reminders.replanAndWait()
        XCTAssertEqual(Set(try XCTUnwrap(alarms.synced.last).map(\.id)), followUps)
        XCTAssertTrue(isha.isSubset(of: center.pendingIDs))
        XCTAssertNil(app.failure)
    }

    /// A prayer's reminder set before its adhan: with «الافتراضي» it is the only one; with «التكبير» a second one
    /// comes at the adhan and sounds the takbeer, the one before keeping the device's sound. The one at the adhan
    /// stays when the one before has already fired today, and with «منبّه» allowed both ring as alarms.
    @MainActor
    func testAReminderBeforeTheAdhanBringsOneAtTheAdhan() async throws {
        let center = RecordingReminderCenter()
        let (app, today, database) = try makeApp(center: center)
        await app.reminders.setPrayer(.isha, enabled: true, offsetMinutes: -5)
        await app.reminders.replanAndWait()
        let first = "prayer.isha.\(today)"
        let atAdhan = first + ReminderPlanner.adhanSuffix
        XCTAssertTrue(center.pendingIDs.contains(first))
        XCTAssertFalse(center.pendingIDs.contains(atAdhan), "«الافتراضي»: one reminder")

        XCTAssertTrue(app.prayer.setAdhanSound(.takbeer))
        await app.reminders.replanAndWait()
        let before = try XCTUnwrap(center.requests[first]).item
        let adhan = try XCTUnwrap(center.requests[atAdhan]).item
        XCTAssertEqual(adhan.target, .prayer(.isha))
        XCTAssertEqual(adhan.offsetMinutes, 0)
        XCTAssertFalse(adhan.isCatchUp)
        XCTAssertEqual(adhan.fireAt.timeIntervalSince(before.fireAt), 5 * 60)
        XCTAssertEqual(AdhanSound.takbeer.notificationSound(for: adhan), .takbeer)
        XCTAssertEqual(AdhanSound.takbeer.notificationSound(for: before), .standard)
        let adhanIDs = center.pendingIDs.filter { $0.hasSuffix(ReminderPlanner.adhanSuffix) }
        XCTAssertEqual(adhanIDs.count, ReminderPlanner.horizonDays)

        // The reminder before the adhan fired today: today's waits for tomorrow, the one at the adhan stays.
        try database.reminders.setLastShown(today, ruleId: ReminderRule.prayerId(.isha))
        await app.reminders.replanAndWait()
        XCTAssertFalse(center.pendingIDs.contains(first))
        XCTAssertTrue(center.pendingIDs.contains(atAdhan))

        let alarms = RecordingAlarmScheduler(state: .allowed)
        app.reminders.alarms = alarms
        XCTAssertTrue(app.prayer.setPrayerAlarm(true))
        await app.reminders.replanAndWait()
        let rung = Set(try XCTUnwrap(alarms.synced.last).map(\.id))
        XCTAssertTrue(rung.contains(atAdhan))
        XCTAssertTrue(adhanIDs.isSubset(of: rung))
        XCTAssertTrue(rung.isDisjoint(with: center.pendingIDs))
        XCTAssertNil(app.failure)
    }

    /// Which planned reminders ring: a follow-up with its «منبّه», a prayer's reminder with its own, never a catch-up
    /// or another kind.
    func testWhatRingsAsAnAlarm() {
        let at = Date(timeIntervalSince1970: 4_102_500_000)
        let prayer = PlannedNotification(id: "prayer.isha.2100-01-01", target: .prayer(.isha), localDate: "2100-01-01",
                                         fireAt: at, offsetMinutes: -10, isCatchUp: false)
        let catchUp = PlannedNotification(id: "prayer.isha.2100-01-01", target: .prayer(.isha), localDate: "2100-01-01",
                                          fireAt: at, offsetMinutes: 0, isCatchUp: true)
        let followUp = PlannedNotification(id: "adhkar.morning.2100-01-01.1", target: .adhkar(.morning),
                                           localDate: "2100-01-01", fireAt: at, offsetMinutes: 90, isCatchUp: false,
                                           followUp: 1)
        let first = PlannedNotification(id: "adhkar.morning.2100-01-01", target: .adhkar(.morning),
                                        localDate: "2100-01-01", fireAt: at, offsetMinutes: 60, isCatchUp: false)
        let exit = PlannedNotification(id: "exit.midnight.2100-01-01", target: .exit(.midnight),
                                       localDate: "2100-01-01", fireAt: at, offsetMinutes: -30, isCatchUp: false)
        let off = AdhkarFollowUps(count: 1, interval: 30, alarm: false)
        let on = AdhkarFollowUps(count: 1, interval: 30, alarm: true)
        XCTAssertTrue(ReminderModel.ringsAsAlarm(prayer, followUps: off, prayerAlarm: true))
        XCTAssertFalse(ReminderModel.ringsAsAlarm(prayer, followUps: on, prayerAlarm: false))
        XCTAssertFalse(ReminderModel.ringsAsAlarm(catchUp, followUps: off, prayerAlarm: true))
        XCTAssertTrue(ReminderModel.ringsAsAlarm(followUp, followUps: on, prayerAlarm: false))
        XCTAssertFalse(ReminderModel.ringsAsAlarm(followUp, followUps: off, prayerAlarm: true))
        XCTAssertFalse(ReminderModel.ringsAsAlarm(first, followUps: on, prayerAlarm: true))
        XCTAssertFalse(ReminderModel.ringsAsAlarm(exit, followUps: on, prayerAlarm: true))
    }
}

/// Alarms as AlarmKit would hold them, with a permission the test sets.
@MainActor
final class RecordingAlarmScheduler: ReminderAlarmScheduler {
    var state: ReminderModel.Authorization
    private(set) var synced: [[PlannedNotification]] = []
    /// «صوت الأذان» each sync was given.
    private(set) var sounds: [AdhanSound] = []

    init(state: ReminderModel.Authorization) {
        self.state = state
    }

    func authorization() -> ReminderModel.Authorization { state }
    func requestAuthorization() async throws {}
    func sync(_ alarms: [PlannedNotification], adhanSound: AdhanSound) async throws {
        synced.append(alarms)
        sounds.append(adhanSound)
    }
}

/// A notification centre that holds what it is given, for the app-unit tests (the portable tests' controlled centre
/// is not in this target).
@MainActor
final class RecordingReminderCenter: ReminderNotificationCenter {
    private(set) var requests: [String: ReminderRequest] = [:]
    private(set) var removedDelivered: [String] = []
    private(set) var pendingReads = 0
    var delivered: [DeliveredReminder] = []

    var pendingIDs: Set<String> { Set(requests.keys) }

    func authorization() async -> ReminderModel.Authorization { .allowed }
    func requestAuthorization() async throws {}
    func deliveredNotifications() async -> [DeliveredReminder] { delivered }

    func pendingRequests() async -> [PendingReminder] {
        pendingReads += 1
        return requests.values.map { PendingReminder(id: $0.item.id, title: $0.item.id, fireAt: $0.item.fireAt) }
    }

    func removePendingRequests(withIdentifiers ids: [String]) {
        for id in ids { requests[id] = nil }
    }

    func removeDeliveredNotifications(withIdentifiers ids: [String]) {
        removedDelivered += ids
    }

    func add(_ request: ReminderRequest) async throws {
        requests[request.item.id] = request
    }
}

@MainActor
final class RecordingRefreshScheduler: ReminderRefreshScheduler {
    private(set) var requests: [Date] = []

    func submit(earliestBegin: Date) throws {
        requests.append(earliestBegin)
    }
}
