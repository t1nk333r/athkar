import AthkarCore
import Foundation
import Testing

/// «إعادة التذكير» (`AdhkarFollowUps`) in the planner.
struct AdhkarFollowUpTests {
    private let zone = TimeZone(identifier: "Asia/Riyadh")!
    private let epoch = Date(timeIntervalSince1970: 0)

    /// Fajr 05:00, Dhuhr 12:00, Asr 15:30, Maghrib 18:00 and Isha 19:30 local (UTC+3), on any date: the morning
    /// reminder is at 06:00 and the evening one at 16:30.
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

    private func near(_ a: Date, _ b: Date) -> Bool { abs(a.timeIntervalSince(b)) < 0.01 }

    private func plan(at now: Date, _ followUps: AdhkarFollowUps, periods: [Period] = [.morning, .evening],
                      completeToday: Set<Period> = [], firedToday: Set<String> = []) -> [PlannedNotification] {
        ReminderPlanner.plan(now: now, zone: zone,
                             rules: periods.map { ReminderRule.adhkar($0, enabled: true, updatedAt: epoch) },
                             schedule: { self.schedule($0) }, completeToday: completeToday, firedToday: firedToday,
                             followUps: followUps)
    }

    @Test func offPlansNoFollowUp() throws {
        let planned = plan(at: try local("2027-01-10", 1), AdhkarFollowUps())
        #expect(!planned.contains(where: \.isFollowUp))
        #expect(planned.count == 2 * ReminderPlanner.horizonDays)
    }

    @Test func followUpsComeAfterTheFirstTodayAndTomorrow() throws {
        let planned = plan(at: try local("2027-01-10", 1), AdhkarFollowUps(count: 3, interval: 30), periods: [.morning])
        let followUps = planned.filter(\.isFollowUp)
        #expect(followUps.map(\.id) == [
            "adhkar.morning.2027-01-10.1", "adhkar.morning.2027-01-10.2", "adhkar.morning.2027-01-10.3",
            "adhkar.morning.2027-01-11.1", "adhkar.morning.2027-01-11.2", "adhkar.morning.2027-01-11.3",
        ])
        let first = try #require(followUps.first)
        #expect(first.target == .adhkar(.morning))
        #expect(first.followUp == 1)
        #expect(first.offsetMinutes == 90)
        #expect(!first.isCatchUp)
        #expect(near(first.fireAt, try local("2027-01-10", 6.5)))
        #expect(near(followUps[2].fireAt, try local("2027-01-10", 7.5)))
        // The first reminders stay one a day for the whole horizon.
        #expect(planned.filter { !$0.isFollowUp }.count == ReminderPlanner.horizonDays)
    }

    /// The first already shown today: its follow-ups still come while the period is not complete.
    @Test func aFiredFirstKeepsItsFollowUps() throws {
        let planned = plan(at: try local("2027-01-10", 6 + 1 / 6), AdhkarFollowUps(count: 2, interval: 15),
                           periods: [.morning], firedToday: ["adhkar_morning"])
        #expect(!planned.contains { $0.id == "adhkar.morning.2027-01-10" })
        #expect(planned.filter(\.isFollowUp).prefix(2).map(\.id)
            == ["adhkar.morning.2027-01-10.1", "adhkar.morning.2027-01-10.2"])
    }

    /// A follow-up already past is not caught up; the later ones stay.
    @Test func aPastFollowUpIsLeftOut() throws {
        let planned = plan(at: try local("2027-01-10", 6.75), AdhkarFollowUps(count: 3, interval: 30),
                           periods: [.morning], firedToday: ["adhkar_morning"])
        #expect(planned.filter { $0.localDate == "2027-01-10" }.map(\.id)
            == ["adhkar.morning.2027-01-10.2", "adhkar.morning.2027-01-10.3"])
    }

    @Test func aCompletePeriodHasNoFollowUpToday() throws {
        let planned = plan(at: try local("2027-01-10", 6.25), AdhkarFollowUps(count: 3, interval: 30),
                           completeToday: [.morning])
        #expect(!planned.contains { $0.target == .adhkar(.morning) && $0.localDate == "2027-01-10" })
        #expect(planned.contains { $0.id == "adhkar.morning.2027-01-11.1" })
        #expect(planned.contains { $0.id == "adhkar.evening.2027-01-10.1" })
    }

    /// The morning's follow-ups stop before Asr, and the evening's before the civil midnight.
    @Test func followUpsStopAtThePeriodsEnd() throws {
        let planned = plan(at: try local("2027-01-10", 1), AdhkarFollowUps(count: 5, interval: 120))
        let today = planned.filter { $0.isFollowUp && $0.localDate == "2027-01-10" }
        // Morning: 08:00, 10:00, 12:00, 14:00; 16:00 is past Asr (15:30).
        #expect(today.filter { $0.target == .adhkar(.morning) }.count == 4)
        // Evening: 18:30, 20:30, 22:30; 00:30 is the next day.
        #expect(today.filter { $0.target == .adhkar(.evening) }.map(\.id)
            == ["adhkar.evening.2027-01-10.1", "adhkar.evening.2027-01-10.2", "adhkar.evening.2027-01-10.3"])
    }

    @Test func aDisabledRuleHasNoFollowUp() throws {
        let rules = [ReminderRule.adhkar(.morning, enabled: false, updatedAt: epoch),
                     ReminderRule.adhkar(.evening, enabled: true, updatedAt: epoch)]
        let planned = ReminderPlanner.plan(now: try local("2027-01-10", 1), zone: zone, rules: rules,
                                           schedule: { self.schedule($0) }, completeToday: [], firedToday: [],
                                           followUps: AdhkarFollowUps(count: 2, interval: 30))
        #expect(!planned.contains { $0.target == .adhkar(.morning) })
        #expect(planned.contains { $0.id == "adhkar.evening.2027-01-10.2" })
    }

    @Test func theSettingRoundTripsThroughStorage() throws {
        let database = try AppDatabase.inMemory()
        #expect(try database.settings.value(for: .adhkarFollowUps) == AdhkarFollowUps())
        let chosen = AdhkarFollowUps(count: 3, interval: 45, alarm: true)
        try database.settings.set(chosen, for: .adhkarFollowUps)
        #expect(try database.settings.value(for: .adhkarFollowUps) == chosen)
    }
}
