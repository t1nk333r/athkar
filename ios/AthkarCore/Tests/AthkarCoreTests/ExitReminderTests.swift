import AthkarCore
import Foundation
import Testing

/// The reminders before the yellowing and before midnight (`ExitReminders`) in the planner.
struct ExitReminderTests {
    private let zone = TimeZone(identifier: "Asia/Riyadh")!

    /// Fajr 05:00, Asr 15:30, the yellowing 17:20, Maghrib 18:00 and Isha 19:30 local (UTC+3), on any date: midnight
    /// is 23:30, halfway from 18:00 to the next 05:00.
    private func schedule(_ date: String, asrClamped: Bool = false) -> PrayerSchedule? {
        guard let day = LocalDate.epochDay(date) else { return nil }
        func at(_ hours: Double) -> Date { Date(timeIntervalSince1970: (Double(day) * 24 + hours - 3) * 3600) }
        return PrayerSchedule(localDate: date, zone: zone, fajr: at(5), sunrise: at(6 + 1 / 3), dhuhr: at(12),
                              asr: at(15.5), maghrib: at(18), isha: at(19.5), asrClamped: asrClamped,
                              yellowing: at(17 + 1 / 3))
    }

    private func local(_ date: String, _ hours: Double) throws -> Date {
        let day = try #require(LocalDate.epochDay(date))
        return Date(timeIntervalSince1970: (Double(day) * 24 + hours - 3) * 3600)
    }

    private func near(_ a: Date, _ b: Date) -> Bool { abs(a.timeIntervalSince(b)) < 0.01 }

    private func plan(at now: Date, _ exits: ExitReminders, school: AsrSchool = .standard,
                      states: [PrayerOccurrence: PrayerRecordState] = [:],
                      schedule: ((String) -> PrayerSchedule?)? = nil) -> [PlannedNotification] {
        ReminderPlanner.plan(now: now, zone: zone, rules: [], schedule: schedule ?? { self.schedule($0) },
                             completeToday: [], firedToday: [], prayerStates: states, exits: exits,
                             asrSchool: school)
    }

    @Test func bothFireTheirMinutesBeforeTheEnd() throws {
        let planned = plan(at: try local("2027-01-10", 12), ExitReminders(asr: 15, midnight: 30))
        #expect(planned.count == 14)
        let asr = try #require(planned.first)
        #expect(asr.id == "exit.asr.2027-01-10")
        #expect(asr.target == .exit(.asr))
        #expect(near(asr.fireAt, try local("2027-01-10", 17 + 1 / 3 - 0.25)))
        #expect(asr.offsetMinutes == -15)
        let midnight = try #require(planned.first { $0.id == "exit.midnight.2027-01-10" })
        #expect(near(midnight.fireAt, try local("2027-01-10", 23)))
    }

    @Test func offPlansNothing() throws {
        #expect(plan(at: try local("2027-01-10", 12), ExitReminders()).isEmpty)
    }

    /// Hanafi Asr begins at about the yellowing, and a clamped Asr is undetermined: no Asr reminder, midnight still.
    @Test func noAsrReminderWithoutAChosenWindow() throws {
        let hanafi = plan(at: try local("2027-01-10", 12), ExitReminders(asr: 15, midnight: 30), school: .hanafi)
        #expect(!hanafi.contains { $0.target == .exit(.asr) })
        #expect(hanafi.contains { $0.target == .exit(.midnight) })
        let clamped = plan(at: try local("2027-01-10", 12), ExitReminders(asr: 15),
                           schedule: { self.schedule($0, asrClamped: true) })
        #expect(clamped.isEmpty)
    }

    /// A recorded Asr or Isha needs no reminder that its time is ending; an unrecorded one keeps it.
    @Test func aRecordedPrayerHasNone() throws {
        let states: [PrayerOccurrence: PrayerRecordState] = [
            PrayerOccurrence(date: "2027-01-10", prayer: .asr): .prayed,
            PrayerOccurrence(date: "2027-01-10", prayer: .isha): .notApplicable,
            PrayerOccurrence(date: "2027-01-11", prayer: .asr): .unrecorded,
        ]
        let ids = plan(at: try local("2027-01-10", 12), ExitReminders(asr: 15, midnight: 30), states: states)
            .map(\.id)
        #expect(!ids.contains("exit.asr.2027-01-10"))
        #expect(!ids.contains("exit.midnight.2027-01-10"))
        #expect(ids.contains("exit.asr.2027-01-11"))
    }

    /// After 00:00 the midnight of the night that began yesterday can still be ahead, and stays planned.
    @Test func yesterdaysMidnightAfterTheCivilDayEnds() throws {
        // Maghrib 21:30 and the next Fajr 03:00: midnight is 00:15, after the civil day of the Maghrib.
        func late(_ date: String) -> PrayerSchedule? {
            guard let day = LocalDate.epochDay(date) else { return nil }
            func at(_ hours: Double) -> Date { Date(timeIntervalSince1970: (Double(day) * 24 + hours - 3) * 3600) }
            return PrayerSchedule(localDate: date, zone: zone, fajr: at(3), sunrise: at(4.5), dhuhr: at(13),
                                  asr: at(17), maghrib: at(21.5), isha: at(23), yellowing: at(20.5))
        }
        let planned = plan(at: try local("2027-06-11", 0 + 1.0 / 60), ExitReminders(midnight: 10), schedule: late)
        let first = try #require(planned.first)
        #expect(first.id == "exit.midnight.2027-06-10")
        // Yesterday's Isha recorded: last night's reminder goes too.
        let prayed = plan(at: try local("2027-06-11", 0 + 1.0 / 60), ExitReminders(midnight: 10),
                          states: [PrayerOccurrence(date: "2027-06-10", prayer: .isha): .prayed], schedule: late)
        #expect(prayed.first?.id == "exit.midnight.2027-06-11")
        #expect(near(first.fireAt, try local("2027-06-11", 0.25 - 1.0 / 6)))
    }

    @Test func aPastReminderIsNotCaughtUp() throws {
        let planned = plan(at: try local("2027-01-10", 17.2), ExitReminders(asr: 15))
        #expect(planned.first?.id == "exit.asr.2027-01-11")
    }

    /// They join the prayer reminders under one budget, which keeps the earliest.
    @Test func theyShareTheBudget() throws {
        let keys: [ReminderRule.PrayerKey] = [.fajr, .dhuhr, .asr, .maghrib, .isha]
        let rules = keys.map { ReminderRule.prayer($0, offsetMinutes: 0, enabled: true, updatedAt: Date()) }
        let result = ReminderPlanner.makePlan(now: try local("2027-01-10", 12), zone: zone, rules: rules,
                                              schedule: { self.schedule($0) }, completeToday: [], firedToday: [],
                                              exits: ExitReminders(asr: 15, midnight: 30), budget: 10)
        // Today: Dhuhr (caught up), Asr, Maghrib, Isha and both exits; then five prayers and two exits a day for six
        // days.
        #expect(result.notifications.count == 10)
        #expect(result.droppedByBudget == 6 + 6 * 7 - 10)
        #expect(Array(result.notifications.map(\.id).prefix(6)) == [
            "prayer.dhuhr.2027-01-10", "prayer.asr.2027-01-10", "exit.asr.2027-01-10", "prayer.maghrib.2027-01-10",
            "prayer.isha.2027-01-10", "exit.midnight.2027-01-10",
        ])
    }
}
