import AthkarCore
import Foundation
import UserNotifications
#if canImport(AlarmKit)
import ActivityKit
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
            // Through a Focus and the scheduled summary, where the app has the entitlement. The ring/silent switch
            // still silences it; «منبّه» rings through that on iOS 26 and later.
            content.interruptionLevel = .timeSensitive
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
/// `ReminderAlarmScheduler` on AlarmKit (iOS 26 and later). The adhkar follow-ups ring with «إيقاف» and «افتح الأذكار»,
/// the prayer reminders with «إيقاف» and «أوقات الصلاة» (or «الأذان كاملًا»), through silent mode and a Focus. An
/// alarm's ID derives from its request ID, fire time and sound, so a replan keeps an unchanged alarm and replaces a
/// moved or changed one.
@available(iOS 26.0, *)
@MainActor
final class AlarmKitReminderScheduler: ReminderAlarmScheduler {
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

    func sync(_ alarms: [PlannedNotification], adhanSound: AdhanSound) async throws {
        let wanted = Dictionary(alarms.map { (Self.alarmID($0, adhanSound: adhanSound), $0) },
                                uniquingKeysWith: { first, _ in first })
        let scheduled = try manager.alarms
        // One ringing now is left to the user's «إيقاف»: its time has passed, so no plan holds it.
        for alarm in scheduled where wanted[alarm.id] == nil && alarm.state != .alerting {
            try manager.cancel(id: alarm.id)
        }
        let held = Set(scheduled.map(\.id))
        for (id, item) in wanted where !held.contains(id) {
            switch item.target {
            case .prayer(let key):
                try await Self.schedulePrayer(id: id, at: item.fireAt, prayer: key.rawValue,
                                              title: "صلاة \(PrayerNames.name(key.prayerTime))",
                                              soundName: Self.prayerAlarmSoundName(for: item, adhanSound: adhanSound),
                                              playsAdhan: adhanSound.playsFullAdhan(for: item))
            case .adhkar(let period):
                try await Self.schedule(id: id, at: item.fireAt, period: period,
                                        title: AdhkarSessionModel.title(period))
            default:
                // Only follow-ups and prayer reminders ring (`ReminderModel.ringsAsAlarm`).
                continue
            }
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

    private nonisolated static func schedulePrayer(id: UUID, at fireAt: Date, prayer: String, title: String,
                                                   soundName: String?, playsAdhan: Bool) async throws {
        _ = try await AlarmManager.shared.schedule(
            id: id, configuration: prayerConfiguration(id: id, at: fireAt, prayer: prayer, title: title,
                                                       soundName: soundName, playsAdhan: playsAdhan))
    }

    /// A UUID from the SHA-256 of the request ID, the fire time and what the alarm rings (version 5's layout):
    /// «صوت الأذان»'s takbeer and whole-adhan flags for a prayer's alarm at the adhan, and the alert for one before it,
    /// so a replan replaces an alarm whose sound changes. A follow-up's key is the request ID and fire time alone.
    nonisolated static func alarmID(_ item: PlannedNotification, adhanSound: AdhanSound = .system) -> UUID {
        var key = "\(item.id)@\(Int(item.fireAt.timeIntervalSince1970.rounded()))"
        if adhanSound.notificationSound(for: item) == .takbeer { key += "#takbeer" }
        if adhanSound.playsFullAdhan(for: item) { key += "#adhan" }
        if isPreAdhan(item) { key += "#alert" }
        var b = Array(SHA256.hash(data: Data(key.utf8)).prefix(16))
        b[6] = (b[6] & 0x0F) | 0x50
        b[8] = (b[8] & 0x3F) | 0x80
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
                           b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }

    private nonisolated static let tint = Color(red: 0.16, green: 0.45, blue: 0.36)

    private nonisolated static func configuration(id: UUID, at fireAt: Date, period: Period, title: String)
        -> AlarmManager.AlarmConfiguration<AdhkarAlarmMetadata> {
        let alert = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: title),
            stopButton: AlarmButton(text: "إيقاف", textColor: .white, systemImageName: "stop.circle"),
            secondaryButton: AlarmButton(text: "افتح الأذكار", textColor: .white, systemImageName: "book"),
            secondaryButtonBehavior: .custom)
        let attributes = AlarmAttributes(presentation: AlarmPresentation(alert: alert),
                                         metadata: AdhkarAlarmMetadata(period: period.rawValue),
                                         tintColor: tint)
        return AlarmManager.AlarmConfiguration(countdownDuration: nil, schedule: .fixed(fireAt),
                                               attributes: attributes,
                                               stopIntent: StopAdhkarAlarmIntent(alarmID: id.uuidString),
                                               secondaryIntent: OpenAdhkarAlarmIntent(alarmID: id.uuidString,
                                                                                      period: period.rawValue))
    }

    /// The takbeer a prayer's alarm at the adhan rings: `audio/adhan-takbeer-alarm.caf`, the notification's 27 s clip
    /// in Linear PCM at 48 kHz. With the notification's IMA4 file (`adhan-takbeer.caf`, 22.05 kHz) the alarm rang the
    /// system's alarm sound instead (1.24; audio/README.md).
    nonisolated static let takbeerAlarmSound = "adhan-takbeer-alarm.caf"

    /// The soft alert a prayer's alarm before the adhan («قبل الأذان بـ…») rings: `audio/pre-adhan-alert.caf`, two
    /// pairs of 0.15 s beeps of one 740 Hz tone in Linear PCM at 48 kHz (1.5 s), synthesized by
    /// `tools/pre-adhan-alert.py`. An alert signal, not music: no melody, notes or harmony.
    nonisolated static let preAdhanAlarmSound = "pre-adhan-alert.caf"

    /// The sound file a prayer's alarm rings, or `nil` for the system's alarm sound. A reminder before the adhan
    /// («قبل الأذان بـ…») rings the soft alert whatever «صوت الأذان» says; the reminder at the adhan («عند الأذان»)
    /// rings the takbeer with «التكبير» or «الأذان كاملًا» and the system's alarm sound with «الافتراضي»; a catch-up
    /// keeps the system's alarm sound.
    nonisolated static func prayerAlarmSoundName(for item: PlannedNotification, adhanSound: AdhanSound) -> String? {
        if adhanSound.notificationSound(for: item) == .takbeer { return takbeerAlarmSound }
        return isPreAdhan(item) ? preAdhanAlarmSound : nil
    }

    /// A prayer reminder planned before its adhan (a negative offset), not caught up late.
    private nonisolated static func isPreAdhan(_ item: PlannedNotification) -> Bool {
        guard case .prayer = item.target else { return false }
        return item.offsetMinutes < 0 && !item.isCatchUp
    }

    /// A prayer's alarm: the takbeer (`adhan-takbeer-alarm.caf`) with «التكبير» or «الأذان كاملًا» at the adhan, the
    /// alert (`pre-adhan-alert.caf`) before the adhan, the system's alarm sound otherwise. With «الأذان كاملًا» its
    /// second button opens the app and plays the whole adhan, as tapping the notification does.
    private nonisolated static func prayerConfiguration(id: UUID, at fireAt: Date, prayer: String, title: String,
                                                        soundName: String?, playsAdhan: Bool)
        -> AlarmManager.AlarmConfiguration<PrayerAlarmMetadata> {
        let secondary = playsAdhan
            ? AlarmButton(text: "الأذان كاملًا", textColor: .white, systemImageName: "speaker.wave.2")
            : AlarmButton(text: "أوقات الصلاة", textColor: .white, systemImageName: "clock")
        let alert = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: title),
            stopButton: AlarmButton(text: "إيقاف", textColor: .white, systemImageName: "stop.circle"),
            secondaryButton: secondary,
            secondaryButtonBehavior: .custom)
        let attributes = AlarmAttributes(presentation: AlarmPresentation(alert: alert),
                                         metadata: PrayerAlarmMetadata(prayer: prayer),
                                         tintColor: tint)
        let sound: AlertConfiguration.AlertSound = soundName.map { AlertConfiguration.AlertSound.named($0) } ?? .default
        return AlarmManager.AlarmConfiguration(countdownDuration: nil, schedule: .fixed(fireAt),
                                               attributes: attributes,
                                               stopIntent: StopAdhkarAlarmIntent(alarmID: id.uuidString),
                                               secondaryIntent: OpenPrayerAlarmIntent(alarmID: id.uuidString,
                                                                                      prayer: prayer,
                                                                                      playsAdhan: playsAdhan),
                                               sound: sound)
    }
}

/// What an adhkar alarm carries: its period.
@available(iOS 26.0, *)
struct AdhkarAlarmMetadata: AlarmMetadata {
    var period: String
}

/// What a prayer's alarm carries: its prayer (`ReminderRule.PrayerKey`).
@available(iOS 26.0, *)
struct PrayerAlarmMetadata: AlarmMetadata {
    var prayer: String
}

/// «إيقاف» on a ringing alarm, an adhkar follow-up's or a prayer's.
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

/// «أوقات الصلاة» or «الأذان كاملًا» on a prayer's ringing alarm: stops it and opens the app at أوقات الصلاة, as tapping
/// its notification does; with «الأذان كاملًا» the whole adhan plays from the beginning.
@available(iOS 26.0, *)
struct OpenPrayerAlarmIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "أوقات الصلاة"
    static let openAppWhenRun = true
    static let isDiscoverable = false

    @Parameter(title: "المنبّه")
    var alarmID: String

    @Parameter(title: "الصلاة")
    var prayer: String

    @Parameter(title: "الأذان كاملًا")
    var playsAdhan: Bool

    init(alarmID: String, prayer: String, playsAdhan: Bool) {
        self.alarmID = alarmID
        self.prayer = prayer
        self.playsAdhan = playsAdhan
    }

    init() {
        alarmID = ""
        prayer = ReminderRule.PrayerKey.fajr.rawValue
        playsAdhan = false
    }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: alarmID) { try? AlarmManager.shared.stop(id: id) }
        let payload = ReminderPayload(ruleId: nil, requestId: "prayer.\(prayer).alarm", playsAdhan: playsAdhan)
        await MainActor.run {
            ReminderTaps.shared.open(payload, deliveredAt: Date())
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
