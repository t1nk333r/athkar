import AthkarCore
import Foundation
import UserNotifications
#if canImport(AlarmKit)
import AlarmKit
import AppIntents
import CryptoKit
import SwiftUI
#endif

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
            content.threadIdentifier = "adhkar"
            if item.isFollowUp {
                // «إعادة التذكير»: through a Focus and the scheduled summary, where the app has the entitlement.
                content.body = followUpBody(period)
                content.interruptionLevel = .timeSensitive
            } else {
                content.body = "مرّت ساعة على صلاة \(prayer). حان وقت \(section)."
            }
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

extension ReminderModel {
    /// A follow-up notification's body.
    static func followUpBody(_ period: Period) -> String {
        "لم تُكمل \(AdhkarSessionModel.title(period)) بعد."
    }
}

#if canImport(AlarmKit)
/// `ReminderAlarmScheduler` on AlarmKit (iOS 26 and later): the adhkar follow-ups ring as alarms, through silent mode
/// and a Focus, with «إيقاف» and «افتح الأذكار». An alarm's ID derives from its request ID and fire time, so a replan
/// keeps an unchanged alarm and replaces a moved one.
@available(iOS 26.0, *)
@MainActor
final class AdhkarAlarmScheduler: ReminderAlarmScheduler {
    private var manager: AlarmManager { AlarmManager.shared }

    func authorization() -> ReminderModel.Authorization {
        switch manager.authorizationState {
        case .notDetermined: .notDetermined
        case .authorized: .allowed
        case .denied: .denied
        @unknown default: .denied
        }
    }

    func requestAuthorization() async throws {
        try await Self.askForAuthorization()
    }

    func sync(_ alarms: [PlannedNotification]) async throws {
        let wanted = Dictionary(alarms.map { (Self.alarmID($0), $0) }, uniquingKeysWith: { first, _ in first })
        let scheduled = try manager.alarms
        // One ringing now is left to the user's «إيقاف»: its time has passed, so no plan holds it.
        for alarm in scheduled where wanted[alarm.id] == nil && alarm.state != .alerting {
            try manager.cancel(id: alarm.id)
        }
        let held = Set(scheduled.map(\.id))
        for (id, item) in wanted where !held.contains(id) {
            let period: Period = switch item.target {
            case .adhkar(let period): period
            default: .morning
            }
            try await Self.schedule(id: id, at: item.fireAt, period: period, title: AdhkarSessionModel.title(period))
        }
    }

    // AlarmManager is not Sendable: its async calls run off the main actor, on `AlarmManager.shared` read there.

    private nonisolated static func askForAuthorization() async throws {
        _ = try await AlarmManager.shared.requestAuthorization()
    }

    private nonisolated static func schedule(id: UUID, at fireAt: Date, period: Period, title: String) async throws {
        _ = try await AlarmManager.shared.schedule(id: id, configuration: configuration(id: id, at: fireAt,
                                                                                        period: period, title: title))
    }

    /// A UUID from the SHA-256 of the request ID and the fire time (version 5's layout).
    nonisolated static func alarmID(_ item: PlannedNotification) -> UUID {
        let key = "\(item.id)@\(Int(item.fireAt.timeIntervalSince1970.rounded()))"
        var b = Array(SHA256.hash(data: Data(key.utf8)).prefix(16))
        b[6] = (b[6] & 0x0F) | 0x50
        b[8] = (b[8] & 0x3F) | 0x80
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
                           b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }

    private nonisolated static func configuration(id: UUID, at fireAt: Date, period: Period, title: String)
        -> AlarmManager.AlarmConfiguration<AdhkarAlarmMetadata> {
        let alert = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: title),
            stopButton: AlarmButton(text: "إيقاف", textColor: .white, systemImageName: "stop.circle"),
            secondaryButton: AlarmButton(text: "افتح الأذكار", textColor: .white, systemImageName: "book"),
            secondaryButtonBehavior: .custom)
        let attributes = AlarmAttributes(presentation: AlarmPresentation(alert: alert),
                                         metadata: AdhkarAlarmMetadata(period: period.rawValue),
                                         tintColor: Color(red: 0.16, green: 0.45, blue: 0.36))
        return AlarmManager.AlarmConfiguration(countdownDuration: nil, schedule: .fixed(fireAt),
                                               attributes: attributes,
                                               stopIntent: StopAdhkarAlarmIntent(alarmID: id.uuidString),
                                               secondaryIntent: OpenAdhkarAlarmIntent(alarmID: id.uuidString,
                                                                                      period: period.rawValue))
    }
}

/// What an adhkar alarm carries: its period.
@available(iOS 26.0, *)
struct AdhkarAlarmMetadata: AlarmMetadata {
    var period: String
}

/// «إيقاف» on a ringing alarm.
@available(iOS 26.0, *)
struct StopAdhkarAlarmIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "إيقاف"
    static let isDiscoverable = false

    @Parameter(title: "المنبّه")
    var alarmID: String

    init(alarmID: String) {
        self.alarmID = alarmID
    }

    init() {
        alarmID = ""
    }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: alarmID) { try AlarmManager.shared.stop(id: id) }
        return .result()
    }
}

/// «افتح الأذكار» on a ringing alarm: stops it and opens the app at the period's deck, as tapping its notification
/// does.
@available(iOS 26.0, *)
struct OpenAdhkarAlarmIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "افتح الأذكار"
    static let openAppWhenRun = true
    static let isDiscoverable = false

    @Parameter(title: "المنبّه")
    var alarmID: String

    @Parameter(title: "الفترة")
    var period: String

    init(alarmID: String, period: String) {
        self.alarmID = alarmID
        self.period = period
    }

    init() {
        alarmID = ""
        period = Period.morning.rawValue
    }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: alarmID) { try? AlarmManager.shared.stop(id: id) }
        let requestId = "adhkar.\(period).alarm"
        await MainActor.run {
            ReminderTaps.shared.open(ReminderPayload(ruleId: nil, requestId: requestId), deliveredAt: Date())
        }
        return .result()
    }
}
#endif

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
        let playsAdhan = ReminderTaps.shared.present(payload, deliveredAt: date)
        return Self.presentationOptions(for: payload, playsAdhan: playsAdhan)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let payload = ReminderPayload(response.notification.request.content.userInfo)
        let date = response.notification.date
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
        if let onOpen { onOpen(payload, date) } else { waiting = (payload, date) }
    }
}
