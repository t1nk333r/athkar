import AthkarCore
import Foundation
import UserNotifications

/// `ReminderNotificationCenter` on iOS's `UNUserNotificationCenter` (NATIVE_APP_PLAN.md §7.5).
@MainActor
final class UserNotificationCenterAdapter: ReminderNotificationCenter {
    private let center = UNUserNotificationCenter.current()

    func authorization() async -> ReminderModel.Authorization {
        Self.authorization(await center.notificationSettings().authorizationStatus)
    }

    func requestAuthorization() async throws {
        _ = try await center.requestAuthorization(options: [.alert, .sound, .badge])
    }

    func deliveredNotifications() async -> [DeliveredReminder] {
        await center.deliveredNotifications().map { notification in
            DeliveredReminder(id: notification.request.identifier,
                              ruleId: ReminderPayload(notification.request.content.userInfo).ruleId,
                              date: notification.date)
        }
    }

    func pendingRequests() async -> [PendingReminder] {
        await center.pendingNotificationRequests().map { Self.pending($0) }
    }

    func removePendingRequests(withIdentifiers ids: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    func removeDeliveredNotifications(withIdentifiers ids: [String]) {
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    func add(_ request: ReminderRequest) async throws {
        try await center.add(Self.request(request))
    }

    static func authorization(_ status: UNAuthorizationStatus) -> ReminderModel.Authorization {
        switch status {
        case .notDetermined: .notDetermined
        case .denied: .denied
        default: .allowed
        }
    }

    static func request(_ request: ReminderRequest) -> UNNotificationRequest {
        UNNotificationRequest(identifier: request.item.id,
                              content: ReminderModel.content(request.item, ruleId: request.ruleId,
                                                             adhanSound: request.adhanSound),
                              trigger: ReminderModel.trigger(request.item, now: request.now, zone: request.zone))
    }

    static func pending(_ request: UNNotificationRequest) -> PendingReminder {
        let date = (request.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
            ?? (request.trigger as? UNTimeIntervalNotificationTrigger)?.nextTriggerDate()
        return PendingReminder(id: request.identifier, title: request.content.title, fireAt: date)
    }
}

extension ReminderModel {
    // MARK: Requests

    fileprivate static func trigger(_ item: PlannedNotification, now: Date, zone: TimeZone) -> UNNotificationTrigger {
        if item.isCatchUp {
            return UNTimeIntervalNotificationTrigger(timeInterval: max(1, item.fireAt.timeIntervalSince(now)),
                                                     repeats: false)
        }
        // A calendar trigger follows the wall clock, so a clock change before the next replan does not shift it.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        var components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: item.fireAt)
        components.timeZone = zone
        return UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
    }

    /// The takbeer, the clip `audio/adhan-takbeer.caf` bundled at the app's root, where iOS looks for a notification's
    /// sound. Under 30 s: iOS plays the system sound instead of a longer one.
    static let takbeerSound = UNNotificationSoundName("adhan-takbeer.caf")

    static func content(_ item: PlannedNotification, ruleId: String,
                        adhanSound: AdhanSound = .system) -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        content.sound = adhanSound.notificationSound(for: item) == .takbeer
            ? UNNotificationSound(named: takbeerSound) : .default
        content.userInfo = [ruleIdKey: ruleId, targetKey: item.id]
        if adhanSound.playsFullAdhan(for: item) { content.userInfo[adhanKey] = true }
        switch item.target {
        case .adhkar(let period):
            // The PWA's `showReminder` wording.
            let section = AdhkarSessionModel.title(period)
            let prayer = period == .morning ? "الفجر" : "العصر"
            content.title = section
            content.body = "مرّت ساعة على صلاة \(prayer). حان وقت \(section)."
            content.threadIdentifier = "adhkar"
        case .prayer(let key):
            let name = PrayerNames.name(key.prayerTime)
            content.title = "صلاة \(name)"
            content.body = prayerBody(name, offsetMinutes: item.offsetMinutes)
            content.threadIdentifier = "prayer"
        case .ramadan(let kind):
            content.title = RamadanText.title(kind)
            content.body = RamadanText.body(kind)
            content.threadIdentifier = "ramadan"
        case .exit(let kind):
            content.title = ReminderModel.exitTitle(kind)
            content.body = ReminderModel.exitBody(kind, minutes: -item.offsetMinutes)
            content.threadIdentifier = "prayer"
        }
        return content
    }
}

/// Receives notifications while the app runs and their taps, and hands them to ``ReminderTaps/shared``. Set as the
/// centre's delegate at launch, before the app finishes launching, so a tap that cold-launches the app is delivered.
/// On the main actor: iOS answers an async delegate method's completion handler where the method ends, and UIKit
/// aborts the app if that is off the main thread.
@MainActor
final class ReminderNotificationDelegate: NSObject, @MainActor UNUserNotificationCenterDelegate {
    static let shared = ReminderNotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification)
        async -> UNNotificationPresentationOptions {
        let payload = ReminderPayload(notification.request.content.userInfo)
        let date = notification.date
        AdhanTrace.log("willPresent \(notification.request.identifier)")
        let playsAdhan = ReminderTaps.shared.present(payload, deliveredAt: date)
        return Self.presentationOptions(for: payload, playsAdhan: playsAdhan)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let payload = ReminderPayload(response.notification.request.content.userInfo)
        let date = response.notification.date
        AdhanTrace.log("didReceive \(response.notification.request.identifier) action=\(response.actionIdentifier)")
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        ReminderTaps.shared.open(payload, deliveredAt: date)
    }

    /// A reminder shown while the app is on screen sounds, unless it asks for the whole adhan and the adhan plays
    /// (`playsAdhan`) instead of its takbeer.
    nonisolated static func presentationOptions(for payload: ReminderPayload,
                                    playsAdhan: Bool) -> UNNotificationPresentationOptions {
        payload.playsAdhan && playsAdhan ? [.banner, .list] : [.banner, .list, .sound]
    }
}

/// The reminders shown and tapped, for the running app. A tap that arrives before the app has attached (the one that
/// cold-launched it) waits, with its reminder's delivery date.
@MainActor
final class ReminderTaps {
    static let shared = ReminderTaps()

    private var onShown: ((ReminderPayload, Date) -> Void)?
    private var onOpen: ((ReminderPayload, Date) -> Void)?
    private var onAdhan: ((ReminderPayload) -> Bool)?
    private var waiting: (payload: ReminderPayload, date: Date)?

    /// Called by the running app: a reminder was shown or tapped (with its delivery date); `onAdhan` plays the whole
    /// adhan for a reminder shown while the app is on screen, and returns whether it plays. A tap already waiting is
    /// opened now.
    func attach(onShown: @escaping (ReminderPayload, Date) -> Void,
                onOpen: @escaping (ReminderPayload, Date) -> Void,
                onAdhan: @escaping (ReminderPayload) -> Bool) {
        self.onShown = onShown
        self.onOpen = onOpen
        self.onAdhan = onAdhan
        if let tap = waiting {
            waiting = nil
            onOpen(tap.payload, tap.date)
        }
    }

    /// A reminder delivered at `date` was shown while the app is on screen. Returns whether the whole adhan plays.
    func present(_ payload: ReminderPayload, deliveredAt date: Date) -> Bool {
        onShown?(payload, date)
        return payload.playsAdhan && onAdhan?(payload) == true
    }

    /// A reminder delivered at `date` was tapped: shown, then opened, or kept until the app attaches.
    func open(_ payload: ReminderPayload, deliveredAt date: Date) {
        onShown?(payload, date)
        AdhanTrace.log("taps.open attached=\(onOpen != nil)")
        if let onOpen { onOpen(payload, date) } else { waiting = (payload, date) }
    }
}
