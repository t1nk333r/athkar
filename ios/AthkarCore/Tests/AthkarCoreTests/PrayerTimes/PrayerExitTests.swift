import AthkarCore
import Foundation
import Testing

/// spec/night/exit.md.
struct PrayerExitTests {
    private let zone = TimeZone(identifier: "Asia/Riyadh")!

    /// Local `hour`:`minute` on 1970-01-0(`day` + 4) in Riyadh (UTC+3 all year). An hour past 23 runs into the next day.
    private func local(day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        Date(timeIntervalSince1970: TimeInterval((((day + 3) * 24 + hour - 3) * 60 + minute) * 60))
    }

    /// Fajr 04:00, Asr 15:30, yellowing 17:00, Maghrib 18:00, Isha 19:30. Midnight after it is 23:00, halfway to the
    /// next 04:00.
    private func schedule(day: Int, fajr: Bool = true, asrClamped: Bool = false, yellowing: (Int, Int)? = (17, 0),
                          isha: (Int, Int) = (19, 30)) -> PrayerSchedule {
        PrayerSchedule(localDate: "1970-01-0\(day + 4)", zone: zone, fajr: fajr ? local(day: day, 4) : nil,
                       sunrise: local(day: day, 5, 30), dhuhr: local(day: day, 12),
                       asr: asrClamped ? local(day: day, 18) : local(day: day, 15, 30), maghrib: local(day: day, 18),
                       isha: local(day: day, isha.0, isha.1), asrClamped: asrClamped,
                       yellowing: yellowing.map { local(day: day, $0.0, $0.1) })
    }

    private func exit(_ now: Date, school: AsrSchool = .standard,
                      _ schedules: [PrayerSchedule]) -> PrayerExit? {
        PrayerExit.at(now, in: zone, asrSchool: school) { date in schedules.first { $0.localDate == date } }
    }

    private var days: [PrayerSchedule] { [schedule(day: 0), schedule(day: 1), schedule(day: 2)] }

    @Test func asrsChosenTimeEndsAtTheYellowingThenMaghribEndsItsNecessity() {
        #expect(exit(local(day: 1, 15, 29), days) == nil)
        #expect(exit(local(day: 1, 15, 30), days) == PrayerExit(prayer: .asr, phase: .chosen, at: local(day: 1, 17)))
        #expect(exit(local(day: 1, 15, 30), days)?.isEstimate == true)
        #expect(exit(local(day: 1, 17), days) == PrayerExit(prayer: .asr, phase: .necessity, at: local(day: 1, 18)))
        #expect(exit(local(day: 1, 17), days)?.isEstimate == false)
        #expect(exit(local(day: 1, 18), days) == nil)
    }

    @Test func withoutAChosenWindowAsrRunsToMaghrib() {
        let whole = PrayerExit(prayer: .asr, phase: .whole, at: local(day: 1, 18))
        #expect(exit(local(day: 1, 16), school: .hanafi, days) == whole)
        #expect(exit(local(day: 1, 17, 30), school: .hanafi, days) == whole)
        let noYellowing = [schedule(day: 0), schedule(day: 1, yellowing: nil), schedule(day: 2)]
        #expect(exit(local(day: 1, 16), noYellowing) == whole)
        let earlyYellowing = [schedule(day: 0), schedule(day: 1, yellowing: (15, 30)), schedule(day: 2)]
        #expect(exit(local(day: 1, 16), earlyYellowing) == whole)
    }

    @Test func aClampedAsrHasNoExit() {
        let clamped = [schedule(day: 0), schedule(day: 1, asrClamped: true), schedule(day: 2)]
        #expect(exit(local(day: 1, 17, 59), clamped) == nil)
    }

    @Test func ishasChosenTimeEndsAtMidnight() {
        let chosen = PrayerExit(prayer: .isha, phase: .chosen, at: local(day: 1, 23))
        #expect(exit(local(day: 1, 19, 29), days) == nil)
        #expect(exit(local(day: 1, 19, 30), days) == chosen)
        #expect(exit(local(day: 1, 22, 59), days) == chosen)
        #expect(exit(local(day: 1, 22, 59), days)?.isEstimate == false)
        let ended = PrayerExit(prayer: .isha, phase: .chosenEnded, at: local(day: 1, 23))
        #expect(exit(local(day: 1, 23), days) == ended)
        // After the civil midnight and before Fajr: still yesterday's Isha.
        #expect(exit(local(day: 2, 3, 59), days) == ended)
        #expect(exit(local(day: 2, 4), days) == nil)
    }

    @Test func ishaHasNoExitWithoutTheNextFajr() {
        let noFajr = [schedule(day: 0), schedule(day: 1), schedule(day: 2, fajr: false)]
        #expect(exit(local(day: 1, 20), noFajr) == nil)
    }

    @Test func ishaAfterMidnightHasNoExit() {
        // Isha at 23:30, after the 23:00 midnight: a high-latitude summer.
        let late = [schedule(day: 0), schedule(day: 1, isha: (23, 30)), schedule(day: 2)]
        #expect(exit(local(day: 1, 23, 45), late) == nil)
    }

    @Test func withoutTodaysFajrTheNightIsTodays() {
        // No Fajr today: 01:00 counts as today's night, whose Isha has not come.
        let noFajrToday = [schedule(day: 0), schedule(day: 1, fajr: false), schedule(day: 2)]
        #expect(exit(local(day: 1, 1), noFajrToday) == nil)
    }
}
