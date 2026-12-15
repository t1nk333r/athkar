import AthkarCore
import Foundation
import Testing

struct PrayerWidgetTests {
    private let zone = TimeZone(identifier: "Asia/Riyadh")!

    /// Local `hour`:`minute` on 1970-01-0(`day` + 4) in Riyadh, which is UTC+3 all year: day 0 is a Sunday, so no
    /// day before 5 is a Friday, when Dhuhr has no iqama.
    private func local(day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        Date(timeIntervalSince1970: TimeInterval((((day + 3) * 24 + hour - 3) * 60 + minute) * 60))
    }

    private func schedule(day: Int, asrClamped: Bool = false, isha: (Int, Int) = (19, 30),
                          dhuhr: Date?? = nil) -> PrayerSchedule {
        PrayerSchedule(localDate: "1970-01-0\(day + 4)", zone: zone, fajr: local(day: day, 4),
                       sunrise: local(day: day, 5, 30), dhuhr: dhuhr ?? local(day: day, 12),
                       asr: asrClamped ? local(day: day, 18) : local(day: day, 15, 30), maghrib: local(day: day, 18),
                       isha: local(day: day, isha.0, isha.1), asrClamped: asrClamped)
    }

    private func snapshot(_ schedules: [PrayerSchedule], delays: IqamaDelays = IqamaDelays()) -> PrayerWidgetSnapshot {
        PrayerWidgetSnapshot(zone: zone, schedules: schedules, delays: delays)
    }

    private func state(_ phase: PrayerWidgetState.Phase, _ prayer: PrayerTime, _ adhan: Date,
                       iqama: Date?, since start: Date?) -> PrayerWidgetState {
        PrayerWidgetState(phase: phase, prayer: prayer, adhan: adhan, iqama: iqama, start: start)
    }

    @Test func theSnapshotHoldsTheFivePrayersWithTheirIqamaAndSunrise() {
        let day = snapshot([schedule(day: 1)])
        #expect(day.zone == "Asia/Riyadh")
        #expect(day.format == PrayerWidgetSnapshot.currentFormat)
        #expect(day.prayers == [
            .init(prayer: .fajr, adhan: local(day: 1, 4), iqama: local(day: 1, 4, 25), day: "1970-01-05"),
            .init(prayer: .sunrise, adhan: local(day: 1, 5, 30), iqama: nil, day: "1970-01-05"),
            .init(prayer: .dhuhr, adhan: local(day: 1, 12), iqama: local(day: 1, 12, 20), day: "1970-01-05"),
            .init(prayer: .asr, adhan: local(day: 1, 15, 30), iqama: local(day: 1, 15, 50), day: "1970-01-05"),
            .init(prayer: .maghrib, adhan: local(day: 1, 18), iqama: local(day: 1, 18, 10), day: "1970-01-05"),
            .init(prayer: .isha, adhan: local(day: 1, 19, 30), iqama: local(day: 1, 19, 50), day: "1970-01-05"),
        ])
        #expect(day.hijriOffset == nil)
        #expect(day.adhkar == nil)
    }

    /// A clamped Asr and a time the schedule could not compute are left out, and a zero delay has no iqama.
    @Test func theSnapshotLeavesOutWhatTheCountersSkip() {
        let day = snapshot([schedule(day: 1, asrClamped: true, dhuhr: .some(nil))], delays: IqamaDelays(maghrib: 0))
        #expect(day.prayers.map(\.prayer) == [.fajr, .sunrise, .maghrib, .isha])
        #expect(day.prayers[2].iqama == nil)
    }

    /// Sunrise shows as the next time once Fajr's window ends, counting down to it; it is never current, so at sunrise
    /// Dhuhr shows, its ring starting there.
    @Test func sunriseIsNextAfterFajrButNeverCurrent() {
        let days = snapshot([schedule(day: 1)])
        #expect(days.state(at: local(day: 1, 4, 10)) == state(.current, .fajr, local(day: 1, 4),
                                                               iqama: local(day: 1, 4, 25), since: local(day: 1, 4)))
        let sunrise = state(.next, .sunrise, local(day: 1, 5, 30), iqama: nil, since: local(day: 1, 4, 30))
        #expect(days.state(at: local(day: 1, 4, 30)) == sunrise)
        #expect(days.state(at: local(day: 1, 5, 29)) == sunrise)
        let dhuhr = state(.next, .dhuhr, local(day: 1, 12), iqama: local(day: 1, 12, 20), since: local(day: 1, 5, 30))
        #expect(days.state(at: local(day: 1, 5, 30)) == dhuhr)
        #expect(days.state(at: local(day: 1, 6)) == dhuhr)

        let entries = days.timeline(from: local(day: 1, 4), limit: 6)
        #expect(entries.map(\.date) == [local(day: 1, 4), local(day: 1, 4, 25), local(day: 1, 4, 30),
                                        local(day: 1, 5, 30), local(day: 1, 12), local(day: 1, 12, 20)])
        #expect(entries.map { $0.state.map { "\($0.phase.rawValue) \($0.prayer.rawValue)" } ?? "none" }
                == ["current fajr", "current fajr", "next sunrise", "next dhuhr", "current dhuhr", "current dhuhr"])
    }

    @Test func theSnapshotRoundTripsAndRejectsAnotherFormat() throws {
        let days = snapshot([schedule(day: 0), schedule(day: 1)])
        #expect(PrayerWidgetSnapshot.decoded(from: try days.encoded()) == days)
        let other = try #require(String(data: try days.encoded(), encoding: .utf8))
            .replacingOccurrences(of: #""format":1"#, with: #""format":2"#)
        #expect(PrayerWidgetSnapshot.decoded(from: Data(other.utf8)) == nil)
        #expect(PrayerWidgetSnapshot.decoded(from: Data("{}".utf8)) == nil)
    }

    /// A prayer shows from its adhan for 30 minutes, then the next one does, from the end of that window.
    @Test func aPrayerIsCurrentForThirtyMinutesThenTheNextShows() {
        let days = snapshot([schedule(day: 1)])
        let dhuhr = state(.current, .dhuhr, local(day: 1, 12), iqama: local(day: 1, 12, 20), since: local(day: 1, 12))
        let asr = state(.next, .asr, local(day: 1, 15, 30), iqama: local(day: 1, 15, 50), since: local(day: 1, 12, 30))
        #expect(days.state(at: local(day: 1, 11, 59)) == state(.next, .dhuhr, local(day: 1, 12),
                                                               iqama: local(day: 1, 12, 20),
                                                               since: local(day: 1, 5, 30)))
        #expect(days.state(at: local(day: 1, 12)) == dhuhr)
        #expect(days.state(at: local(day: 1, 12, 29)) == dhuhr)
        #expect(days.state(at: local(day: 1, 12, 30)) == asr)
        #expect(days.state(at: local(day: 1, 15, 29)) == asr)
    }

    /// An Isha at 23:50 is still current at 00:10, from yesterday's times; then the next day's Fajr shows.
    @Test func anIshaAfterMidnightIsCurrentFromYesterday() {
        let days = snapshot([schedule(day: 1, isha: (23, 50)), schedule(day: 2)])
        #expect(days.state(at: local(day: 2, 0, 10))
                == state(.current, .isha, local(day: 1, 23, 50), iqama: local(day: 2, 0, 10),
                         since: local(day: 1, 23, 50)))
        #expect(days.state(at: local(day: 2, 0, 20))
                == state(.next, .fajr, local(day: 2, 4), iqama: local(day: 2, 4, 25), since: local(day: 2, 0, 20)))
    }

    /// When the next adhan comes within the window, the later prayer replaces the earlier at once.
    @Test func aLaterAdhanEndsTheWindowEarly() {
        let days = snapshot([schedule(day: 1, isha: (18, 20))])
        #expect(days.state(at: local(day: 1, 18, 20))?.prayer == .isha)
        #expect(days.state(at: local(day: 1, 18, 20))?.phase == .current)
    }

    /// The ring of the snapshot's first prayer has nowhere to start.
    @Test func theFirstPrayerHasNoStart() {
        let days = snapshot([schedule(day: 1)])
        #expect(days.state(at: local(day: 1, 3))?.prayer == .fajr)
        #expect(days.state(at: local(day: 1, 3))?.start == nil)
    }

    @Test func pastTheLastAdhanThereIsNoState() {
        let days = snapshot([schedule(day: 1)])
        #expect(days.state(at: local(day: 1, 20)) == nil)
        #expect(snapshot([]).state(at: local(day: 1, 12)) == nil)
    }

    /// The current prayer's iqama gets an entry of its own: the widget stops counting down to it there.
    @Test func theTimelineChangesAtEachAdhanIqamaAndWindowEnd() {
        let entries = snapshot([schedule(day: 1)]).timeline(from: local(day: 1, 11), limit: 100)
        #expect(entries.map(\.date) == [local(day: 1, 11), local(day: 1, 12), local(day: 1, 12, 20),
                                        local(day: 1, 12, 30), local(day: 1, 15, 30), local(day: 1, 15, 50),
                                        local(day: 1, 16), local(day: 1, 18), local(day: 1, 18, 10),
                                        local(day: 1, 18, 30), local(day: 1, 19, 30), local(day: 1, 19, 50),
                                        local(day: 1, 20)])
        #expect(entries.map { $0.state.map { "\($0.phase.rawValue) \($0.prayer.rawValue)" } ?? "none" }
                == ["next dhuhr", "current dhuhr", "current dhuhr", "next asr", "current asr", "current asr",
                    "next maghrib", "current maghrib", "current maghrib", "next isha", "current isha",
                    "current isha", "none"])
    }

    /// An iqama after the window ends falls on the next prayer's countdown, and a zero delay has no iqama: neither
    /// adds an entry.
    @Test func anIqamaOutsideTheWindowAddsNoEntry() {
        let entries = snapshot([schedule(day: 1)], delays: IqamaDelays(dhuhr: 45, asr: 0))
            .timeline(from: local(day: 1, 11), limit: 6)
        #expect(entries.map(\.date) == [local(day: 1, 11), local(day: 1, 12), local(day: 1, 12, 30),
                                        local(day: 1, 15, 30), local(day: 1, 16), local(day: 1, 18)])
    }

    @Test func theTimelineStopsAtItsLimit() {
        let entries = snapshot([schedule(day: 1), schedule(day: 2)]).timeline(from: local(day: 1, 11), limit: 3)
        #expect(entries.map(\.date) == [local(day: 1, 11), local(day: 1, 12), local(day: 1, 12, 20)])
    }

    /// Starting inside a window after the iqama: the first entry is the current prayer, the next is the end of its
    /// window.
    @Test func theTimelineStartsWithTheStateAtNow() {
        let entries = snapshot([schedule(day: 1)]).timeline(from: local(day: 1, 12, 25), limit: 2)
        #expect(entries.map(\.date) == [local(day: 1, 12, 25), local(day: 1, 12, 30)])
        #expect(entries.first?.state?.phase == .current)
    }

    @Test func anEmptySnapshotHasOneEntryWithoutAState() {
        #expect(snapshot([]).timeline(from: local(day: 1, 12), limit: 10)
                == [PrayerWidgetEntry(date: local(day: 1, 12), state: nil)])
    }

    // MARK: The home widgets and the adhkar ring

    /// 1970-01-05's adhkar: the morning done, 10 of the 24 evening adhkar.
    private let adhkar = PrayerWidgetAdhkar(date: "1970-01-05",
                                            morning: .init(done: 26, total: 26, complete: true),
                                            evening: .init(done: 10, total: 24, complete: false))

    @Test func theSnapshotCarriesTheHijriOffsetAndTheAdhkar() throws {
        let days = PrayerWidgetSnapshot(zone: zone, schedules: [schedule(day: 1)], delays: IqamaDelays(),
                                        hijriOffset: -1, adhkar: adhkar)
        #expect(days.hijriOffset == -1)
        #expect(days.adhkar == adhkar)
        #expect(PrayerWidgetSnapshot.decoded(from: try days.encoded()) == days)
        let day = try #require(days.day(at: local(day: 1, 16)))
        #expect(day.date == "1970-01-05")
        #expect(day.prayers == days.prayers)
        #expect(day.hijriOffset == -1)
        #expect(day.adhkar == adhkar)
        #expect(day.adhkar?[.evening] == adhkar.evening)
    }

    /// What an earlier version wrote has no day per time, no Hijri offset and no adhkar: it still reads, each time on
    /// its adhan's day.
    @Test func aSnapshotFromAnEarlierVersionStillReads() throws {
        let earlier = #"{"format":1,"prayers":[{"adhan":\#(local(day: 1, 4).timeIntervalSince1970),"prayer":"fajr"}],"zone":"Asia/Riyadh"}"#
        let days = try #require(PrayerWidgetSnapshot.decoded(from: Data(earlier.utf8)))
        #expect(days.prayers == [.init(prayer: .fajr, adhan: local(day: 1, 4), iqama: nil)])
        let day = try #require(days.day(at: local(day: 1, 3)))
        #expect(day.date == "1970-01-05")
        #expect(day.prayers.map(\.prayer) == [.fajr])
        #expect(day.hijriOffset == nil)
        #expect(day.adhkar == nil)
        #expect(days.day(at: local(day: 2, 3)) == nil, "no time on the next day")
    }

    /// Morning until the Asr adhan, evening from it; a day with a clamped Asr turns at Maghrib.
    @Test func theAdhkarPeriodTurnsAtAsr() {
        let days = snapshot([schedule(day: 1), schedule(day: 2, asrClamped: true)])
        #expect(days.day(at: local(day: 1, 0))?.period == .morning)
        #expect(days.day(at: local(day: 1, 15, 29))?.period == .morning)
        #expect(days.day(at: local(day: 1, 15, 30))?.period == .evening)
        #expect(days.day(at: local(day: 1, 23, 59))?.period == .evening)
        #expect(days.day(at: local(day: 2, 17, 59))?.period == .morning)
        #expect(days.day(at: local(day: 2, 18))?.period == .evening)
    }

    /// The saved adhkar show on their own day; on any other, none is done yet.
    @Test func anotherDaysAdhkarStartFromNothing() {
        let days = PrayerWidgetSnapshot(zone: zone, schedules: [schedule(day: 1), schedule(day: 2)],
                                        delays: IqamaDelays(), adhkar: adhkar)
        #expect(days.day(at: local(day: 1, 12))?.adhkar == adhkar)
        #expect(days.day(at: local(day: 2, 12))?.adhkar
                == PrayerWidgetAdhkar(date: "1970-01-06", morning: .init(done: 0, total: 26, complete: false),
                                      evening: .init(done: 0, total: 24, complete: false)))
    }

    /// An Isha after midnight stays with the day it belongs to; the new day lists its own six times.
    @Test func anIshaAfterMidnightStaysOnItsDay() {
        let days = snapshot([schedule(day: 1, isha: (24, 10)), schedule(day: 2)])
        #expect(days.day(at: local(day: 1, 23))?.prayers.map(\.prayer)
                == [.fajr, .sunrise, .dhuhr, .asr, .maghrib, .isha])
        let next = days.day(at: local(day: 2, 0, 20))
        #expect(next?.date == "1970-01-06")
        #expect(next?.prayers.map(\.prayer) == [.fajr, .sunrise, .dhuhr, .asr, .maghrib, .isha])
        #expect(next?.prayers.first?.adhan == local(day: 2, 4))
    }

    /// The day timeline adds each local midnight to the prayer timeline's changes.
    @Test func theDayTimelineChangesAtMidnight() {
        let entries = snapshot([schedule(day: 1), schedule(day: 2)]).dayTimeline(from: local(day: 1, 19), limit: 5)
        #expect(entries.map(\.date) == [local(day: 1, 19), local(day: 1, 19, 30), local(day: 1, 19, 50),
                                        local(day: 1, 20), local(day: 2, 0)])
        #expect(entries.map { $0.day?.date } == ["1970-01-05", "1970-01-05", "1970-01-05", "1970-01-05",
                                                  "1970-01-06"])
        #expect(entries.map { $0.day?.period } == [.evening, .evening, .evening, .evening, .morning])
        #expect(entries.last?.state?.prayer == .fajr, "the next Fajr shows across midnight")
    }

    /// Past the last time the day still shows until midnight, where the snapshot runs out.
    @Test func theDayTimelineEndsAtTheMidnightAfterTheLastTime() {
        let entries = snapshot([schedule(day: 1)]).dayTimeline(from: local(day: 1, 19), limit: 100)
        #expect(entries.map(\.date) == [local(day: 1, 19), local(day: 1, 19, 30), local(day: 1, 19, 50),
                                        local(day: 1, 20), local(day: 2, 0)])
        #expect(entries[3].state == nil)
        #expect(entries[3].day?.date == "1970-01-05")
        #expect(entries.last?.day == nil)
    }

    @Test func theDayTimelineStopsAtItsLimit() {
        let entries = snapshot([schedule(day: 1), schedule(day: 2)]).dayTimeline(from: local(day: 1, 11), limit: 3)
        #expect(entries.map(\.date) == [local(day: 1, 11), local(day: 1, 12), local(day: 1, 12, 20)])
    }
}
