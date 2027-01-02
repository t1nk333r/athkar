import AthkarCore
import SwiftUI
import UserNotifications

@main
struct AthkarApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var launch: Result<AppModel, any Error>

    init() {
        let launch = Result { try AppModel.launch() }
        _launch = State(initialValue: launch)
        if case let .success(app) = launch {
            app.reminders.refreshScheduler = AppRefreshScheduler()
            // «منبّه» for the follow-ups and the prayers: AlarmKit, iOS 26 and later.
            #if canImport(AlarmKit)
            if #available(iOS 26.0, *) { app.reminders.alarms = AlarmKitReminderScheduler() }
            #endif
            // «عدّاد الصلاة»: Live Activities scheduled ahead, iOS 26 and later.
            #if canImport(ActivityKit)
            if #available(iOS 26.0, *) { app.prayer.activities = ActivityKitPrayerScheduler() }
            #endif
        }
        let center = UNUserNotificationCenter.current()
        // No actions: the prayer category that carried «سجّل الصلاة» is cleared from earlier versions.
        center.setNotificationCategories([])
        // Before launch finishes, so the tap that opens the app is delivered (NATIVE_APP_PLAN.md §7.5).
        center.delegate = ReminderNotificationDelegate.shared
    }

    var body: some Scene {
        let app = try? launch.get()
        WindowGroup {
            Group {
                switch launch {
                case let .success(app):
                    RootView(app: app)
                case let .failure(error):
                    LaunchFailureView(error: error)
                }
            }
            .environment(\.layoutDirection, .rightToLeft)
            .environment(\.locale, Locale(identifier: "ar"))
        }
        // The opportunistic refresh (NATIVE_APP_PLAN.md §7.5): it asks for the next one, then replans. The lock-screen
        // widget's days ahead are filled again too.
        .backgroundTask(.appRefresh(ReminderModel.refreshTaskIdentifier)) {
            await app?.prayer.publishWidget()
            // The finished Live Activities end before iOS suspends the app.
            await app?.prayer.activityTask?.value
            await app?.reminders.runBackgroundRefresh()
        }
    }
}

/// Applies the theme and runs the day rollover (NATIVE_APP_PLAN.md §6.3): on `NSCalendarDayChanged` (local
/// midnight while the app runs), on a clock or time-zone change, and whenever the app comes to the foreground.
/// The same events, and anything the reminder plan depends on, replan the reminders (§7.5) and fill the lock-screen
/// widget's days ahead.
private struct RootView: View {
    let app: AppModel

    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        RootTabView(app: app)
            .preferredColorScheme(Self.colorScheme(app.settings.theme))
            .task {
                ReminderTaps.shared.attach(
                    onShown: { payload, date in
                        app.reminders.markShown(payload, localDate: SessionCalendar.localDate(of: date,
                                                                                               in: app.prayer.zone))
                    },
                    onOpen: { payload, date in app.open(payload, deliveredAt: date) },
                    onAdhan: { payload in app.playAdhan(for: payload) })
                app.reminders.replan()
            }
            .task {
                // A home-screen quick action, the one that launched the app included (spec/routes.md).
                QuickActions.shared.attach { route in app.open(route) }
            }
            // A transfer code or backup file opened in the app: «استيراد من تطبيق الويب» shows its review. An
            // `athkar://` URL opens its route.
            .onOpenURL { url in app.open(url: url) }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    refresh()
                    // After the rollover, so a new day's decks decide.
                    app.turnToCurrentPeriod()
                }
                // iOS may then run a refresh while the app is not opened; it decides when.
                if phase == .background {
                    app.didEnterBackground()
                    app.reminders.scheduleBackgroundRefresh()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) {
                _ in refresh()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) {
                _ in refresh()
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange).receive(on: RunLoop.main)) {
                _ in refresh()
            }
            .onChange(of: app.prayer.location) { app.reminders.replan() }
            .onChange(of: app.prayer.settings) { app.reminders.replan() }
            .onChange(of: app.adhkar.isComplete(.morning)) { app.reminders.replan() }
            .onChange(of: app.adhkar.isComplete(.evening)) { app.reminders.replan() }
            // The widgets' adhkar follow each adhkar completed or reset.
            .onChange(of: app.adhkar.widgetProgress) { app.prayer.publishWidget() }
    }

    private func refresh() {
        app.ensureCurrentDay()
        app.prayer.publishWidget()
        app.reminders.replan()
    }

    private static func colorScheme(_ theme: Theme) -> ColorScheme? {
        switch theme {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Shown only if the database or the bundled content cannot be opened.
private struct LaunchFailureView: View {
    let error: any Error

    var body: some View {
        VStack(spacing: 12) {
            Text("تعذّر فتح بيانات التطبيق").font(.title3.weight(.bold))
            Text(error.localizedDescription).font(.footnote).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .padding()
    }
}
