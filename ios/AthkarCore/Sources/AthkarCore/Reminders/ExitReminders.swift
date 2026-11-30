import Foundation

/// «قبل اصفرار الشمس» and «قبل منتصف الليل» (#82, plans/reference-app-adoption.md slice A): a reminder some minutes
/// before Asr's chosen time ends at the yellowing, and before Isha's ends at midnight (spec/night/exit.md). Each is off
/// (`nil`) or its minutes before. Like the Ramadan reminders they are a setting (`exit_reminders`), not
/// `reminder_rules` rows.
public struct ExitReminders: Codable, Equatable, Sendable {
    public var asr: Int?
    public var midnight: Int?

    public init(asr: Int? = nil, midnight: Int? = nil) {
        self.asr = asr
        self.midnight = midnight
    }

    /// The minutes the screen offers.
    public static let leads = [10, 15, 30, 60]
    /// What a backup may hold.
    public static let leadRange = 0...120

    public var anyEnabled: Bool { asr != nil || midnight != nil }

    public subscript(kind: Kind) -> Int? {
        get {
            switch kind {
            case .asr: asr
            case .midnight: midnight
            }
        }
        set {
            switch kind {
            case .asr: asr = newValue
            case .midnight: midnight = newValue
            }
        }
    }

    public enum Kind: String, Codable, Sendable, CaseIterable {
        case asr, midnight

        /// The prayer whose chosen time it closes, for the tracker: a prayed Asr or Isha needs no reminder.
        public var prayer: ObligatoryPrayer {
            switch self {
            case .asr: .asr
            case .midnight: .isha
            }
        }
    }

    /// The end `kind` reminds of on `localDate`, or `nil`. Asr: the yellowing, only when Asr has a chosen window there
    /// (``PrayerExit``: the standard school, an Asr before the yellowing, not clamped). Midnight: the middle of the
    /// night after `localDate`'s Maghrib, which may fall on the next civil date.
    public static func end(_ kind: Kind, on localDate: String, asrSchool: AsrSchool,
                           schedule: (String) -> PrayerSchedule?) -> Date? {
        guard let times = schedule(localDate) else { return nil }
        switch kind {
        case .asr:
            guard asrSchool == .standard, !times.asrClamped, let asr = times.asr, let yellowing = times.yellowing,
                  asr < yellowing else { return nil }
            return yellowing
        case .midnight:
            guard let isha = times.isha,
                  let midnight = Midnight.night(after: localDate, times: { schedule($0).map(NightTimes.init) }),
                  isha < midnight.at else { return nil }
            return midnight.at
        }
    }

    /// When `kind` fires for `localDate`: its minutes before ``end(_:on:asrSchool:schedule:)``, or `nil` when it is
    /// off or that day has no such end.
    public func fireAt(_ kind: Kind, on localDate: String, asrSchool: AsrSchool,
                       schedule: (String) -> PrayerSchedule?) -> Date? {
        guard let minutes = self[kind],
              let end = Self.end(kind, on: localDate, asrSchool: asrSchool, schedule: schedule) else { return nil }
        return end.addingTimeInterval(-TimeInterval(minutes * 60))
    }
}
