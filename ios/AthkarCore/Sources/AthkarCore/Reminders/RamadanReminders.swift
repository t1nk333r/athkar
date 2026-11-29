import Foundation

/// «منبه الإفطار», «منبه السحور» and «منبه العيد» (plans/reference-app-adoption.md, slice D), each on or off. They
/// fire only on their Hijri days, by the date the app shows (the Umm al-Qura calendar moved by the Hijri offset):
/// iftar ``iftarMinutes`` before Maghrib and suhoor ``suhoorMinutes`` before Fajr on each day of Ramadan, and the Eid
/// reminder ``eidMinutes`` before sunrise on 1 Shawwal and 10 Dhu al-Hijjah.
public struct RamadanReminders: Codable, Equatable, Sendable {
    public var iftar: Bool
    public var suhoor: Bool
    public var eid: Bool

    public init(iftar: Bool = false, suhoor: Bool = false, eid: Bool = false) {
        self.iftar = iftar
        self.suhoor = suhoor
        self.eid = eid
    }

    public static let iftarMinutes = 30
    public static let suhoorMinutes = 60
    public static let eidMinutes = 30
    /// What «أيام القضاء» counts: a month's fasts many times over is plenty.
    public static let qadaRange = 0...999

    public var anyEnabled: Bool { iftar || suhoor || eid }

    public subscript(kind: Kind) -> Bool {
        get {
            switch kind {
            case .iftar: iftar
            case .suhoor: suhoor
            case .eid: eid
            }
        }
        set {
            switch kind {
            case .iftar: iftar = newValue
            case .suhoor: suhoor = newValue
            case .eid: eid = newValue
            }
        }
    }

    public enum Kind: String, Codable, Sendable, CaseIterable {
        case iftar, suhoor, eid

        /// The time it is counted from, and how many minutes before it.
        public var base: PrayerTime {
            switch self {
            case .iftar: .maghrib
            case .suhoor: .fajr
            case .eid: .sunrise
            }
        }

        public var minutesBefore: Int {
            switch self {
            case .iftar: RamadanReminders.iftarMinutes
            case .suhoor: RamadanReminders.suhoorMinutes
            case .eid: RamadanReminders.eidMinutes
            }
        }

        /// Whether it fires on a civil day with this Hijri date.
        public func applies(on date: HijriDate) -> Bool {
            switch self {
            case .iftar, .suhoor: date.month == 9
            case .eid: (date.month, date.day) == (10, 1) || (date.month, date.day) == (12, 10)
            }
        }
    }

    /// When `kind` fires on `schedule`'s civil day, or `nil`: not its Hijri day, or no base time that day.
    public func fireAt(_ kind: Kind, on schedule: PrayerSchedule, hijriOffset: Int) -> Date? {
        guard self[kind], let date = HijriDate.of(schedule.localDate, offset: hijriOffset), kind.applies(on: date),
              let base = schedule[kind.base] else { return nil }
        return base.addingTimeInterval(-TimeInterval(kind.minutesBefore * 60))
    }
}
