import AthkarCore
import Foundation
import Testing

/// «أذكار بعد الصلاة» (spec/sessions/deck-definition.md §13): the day turns at Fajr and the deck opens on the current
/// prayer.
struct AfterPrayerTests {
    private let zone = TimeZone(identifier: "Asia/Riyadh")!

    private func at(_ time: String, on date: String = "2026-12-31") -> Date {
        Instant.at("\(date)T\(time):00.000Z").addingTimeInterval(-3 * 3600)
    }

    /// 31 December 2026 in Riyadh, to the minute.
    private func times(_ date: String) -> PrayerSchedule? {
        PrayerSchedule(localDate: date, zone: zone, fajr: at("05:15", on: date), sunrise: at("06:36", on: date),
                       dhuhr: at("11:56", on: date), asr: at("14:58", on: date), maghrib: at("17:16", on: date),
                       isha: at("18:46", on: date))
    }

    @Test(arguments: [
        ("00:30", ObligatoryPrayer.isha), ("05:14", .isha), ("05:15", .fajr), ("10:00", .fajr), ("11:56", .dhuhr),
        ("14:58", .asr), ("17:16", .maghrib), ("18:45", .maghrib), ("18:46", .isha), ("23:59", .isha),
    ])
    func opensOnTheCurrentPrayer(time: String, prayer: ObligatoryPrayer) {
        #expect(AfterPrayer.current(at: at(time), in: zone, schedule: times) == prayer)
    }

    @Test(arguments: [
        ("02:59", ObligatoryPrayer.isha), ("03:00", .fajr), ("12:00", .dhuhr), ("15:00", .asr), ("18:00", .maghrib),
        ("19:29", .maghrib), ("19:30", .isha),
    ])
    func splitsTheDayAtFixedHoursWithoutTimes(time: String, prayer: ObligatoryPrayer) {
        #expect(AfterPrayer.current(at: at(time), in: zone) { _ in nil } == prayer)
    }

    /// An Isha prayed after midnight belongs to the night before.
    @Test func theDayTurnsAtFajr() {
        #expect(AfterPrayer.day(at: at("23:59", on: "2026-12-30"), in: zone, schedule: times) == "2026-12-30")
        #expect(AfterPrayer.day(at: at("00:30"), in: zone, schedule: times) == "2026-12-30")
        #expect(AfterPrayer.day(at: at("05:14"), in: zone, schedule: times) == "2026-12-30")
        #expect(AfterPrayer.day(at: at("05:15"), in: zone, schedule: times) == "2026-12-31")
        #expect(AfterPrayer.day(at: at("02:59"), in: zone) { _ in nil } == "2026-12-30")
        #expect(AfterPrayer.day(at: at("03:00"), in: zone) { _ in nil } == "2026-12-31")
    }

    /// A deck that has turned to the day never turns back when Fajr moves later.
    @Test func aDayAlreadyShownStays() {
        #expect(AfterPrayer.day(at: at("05:00"), in: zone, shown: "2026-12-31", schedule: times) == "2026-12-31")
        #expect(AfterPrayer.day(at: at("05:00"), in: zone, shown: "2026-12-30", schedule: times) == "2026-12-30")
    }

    /// The shipped pack: a dhikr said after some prayers is only in their decks.
    @Test func eachPrayerHasItsTargets() throws {
        let targets = try RepoFile.content.readingTargets
        let fajr = try #require(targets[.afterFajr])
        let dhuhr = try #require(targets[.afterDhuhr])
        let maghrib = try #require(targets[.afterMaghrib])
        #expect(fajr.count == dhuhr.count + 2 && maghrib.count == dhuhr.count + 1)
        #expect(fajr["after-prayer-10"] == 10 && maghrib["after-prayer-10"] == 10)
        #expect(fajr["after-prayer-09"] == 1 && dhuhr["after-prayer-09"] == nil)
        #expect(dhuhr["after-prayer-01"] == 3)
        #expect(targets[.afterIsha] == dhuhr && targets[.afterAsr] == dhuhr)
        #expect(targets[.waking]?.count == 3)
    }
}
