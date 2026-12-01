import Foundation

/// «صوت الأذان» (`adhan_sound`): what a prayer's reminder at its adhan sounds, in the voice of Sheikh Nasser Al-Qatami
/// (audio/README.md). Every other notification, a prayer's «قبل الأذان بـ…» included, keeps the system sound.
public enum AdhanSound: String, Codable, Sendable, CaseIterable {
    /// «الافتراضي»: the system's notification sound.
    case system
    /// «التكبير»: the notification plays the adhan's opening takbeer (`adhan-takbeer.caf`, 27 s).
    case takbeer
    /// «الأذان كاملًا»: the notification plays the takbeer too, since iOS plays no notification sound past 30 s, and the
    /// app plays the whole adhan (`adhan-full.m4a`) when the notification is opened or arrives while it is on screen.
    /// Fajr keeps the takbeer: the recording has no «الصلاة خير من النوم».
    case full

    /// A notification's sound.
    public enum NotificationSound: Equatable, Sendable {
        case standard, takbeer
    }

    /// The takbeer for a prayer's reminder at its adhan, the system sound otherwise. A catch-up, planned late to fire at
    /// once, keeps the system sound: the adhan is not called late.
    public func notificationSound(for item: PlannedNotification) -> NotificationSound {
        self != .system && Self.isAdhan(item) ? .takbeer : .standard
    }

    /// Whether the app plays the whole adhan for this notification: «الأذان كاملًا», at the adhan, and not Fajr.
    public func playsFullAdhan(for item: PlannedNotification) -> Bool {
        guard self == .full, Self.isAdhan(item), case .prayer(let key) = item.target else { return false }
        return key != .fajr
    }

    /// How long the notification's takbeer plays: the opening of `adhan-full.m4a`, cut where the takbeer ends.
    public static let takbeerDuration: TimeInterval = 27
    /// How long after its delivery a tapped reminder still plays the whole adhan: a later tap only opens the app.
    public static let openWindow: TimeInterval = 10 * 60

    /// Where the whole adhan starts for a reminder opened `openedAt`, delivered `deliveredAt`, or `nil` past
    /// ``openWindow``. Within ``takbeerDuration`` the notification is still playing the takbeer, so the adhan carries on
    /// from the same instant; after it, the adhan starts from the beginning. A delivery in the future (a clock moved
    /// back) counts as just delivered.
    public static func startOffset(deliveredAt: Date, openedAt: Date) -> TimeInterval? {
        let elapsed = max(0, openedAt.timeIntervalSince(deliveredAt))
        guard elapsed <= openWindow else { return nil }
        return elapsed < takbeerDuration ? elapsed : 0
    }

    /// A prayer's reminder at its adhan, planned on time.
    private static func isAdhan(_ item: PlannedNotification) -> Bool {
        guard case .prayer = item.target else { return false }
        return item.offsetMinutes == 0 && !item.isCatchUp
    }
}
