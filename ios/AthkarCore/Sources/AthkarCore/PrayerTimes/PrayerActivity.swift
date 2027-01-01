import Foundation

/// «عدّاد الصلاة» (plans/widget-vote-results.md, #8): one prayer's Live Activity. It counts down to the adhan from a
/// chosen time before it, then to the iqama, and ends there. Everything it shows is fixed when it is scheduled, so it
/// needs no update while the app is closed.
public struct PrayerActivityItem: Codable, Hashable, Sendable {
    public let prayer: PrayerTime
    public let adhan: Date
    public let iqama: Date?
    /// When it appears: the chosen minutes before the adhan.
    public let start: Date
    /// The time zone its times are shown in.
    public let zone: String

    public init(prayer: PrayerTime, adhan: Date, iqama: Date?, start: Date, zone: String) {
        self.prayer = prayer
        self.adhan = adhan
        self.iqama = iqama
        self.start = start
        self.zone = zone
    }

    /// The minutes before the adhan the screen offers, and the one it starts with.
    public static let leads = [10, 15, 30, 45, 60]
    public static let defaultLead = 30
    /// What the setting and a backup may hold; 0 is off.
    public static let leadRange = 0...120
    /// How many are scheduled ahead: the next day's prayers. iOS counts scheduled activities toward the number an app,
    /// and all apps together, may have, and can refuse the last ones.
    public static let limit = 5
    /// How long a prayer without an iqama stays after its adhan.
    static let afterAdhan: TimeInterval = 10 * 60

    /// The iqama, or ten minutes after the adhan of a prayer without one.
    public var end: Date { iqama ?? adhan.addingTimeInterval(Self.afterAdhan) }

    /// The same prayer, whatever its iqama, start or zone.
    public var key: String { "\(prayer.rawValue)@\(Int(adhan.timeIntervalSince1970.rounded()))" }

    /// A later prayer outranks an earlier one that is still on screen.
    public var relevance: Double { (adhan.timeIntervalSince1970 / 60).rounded() }

    public enum Phase: Equatable, Sendable {
        /// Counting down to the adhan.
        case adhan
        /// Counting down to the iqama.
        case iqama
        /// The iqama is due, or the adhan of a prayer without one has sounded.
        case now
    }

    /// What it shows when drawn at `instant`. iOS draws it again at its stale date, the adhan, and may prepare that
    /// drawing before it, so `isStale` alone also means that the adhan has sounded.
    public func phase(at instant: Date, isStale: Bool) -> Phase {
        guard isStale || instant >= adhan else { return .adhan }
        guard let iqama, instant < iqama else { return .now }
        return .iqama
    }

    /// When iOS draws it again: the adhan, or the end of one that starts after its adhan.
    public func staleDate(startingAt instant: Date) -> Date { instant < adhan ? adhan : end }

    /// The next prayers' activities, `lead` minutes before each adhan, soonest first: none when `lead` is 0 or there are
    /// no times. Sunrise has none. One whose adhan is less than `lead` minutes away, or whose iqama is not due yet, is
    /// included with its start in the past.
    public static func plan(_ snapshot: PrayerWidgetSnapshot?, lead: Int, now: Date,
                            limit: Int = Self.limit) -> [PrayerActivityItem] {
        guard let snapshot, lead > 0 else { return [] }
        let items = snapshot.prayers.filter { $0.prayer != .sunrise }.map { prayer in
            PrayerActivityItem(prayer: prayer.prayer, adhan: prayer.adhan, iqama: prayer.iqama,
                               start: prayer.adhan.addingTimeInterval(TimeInterval(-lead * 60)), zone: snapshot.zone)
        }
        return Array(items.filter { $0.end > now }.prefix(limit))
    }
}

/// An activity iOS holds, scheduled or on screen.
public struct HeldPrayerActivity: Equatable, Sendable {
    public let id: String
    public let item: PrayerActivityItem

    public init(id: String, item: PrayerActivityItem) {
        self.id = id
        self.item = item
    }
}

/// What makes the activities iOS holds the wanted ones.
public struct PrayerActivityChange: Equatable, Sendable {
    /// IDs of the activities to end.
    public var end: [String] = []
    /// The activities to request, soonest first.
    public var request: [PrayerActivityItem] = []

    /// - Parameters:
    ///   - requested: the keys requested before (``PrayerActivityItem/key``). One of them that should be on screen now
    ///     but is not was swiped away, so it does not come back.
    ///   - canStart: iOS lets an app start or schedule an activity only in the foreground. In the background only the
    ///     finished ones end, so a changed time does not lose its activity.
    public init(held: [HeldPrayerActivity], wanted: [PrayerActivityItem], requested: Set<String>, now: Date,
                canStart: Bool) {
        var kept: Set<PrayerActivityItem> = []
        var replaced: Set<String> = []
        for activity in held {
            let item = activity.item
            if item.end <= now {
                end.append(activity.id)
            } else if canStart, !wanted.contains(item) || !kept.insert(item).inserted {
                end.append(activity.id)
                replaced.insert(item.key)
            }
        }
        guard canStart else { return }
        request = wanted.filter { item in
            guard !kept.contains(item) else { return false }
            return item.start > now || replaced.contains(item.key) || !requested.contains(item.key)
        }
    }
}

#if canImport(ActivityKit) && os(iOS)
import ActivityKit

/// The Live Activity's attributes, which the app and the widget extension share. Its content never changes.
public struct PrayerActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public init() {}
    }

    public let item: PrayerActivityItem

    public init(item: PrayerActivityItem) {
        self.item = item
    }
}

/// The prayer activities iOS holds, for the app and the widget extension.
public enum PrayerActivities {
    /// Those scheduled or on screen, by adhan; the ended ones are left out.
    public static func held() -> [HeldPrayerActivity] {
        Activity<PrayerActivityAttributes>.activities.filter { activity in
            switch activity.activityState {
            case .ended, .dismissed: false
            default: true
            }
        }
        .map { HeldPrayerActivity(id: $0.id, item: $0.attributes.item) }
        .sorted { $0.item.adhan < $1.item.adhan }
    }

    /// Ends them and takes them off the screen at once; a scheduled one never appears.
    public static func end(_ ids: [String]) async {
        for activity in Activity<PrayerActivityAttributes>.activities where ids.contains(activity.id) {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
#endif
