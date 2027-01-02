import AthkarCore
import Foundation
#if canImport(ActivityKit)
import ActivityKit
import UIKit
import WidgetKit
#endif

/// The prayers' Live Activities, «عدّاد الصلاة» (iOS 26 and later): `ActivityKitPrayerScheduler` in the app, a recorder in
/// the tests.
@MainActor
protocol PrayerActivityScheduler: AnyObject {
    /// Whether the system's «الأنشطة المباشرة» is on for the app.
    var isAllowed: Bool { get }
    /// Leaves `wanted` scheduled or on screen, as far as iOS allows, and ends every other one. Returns what iOS holds
    /// afterwards, by adhan.
    func sync(_ wanted: [PrayerActivityItem], now: Date) async -> [PrayerActivityItem]
}

#if canImport(ActivityKit)
/// `PrayerActivityScheduler` on ActivityKit. From iOS 26 an activity can be scheduled, and iOS shows it at its time
/// with the app closed. It can only be scheduled while the app is in the foreground, and there is no scheduled end: the
/// app ends the finished ones when it is opened or refreshes in the background, and the widgets do when they read their
/// timelines (`PrayerTimelineProvider`).
@available(iOS 26.0, *)
@MainActor
final class ActivityKitPrayerScheduler: PrayerActivityScheduler {
    /// Half a second of silence (audio/README.md). A scheduled activity must carry an alert, and this one should not
    /// sound beside the prayer's own reminder.
    nonisolated static let silentSound = "silence.caf"
    /// The keys of the activities requested (``PrayerActivityItem/key``): one swiped away does not come back. Kept in
    /// `UserDefaults`, as the diagnostics times are, so it never reaches a backup.
    private static let requestedKey = "prayerActivity.requested"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var isAllowed: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    func sync(_ wanted: [PrayerActivityItem], now: Date) async -> [PrayerActivityItem] {
        let canStart = UIApplication.shared.applicationState != .background
        var requested = Set(defaults.stringArray(forKey: Self.requestedKey) ?? [])
        let change = PrayerActivityChange(held: PrayerActivities.held(), wanted: wanted, requested: requested,
                                          now: now, canStart: canStart)
        // First, so they no longer count toward iOS's limit.
        if !change.end.isEmpty { await PrayerActivities.end(change.end) }
        if canStart, isAllowed {
            for item in change.request {
                // Not reported: iOS refuses one over its limit, or when the app has just left the screen. The screen
                // says up to which prayer they are scheduled.
                guard (try? Self.request(item, now: now)) != nil else { break }
                requested.insert(item.key)
            }
        }
        if canStart {
            defaults.set(requested.intersection(wanted.map(\.key)).sorted(), forKey: Self.requestedKey)
        }
        if !change.end.isEmpty || !change.request.isEmpty {
            // The widgets read again when the next activity ends.
            WidgetCenter.shared.reloadAllTimelines()
        }
        return PrayerActivities.held().map(\.item)
    }

    /// Schedules `item`, or starts it at once when its time has come.
    private static func request(_ item: PrayerActivityItem, now: Date) throws {
        let attributes = PrayerActivityAttributes(item: item)
        let content = ActivityContent(state: PrayerActivityAttributes.ContentState(),
                                      staleDate: item.staleDate(startingAt: max(now, item.start)),
                                      relevanceScore: item.relevance)
        if item.start > now {
            let alert = AlertConfiguration(title: LocalizedStringResource(stringLiteral: alertTitle(item)),
                                           body: LocalizedStringResource(stringLiteral: alertBody(item)),
                                           sound: .named(silentSound))
            _ = try Activity<PrayerActivityAttributes>.request(attributes: attributes, content: content, pushType: nil,
                                                               style: .standard, alertConfiguration: alert,
                                                               start: item.start)
        } else {
            _ = try Activity<PrayerActivityAttributes>.request(attributes: attributes, content: content, pushType: nil)
        }
    }

    /// Shown on Apple Watch; the iPhone shows the activity itself.
    private static func alertTitle(_ item: PrayerActivityItem) -> String { "صلاة \(PrayerNames.name(item.prayer))" }

    private static func alertBody(_ item: PrayerActivityItem) -> String {
        let minutes = Int((item.adhan.timeIntervalSince(item.start) / 60).rounded())
        return ReminderModel.prayerBody(PrayerNames.name(item.prayer), offsetMinutes: -minutes)
    }
}
#endif
