import Foundation

/// «أذكار بعد الصلاة» (spec/sessions/deck-definition.md §13): the day its counts belong to and the prayer it opens on.
/// Both read the day's prayer times through `schedule`, which is `nil` without a location.
public enum AfterPrayer {
    /// The local date the decks count on: the day before until Fajr, so the adhkar of an Isha prayed after midnight are
    /// that night's. Without a Fajr the day starts at 03:00. A deck already showing the calendar date (`shown`) stays
    /// on it if Fajr then moves later, with another city or method.
    public static func day(at now: Date, in zone: TimeZone, shown: String? = nil,
                           schedule: (String) -> PrayerSchedule?) -> String {
        let dates = SessionCalendar.recentDates(2, endingAt: now, in: zone)
        guard shown != dates[0], now < dayStart(at: now, in: zone, times: schedule(dates[0])) else { return dates[0] }
        return dates[1]
    }

    /// The last prayer whose time has begun, Isha until Fajr. Without times the day is split at fixed hours.
    public static func current(at now: Date, in zone: TimeZone,
                               schedule: (String) -> PrayerSchedule?) -> ObligatoryPrayer {
        let times = schedule(SessionCalendar.localDate(of: now, in: zone))
        guard now >= dayStart(at: now, in: zone, times: times) else { return .isha }
        let begun = ObligatoryPrayer.allCases.last { prayer in
            guard let begins = start(of: prayer, at: now, in: zone, times: times) else { return false }
            return now >= begins
        }
        return begun ?? .fajr
    }

    private static func dayStart(at now: Date, in zone: TimeZone, times: PrayerSchedule?) -> Date {
        times?.fajr ?? clock(3, 0, on: now, in: zone)
    }

    private static func start(of prayer: ObligatoryPrayer, at now: Date, in zone: TimeZone,
                              times: PrayerSchedule?) -> Date? {
        if let times, times.fajr != nil { return times[prayer.time] }
        return switch prayer {
        case .fajr: clock(3, 0, on: now, in: zone)
        case .dhuhr: clock(12, 0, on: now, in: zone)
        case .asr: clock(15, 0, on: now, in: zone)
        case .maghrib: clock(18, 0, on: now, in: zone)
        case .isha: clock(19, 30, on: now, in: zone)
        }
    }

    private static func clock(_ hour: Int, _ minute: Int, on now: Date, in zone: TimeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: now) ?? now
    }
}
