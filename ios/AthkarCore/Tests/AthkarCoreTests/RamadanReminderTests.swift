import AthkarCore
import Foundation
import Testing

/// The iftar, suhoor and Eid reminders (`RamadanReminders`) in the planner. In the Umm al-Qura calendar Ramadan 1448
/// runs from 2027-02-08 to 2027-03-08, and 1 Shawwal is 2027-03-09.
struct RamadanReminderTests {
    private let zone = TimeZone(identifier: "Asia/Riyadh")!

    /// Fajr 05:00, sunrise 06:20, Maghrib 18:00 local (UTC+3), on any date.
    private func schedule(_ date: String) -> PrayerSchedule? {
        guard let day = LocalDate.epochDay(date) else { return nil }
        func at(_ hours: Double) -> Date { Date(timeIntervalSince1970: (Double(day) * 24 + hours - 3) * 3600) }
        return PrayerSchedule(localDate: date, zone: zone, fajr: at(5), sunrise: at(6 + 1 / 3), dhuhr: at(12),
                              asr: at(15.5), maghrib: at(18), isha: at(19.5))
    }

    private func local(_ date: String, _ hours: Double) throws -> Date {
        let day = try #require(LocalDate.epochDay(date))
        return Date(timeIntervalSince1970: (Double(day) * 24 + hours - 3) * 3600)
    }

    private func plan(at now: Date, _ ramadan: RamadanReminders, offset: Int = 0,
                      rules: [ReminderRule] = []) -> [PlannedNotification] {
        ReminderPlanner.plan(now: now, zone: zone, rules: rules, schedule: schedule, completeToday: [],
                             firedToday: [], ramadan: ramadan, hijriOffset: offset)
    }

    @Test func iftarAndSuhoorFireOnRamadanDaysOnly() throws {
        // 2027-02-05 noon: the horizon runs to 2027-02-11, Ramadan from 2027-02-08.
        let all = RamadanReminders(iftar: true, suhoor: true)
        let planned = plan(at: try local("2027-02-05", 12), all)
        #expect(Set(planned.map(\.localDate)) == ["2027-02-08", "2027-02-09", "2027-02-10", "2027-02-11"])
        let first = try #require(planned.first)
        #expect(first.id == "ramadan.suhoor.2027-02-08")
        #expect(first.target == .ramadan(.suhoor))
        #expect(first.fireAt == (try local("2027-02-08", 4)))
        #expect(first.offsetMinutes == -60)
        let iftar = try #require(planned.first { $0.id == "ramadan.iftar.2027-02-08" })
        #expect(iftar.fireAt == (try local("2027-02-08", 17.5)))
    }

    @Test func theLastDayOfRamadanHasItsRemindersAndEidFollows() throws {
        let planned = plan(at: try local("2027-03-07", 12), RamadanReminders(iftar: true, suhoor: true, eid: true))
        let ids = planned.map(\.id)
        #expect(ids.contains("ramadan.iftar.2027-03-08"))
        #expect(!ids.contains("ramadan.iftar.2027-03-09"))
        #expect(!ids.contains("ramadan.suhoor.2027-03-09"))
        let eid = try #require(planned.first { $0.target == .ramadan(.eid) })
        #expect(eid.id == "ramadan.eid.2027-03-09")
        #expect(eid.fireAt == (try local("2027-03-09", 5 + 5 / 6)))
        #expect(planned.filter { $0.target == .ramadan(.eid) }.count == 1)
    }

    @Test func eidAlAdhaHasTheEidReminder() throws {
        // The civil day of 10 Dhu al-Hijjah 1448, found from the calendar.
        var date = "2027-05-01"
        while HijriDate.of(date, offset: 0).map({ ($0.month, $0.day) }) ?? (0, 0) != (12, 10) {
            date = try #require(LocalDate.adding(1, to: date))
        }
        let before = try #require(LocalDate.adding(-1, to: date))
        let planned = plan(at: try local(before, 12), RamadanReminders(eid: true))
        #expect(planned.map(\.id) == ["ramadan.eid.\(date)"])
    }

    @Test func theHijriOffsetMovesTheDays() throws {
        // With +1, 2027-02-07 is shown as 1 Ramadan and 2027-03-08 as 1 Shawwal.
        let planned = plan(at: try local("2027-02-06", 12), RamadanReminders(iftar: true), offset: 1)
        #expect(planned.first?.id == "ramadan.iftar.2027-02-07")
        let eid = plan(at: try local("2027-03-07", 12), RamadanReminders(eid: true), offset: 1)
        #expect(eid.map(\.id) == ["ramadan.eid.2027-03-08"])
    }

    @Test func aPastReminderIsNotCaughtUp() throws {
        // Five minutes after today's iftar reminder: not planned again, tomorrow's is.
        let planned = plan(at: try local("2027-02-10", 17.5 + 5.0 / 60), RamadanReminders(iftar: true))
        #expect(planned.first?.id == "ramadan.iftar.2027-02-11")
    }

    @Test func remindersOffPlanNothing() throws {
        #expect(plan(at: try local("2027-02-10", 12), RamadanReminders()).isEmpty)
    }

    @Test func theyJoinThePrayerRulesUnderOneBudget() throws {
        let rules = [ReminderRule.prayer(.maghrib, offsetMinutes: 0, enabled: true, updatedAt: Date())]
        let planned = plan(at: try local("2027-02-10", 12), RamadanReminders(iftar: true), rules: rules)
        #expect(planned.prefix(2).map(\.id) == ["ramadan.iftar.2027-02-10", "prayer.maghrib.2027-02-10"])
        #expect(planned.count == 14)
    }
}
