import AthkarCore
import SwiftUI
import UserNotifications

/// «التشخيص» in الإعدادات: the reminder counts and times, the permission, and the bundled content and app versions.
struct DiagnosticsView: View {
    let app: AppModel

    var body: some View {
        let report = DiagnosticsReport(diagnostics: app.reminders.diagnostics,
                                       authorization: app.reminders.authorization, zone: app.prayer.zone,
                                       contentVersions: app.contentVersions,
                                       info: Bundle.main.infoDictionary ?? [:])
        List {
            // For the App Review recording only (test/adhan-in-a-minute): never merged.
            PageSection("تجربة الأذان") {
                Button("تذكير بالظهر بعد دقيقة") { Task { await scheduleAdhanTest() } }
                    .disabled(app.prayer.adhanSound != .full)
                Button("تشغيل الأذان الآن") {
                    AdhanTrace.log("button: play now")
                    app.adhan.play()
                    AdhanTrace.log("button: playing=\(app.adhan.isPlaying)")
                    trace = AdhanTrace.lines
                }
                if let adhanTest { Text(adhanTest) }
                ForEach(Array(trace.enumerated()), id: \.offset) { Text($0.element).font(.caption.monospaced()) }
                    .environment(\.layoutDirection, .leftToRight)
                Button("مسح السجل") {
                    AdhanTrace.clear()
                    trace = []
                }
            } footer: {
                Text("يتطلّب «الأذان كاملًا» في «صوت الأذان». افتح التنبيه حين يصل.")
            }
            PageSection("التذكيرات") {
                rows(report.reminders)
            } footer: {
                Text("يقرّر iOS متى يجري التحديث في الخلفية، وقد لا يجريه إذا قلّ استخدام التطبيق.")
            }
            PageSection("المحتوى") { rows(report.content) }
            PageSection {
                rows(report.app)
            } footer: {
                Text("تعرض هذه الصفحة أعدادًا وأوقاتًا وإصدارات فقط، دون شيء من أذكارك أو صلواتك، فيمكن مشاركتها عند الإبلاغ عن مشكلة.")
            }
        }
        .pageList()
        .navigationTitle("التشخيص")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            trace = AdhanTrace.lines
            await app.reminders.refreshDiagnostics()
        }
    }

    @State private var adhanTest: String?
    @State private var trace: [String] = []

    /// A Dhuhr reminder at its adhan with «الأذان كاملًا», as the planner makes it, a minute from now. Its request ID is
    /// outside the planner's prefixes, so a replan neither removes it nor records it as shown.
    private func scheduleAdhanTest() async {
        let center = UNUserNotificationCenter.current()
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        let settings = await center.notificationSettings()
        AdhanTrace.log("schedule: auth=\(settings.authorizationStatus.rawValue) sound=\(settings.soundSetting.rawValue) alert=\(settings.alertSetting.rawValue)")
        let content = UNMutableNotificationContent()
        content.title = "صلاة الظهر"
        content.body = "حان وقت صلاة الظهر."
        content.sound = UNNotificationSound(named: ReminderModel.takbeerSound)
        content.threadIdentifier = "prayer"
        content.userInfo = [ReminderModel.ruleIdKey: "prayer_dhuhr", ReminderModel.targetKey: "prayer.dhuhr.review",
                            ReminderModel.adhanKey: true]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 60, repeats: false)
        do {
            try await center.add(UNNotificationRequest(identifier: "review.adhan", content: content, trigger: trigger))
            adhanTest = "يصل التذكير بعد دقيقة."
        } catch {
            adhanTest = error.localizedDescription
        }
    }

    private func rows(_ rows: [DiagnosticsReport.Row]) -> some View {
        ForEach(rows) { row in
            LabeledContent(row.title, value: row.value)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(row.title)
                .accessibilityValue(row.value)
                .accessibilityIdentifier("diagnostics.\(row.id)")
        }
    }
}

/// The recording build's log of the adhan's path, kept in the user defaults so a cold launch keeps it.
enum AdhanTrace {
    private static let key = "review.adhanTrace"

    nonisolated static func log(_ line: String) {
        let time = Date().formatted(.dateTime.hour().minute().second())
        let lines = (UserDefaults.standard.stringArray(forKey: key) ?? []) + ["\(time) \(line)"]
        UserDefaults.standard.set(Array(lines.suffix(40)), forKey: key)
    }

    nonisolated static var lines: [String] { UserDefaults.standard.stringArray(forKey: key) ?? [] }

    nonisolated static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}
