import Foundation

/// «إعادة التذكير»: while an adhkar period is not complete, its reminder comes again `count` times, `interval` minutes
/// apart, after the first one (fajr + 60 or asr + 60). Completing the period removes the rest. A follow-up never
/// passes the period's end (``end(of:times:zone:)``). The app sends them as Time Sensitive notifications, or, with
/// `alarm` on iOS 26 and later, as AlarmKit alarms. Like the exit reminders it is a setting (`adhkar_follow_ups`), not
/// `reminder_rules` rows, and it applies to whichever adhkar reminders are on.
public struct AdhkarFollowUps: Codable, Equatable, Sendable {
    /// How many times the reminder comes again; `0` is off.
    public var count: Int
    /// Minutes between one reminder and the next.
    public var interval: Int
    /// On iOS 26 and later, the follow-ups ring as alarms instead of arriving as notifications.
    public var alarm: Bool

    public init(count: Int = 0, interval: Int = 30, alarm: Bool = false) {
        self.count = count
        self.interval = interval
        self.alarm = alarm
    }

    public var isEnabled: Bool { count > 0 }

    /// The counts the screen offers.
    public static let counts = [1, 2, 3, 4, 5]
    /// The intervals the screen offers, in minutes.
    public static let intervals = [15, 30, 45, 60, 90, 120]
    /// What a backup may hold.
    public static let countRange = 0...10
    public static let intervalRange = 5...240
    /// Days from today that get follow-ups: today and tomorrow. Each replan adds the next day, and the rest of the
    /// 64-request budget stays for the week's other reminders.
    public static let days = 2

    /// The instant `period`'s follow-ups stop on the day of `times`: the morning at that day's Asr, where the app turns
    /// to the evening, and the evening at the end of the civil day, where it turns to the next morning.
    public static func end(of period: Period, times: PrayerSchedule, zone: TimeZone) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let parts = times.localDate.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let start = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
        else { return nil }
        let midnight = calendar.date(byAdding: .day, value: 1, to: start)
        switch period {
        case .morning: return times.asr ?? times.maghrib ?? midnight
        case .evening: return midnight
        }
    }

    /// The follow-ups of `first`, an adhkar reminder of `period` on the day of `times`, that are still ahead of `now`
    /// and before the period's end. IDs extend the first's: `adhkar.morning.<local_date>.1`, `.2`, …
    func notifications(after first: PlannedNotification, period: Period, times: PrayerSchedule, zone: TimeZone,
                       now: Date) -> [PlannedNotification] {
        guard isEnabled, interval > 0, let end = Self.end(of: period, times: times, zone: zone) else { return [] }
        return (1...count).compactMap { index in
            let minutes = index * interval
            let fireAt = first.fireAt.addingTimeInterval(TimeInterval(minutes * 60))
            guard fireAt > now, fireAt < end else { return nil }
            return PlannedNotification(id: "\(first.id).\(index)", target: first.target, localDate: first.localDate,
                                       fireAt: fireAt, offsetMinutes: first.offsetMinutes + minutes, isCatchUp: false,
                                       followUp: index)
        }
    }
}
