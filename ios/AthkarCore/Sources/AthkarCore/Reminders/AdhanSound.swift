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

    /// A prayer's reminder at its adhan, planned on time.
    private static func isAdhan(_ item: PlannedNotification) -> Bool {
        guard case .prayer = item.target else { return false }
        return item.offsetMinutes == 0 && !item.isCatchUp
    }
}
