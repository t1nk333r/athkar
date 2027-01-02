import AthkarCore
import SwiftUI
import UIKit

/// «التذكيرات المرتبطة بالصلاة» in الإعدادات: the athkar PWA's two toggles, fajr + 60 and asr + 60, with today's times,
/// and, while either is on, «إعادة التذكير».
struct AdhkarReminderSection: View {
    let app: AppModel

    @Environment(\.palette) private var palette

    var body: some View {
        Group {
            PageSection("التذكيرات المرتبطة بالصلاة") {
                toggle(.morning, note: "بعد الفجر بساعة", prayer: .fajr)
                toggle(.evening, note: "بعد العصر بساعة", prayer: .asr)
            } footer: {
                ReminderStatusNote(reminders: app.reminders, hasLocation: app.prayer.location != nil,
                                   enabled: app.reminders.isEnabled(.morning) || app.reminders.isEnabled(.evening))
            }
            if app.reminders.isEnabled(.morning) || app.reminders.isEnabled(.evening) {
                AdhkarFollowUpSection(reminders: app.reminders, prayer: app.prayer)
            }
        }
        .task { await app.reminders.refreshAuthorization() }
    }

    private func toggle(_ period: Period, note: String, prayer: PrayerTime) -> some View {
        let today = app.prayer.schedule(dayOffset: 0)
        let time = (prayer == .asr && today?.asrClamped == true) ? nil : today?[prayer]
        let detail = time.map { "\(note) · \(ArabicFormat.time($0.addingTimeInterval(3600), in: app.prayer.zone))" }
        return Toggle(isOn: Binding(get: { app.reminders.isEnabled(period) }, set: { enabled in
            Task { await app.reminders.setAdhkar(period, enabled: enabled) }
        })) {
            VStack(alignment: .leading, spacing: 3) {
                Text(AdhkarSessionModel.title(period)).font(.body.weight(.semibold))
                    .foregroundStyle(palette.textPrimary)
                Text(detail ?? note).font(.footnote).foregroundStyle(palette.textSecondary)
            }
        }
        .accessibilityIdentifier("settings.reminder.\(period.rawValue)")
    }
}

/// «إعادة التذكير»: how many times an adhkar reminder comes again while its period is not complete, how far apart, and,
/// on iOS 26 and later, «منبّه», which rings them as alarms (``AdhkarFollowUps``).
struct AdhkarFollowUpSection: View {
    let reminders: ReminderModel
    let prayer: PrayerTimesModel

    @Environment(\.palette) private var palette

    var body: some View {
        let followUps = prayer.adhkarFollowUps
        PageSection("إعادة التذكير") {
            Picker(selection: Binding(get: { followUps.count }, set: { count in update { $0.count = count } })) {
                Text("بلا إعادة").tag(0)
                ForEach(AdhkarFollowUps.counts, id: \.self) { count in
                    Text(Self.countLabel(count)).tag(count)
                }
            } label: {
                Text("إن لم تُكملها").font(.body.weight(.semibold)).foregroundStyle(palette.textPrimary)
            }
            .accessibilityIdentifier("settings.followUps.count")
            if followUps.isEnabled {
                Picker(selection: Binding(get: { followUps.interval }, set: { interval in
                    update { $0.interval = interval }
                })) {
                    ForEach(AdhkarFollowUps.intervals, id: \.self) { interval in
                        Text(Self.intervalLabel(interval)).tag(interval)
                    }
                } label: {
                    Text("المدة بينها").foregroundStyle(palette.textSecondary)
                }
                .accessibilityIdentifier("settings.followUps.interval")
                if reminders.alarmAuthorization != nil {
                    Toggle(isOn: Binding(get: { followUps.alarm }, set: { alarm in update { $0.alarm = alarm } })) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("منبّه").font(.body.weight(.semibold)).foregroundStyle(palette.textPrimary)
                            Text("ترنّ الإعادة منبّهًا ولو كان الجهاز صامتًا")
                                .font(.footnote).foregroundStyle(palette.textSecondary)
                        }
                    }
                    .accessibilityIdentifier("settings.followUps.alarm")
                }
            }
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text(footer(followUps))
                if followUps.isEnabled, followUps.alarm, reminders.alarmAuthorization == .denied,
                   let url = URL(string: UIApplication.openSettingsURLString) {
                    Link("فتح إعدادات التطبيق", destination: url)
                        .font(.footnote.weight(.semibold))
                        .accessibilityIdentifier("settings.followUps.openSettings")
                }
            }
        }
    }

    private func footer(_ followUps: AdhkarFollowUps) -> String {
        let base = "إذا لم تُكمل أذكار الفترة بعد تذكيرها، يُعاد التذكير بالعدد والمدة اللذين تختارهما، ويتوقف حين تُكملها. لا تتجاوز إعادة أذكار الصباح وقت العصر، ولا إعادة أذكار المساء الساعة الثانية عشرة ليلًا."
        guard followUps.isEnabled else { return base }
        if followUps.alarm, reminders.alarmAuthorization == .allowed {
            return base + " ترنّ منبّهًا فيه «إيقاف» و«افتح الأذكار»."
        }
        let notice = " تصل تنبيهًا حساسًا للوقت يظهر ولو كان وضع التركيز مفعّلًا، ما لم توقف ذلك من إعدادات الإشعارات."
        if followUps.alarm, reminders.alarmAuthorization == .denied {
            return base + notice + " المنبّهات غير مسموح بها لهذا التطبيق، فاسمح بها من الإعدادات لترنّ الإعادة."
        }
        return base + notice
    }

    /// A changed choice is stored, then the pending reminders are planned again with it. Turning «منبّه» on asks for
    /// AlarmKit's permission first.
    private func update(_ change: (inout AdhkarFollowUps) -> Void) {
        var next = prayer.adhkarFollowUps
        change(&next)
        guard next != prayer.adhkarFollowUps, prayer.setAdhkarFollowUps(next) else { return }
        Task {
            if next.isEnabled, next.alarm { await reminders.requestAlarmPermission() }
            reminders.replan()
        }
    }

    /// «مرة واحدة»، «مرتان»، «٣ مرات».
    static func countLabel(_ count: Int) -> String {
        switch count {
        case 1: "مرة واحدة"
        case 2: "مرتان"
        case 3...10: "\(ArabicFormat.number(count)) مرات"
        default: "\(ArabicFormat.number(count)) مرة"
        }
    }

    /// «١٥ دقيقة»، «ساعة»، «ساعة ونصف»، «ساعتان».
    static func intervalLabel(_ minutes: Int) -> String {
        switch minutes {
        case 60: "ساعة"
        case 90: "ساعة ونصف"
        case 120: "ساعتان"
        default: ReminderModel.minutesLabel(minutes)
        }
    }
}

/// «تنبيهات الصلاة»: a reminder per prayer, at the adhan or a few minutes before it, the sound of the reminders at the
/// adhan, on iOS 26 and later «منبّه», which rings them as alarms, and «عدّاد الصلاة», a Live Activity, and the reminders
/// before the yellowing and midnight, as cards on the page (``PageSection``), like الإعدادات.
struct PrayerRemindersView: View {
    let reminders: ReminderModel
    let prayer: PrayerTimesModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette

    private static let keys: [ReminderRule.PrayerKey] = [.fajr, .dhuhr, .asr, .maghrib, .isha]
    private static let offsets = [0, -5, -10, -15, -30]

    var body: some View {
        NavigationStack {
            List {
                PageSection("الصلوات") {
                    ForEach(Self.keys, id: \.self) { key in
                        row(key)
                    }
                }
                PageSection("صوت الأذان") {
                    Picker("صوت الأذان", selection: Binding(get: { prayer.adhanSound }, set: { setAdhanSound($0) })) {
                        ForEach(AdhanSound.allCases, id: \.self) { sound in
                            Text(Self.adhanLabel(sound)).foregroundStyle(palette.textPrimary).tag(sound)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    .accessibilityIdentifier("prayer.reminders.adhanSound")
                } footer: {
                    Text("بصوت الشيخ ناصر القطامي، في تنبيه «عند الأذان» وحده، وتبقى سائر التنبيهات بصوت الجهاز. وإن جعلت تنبيه الصلاة «قبل الأذان» جاءك معه تنبيه ثانٍ عند الأذان بهذا الصوت، وفي «منبّه» يرنّ تنبيه «قبل الأذان» بنغمة لطيفة. لا يتجاوز صوت الإشعار ٣٠ ثانية، فيُسمع فيه التكبير، ويُرفع الأذان كاملًا إذا فتحت التنبيه أو وصل والتطبيق مفتوح. في الفجر يُكتفى بالتكبير لأن التسجيل بلا «الصلاة خير من النوم».")
                }
                if reminders.alarmAuthorization != nil {
                    alarmSection
                }
                if prayer.activitiesAllowed != nil {
                    activitySection
                }
                PageSection("خروج الوقت") {
                    ForEach(ExitReminders.Kind.allCases, id: \.self) { kind in exitRow(kind) }
                } footer: {
                    Text("اصفرار الشمس تقدير، وبه يخرج وقت العصر المختار، ولا يُحسب على المذهب الحنفي. منتصف الليل بين المغرب والفجر، وبه يخرج وقت العشاء المختار.")
                }
                Section {
                } footer: {
                    ReminderStatusNote(reminders: reminders, hasLocation: prayer.location != nil,
                                       enabled: Self.keys.contains { reminders.prayerRule($0)?.enabled == true }
                                           || prayer.exitReminders.anyEnabled)
                        .font(.footnote)
                        .foregroundStyle(palette.textSecondary)
                }
            }
            .pageList()
            .navigationTitle("تنبيهات الصلاة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                        .accessibilityIdentifier("prayer.reminders.done")
                }
            }
            .task { await reminders.refreshAuthorization() }
        }
        .tint(palette.accentStrong)
    }

    @ViewBuilder
    private func row(_ key: ReminderRule.PrayerKey) -> some View {
        let rule = reminders.prayerRule(key)
        let enabled = rule?.enabled ?? false
        let offset = rule?.offsetMinutes ?? 0
        Toggle(isOn: Binding(get: { enabled }, set: { value in
            Task { await reminders.setPrayer(key, enabled: value, offsetMinutes: offset) }
        })) {
            Text("صلاة \(PrayerNames.name(key.prayerTime))").font(.body.weight(.semibold))
                .foregroundStyle(palette.textPrimary)
        }
        .accessibilityIdentifier("prayer.reminder.\(key.rawValue)")
        if enabled {
            Picker(selection: Binding(get: { offset }, set: { value in
                Task { await reminders.setPrayer(key, enabled: true, offsetMinutes: value) }
            })) {
                ForEach(Self.offsets, id: \.self) { minutes in
                    Text(Self.offsetLabel(minutes)).tag(minutes)
                }
            } label: {
                Text("موعد التنبيه").foregroundStyle(palette.textSecondary)
            }
            .accessibilityIdentifier("prayer.reminder.\(key.rawValue).offset")
        }
    }

    /// «منبّه» (iOS 26 and later): every prayer reminder turned on rings as an alarm.
    private var alarmSection: some View {
        PageSection("المنبّه") {
            Toggle(isOn: Binding(get: { prayer.prayerAlarm }, set: { setPrayerAlarm($0) })) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("منبّه").font(.body.weight(.semibold)).foregroundStyle(palette.textPrimary)
                    Text("ترنّ تنبيهات الصلاة منبّهًا ولو كان الجهاز صامتًا")
                        .font(.footnote).foregroundStyle(palette.textSecondary)
                }
            }
            .accessibilityIdentifier("prayer.reminders.alarm")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text(alarmFooter)
                if prayer.prayerAlarm, reminders.alarmAuthorization == .denied,
                   let url = URL(string: UIApplication.openSettingsURLString) {
                    Link("فتح إعدادات التطبيق", destination: url)
                        .font(.footnote.weight(.semibold))
                        .accessibilityIdentifier("prayer.reminders.alarm.openSettings")
                }
            }
        }
    }

    private var alarmFooter: String {
        let base = "يرنّ تنبيه كل صلاة مفعّلة منبّهًا في موعده ولو كان الجهاز صامتًا أو وضع التركيز مفعّلًا، فيه «إيقاف» و«أوقات الصلاة». يرنّ تنبيه «عند الأذان» بالتكبير إن اخترته أو الأذان كاملًا في «صوت الأذان»، ويرنّ تنبيه «قبل الأذان» بنغمة لطيفة، ومع «الأذان كاملًا» يرفع زرّه الثاني الأذان في التطبيق."
        guard prayer.prayerAlarm, reminders.alarmAuthorization == .denied else { return base }
        return base + " المنبّهات غير مسموح بها لهذا التطبيق، فتصل التنبيهات إشعارات حتى تسمح بها من الإعدادات."
    }

    /// «عدّاد الصلاة» (iOS 26 and later): a Live Activity before each adhan, until the iqama.
    private var activitySection: some View {
        PageSection("عدّاد الصلاة") {
            Toggle(isOn: Binding(get: { prayer.activityLead > 0 }, set: { on in
                prayer.setActivityLead(on ? PrayerActivityItem.defaultLead : 0)
            })) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("عدّاد الصلاة").font(.body.weight(.semibold)).foregroundStyle(palette.textPrimary)
                    Text("الوقت الباقي على الأذان ثم الإقامة، على شاشة القفل والجزيرة التفاعلية")
                        .font(.footnote).foregroundStyle(palette.textSecondary)
                }
            }
            .accessibilityIdentifier("prayer.activity")
            if prayer.activityLead > 0 {
                Picker(selection: Binding(get: { prayer.activityLead }, set: { prayer.setActivityLead($0) })) {
                    ForEach(PrayerActivityItem.leads, id: \.self) { lead in
                        Text("قبل الأذان بـ\(ReminderModel.minutesLabel(lead))").tag(lead)
                    }
                } label: {
                    Text("موعد الظهور").foregroundStyle(palette.textSecondary)
                }
                .accessibilityIdentifier("prayer.activity.lead")
            }
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text(activityFooter)
                if prayer.activityLead > 0, prayer.activitiesAllowed == false,
                   let url = URL(string: UIApplication.openSettingsURLString) {
                    Link("فتح إعدادات التطبيق", destination: url)
                        .font(.footnote.weight(.semibold))
                        .accessibilityIdentifier("prayer.activity.openSettings")
                }
            }
        }
    }

    private var activityFooter: String {
        let base = "يظهر بلا صوت قبل أذان كل صلاة، ثم يعدّ إلى إقامتها. يُضبط للصلوات الخمس القادمة كلما فتحت التطبيق. ليختفي بعد الإقامة دون أن تفتح التطبيق، أضف إحدى أدوات التطبيق إلى شاشتك."
        guard prayer.activityLead > 0 else { return base }
        if prayer.activitiesAllowed == false {
            return base + " «الأنشطة المباشرة» متوقفة لهذا التطبيق، فاسمح بها من الإعدادات ليظهر العدّاد."
        }
        guard let last = prayer.heldActivities.last else { return base }
        let time = ArabicFormat.time(last.adhan, in: prayer.zone)
        return base + " مضبوط الآن حتى صلاة \(PrayerNames.name(last.prayer)) \(time)."
    }

    /// A changed choice is stored, then the pending reminders are planned again with it. Turning it on asks for
    /// AlarmKit's permission first.
    private func setPrayerAlarm(_ on: Bool) {
        guard on != prayer.prayerAlarm, prayer.setPrayerAlarm(on) else { return }
        Task {
            if on { await reminders.requestAlarmPermission() }
            reminders.replan()
        }
    }

    @ViewBuilder
    private func exitRow(_ kind: ExitReminders.Kind) -> some View {
        let minutes = prayer.exitReminders[kind]
        Toggle(isOn: Binding(get: { minutes != nil }, set: { value in
            setExit(kind, minutes: value ? Self.defaultLead(kind) : nil)
        })) {
            Text(Self.exitLabel(kind)).font(.body.weight(.semibold))
                .foregroundStyle(palette.textPrimary)
        }
        .accessibilityIdentifier("prayer.reminder.exit.\(kind.rawValue)")
        if let minutes {
            Picker(selection: Binding(get: { minutes }, set: { setExit(kind, minutes: $0) })) {
                ForEach(ExitReminders.leads, id: \.self) { lead in
                    Text("قبله بـ\(ReminderModel.minutesLabel(lead))").tag(lead)
                }
            } label: {
                Text("موعد التنبيه").foregroundStyle(palette.textSecondary)
            }
            .accessibilityIdentifier("prayer.reminder.exit.\(kind.rawValue).offset")
        }
    }

    private func setExit(_ kind: ExitReminders.Kind, minutes: Int?) {
        guard prayer.setExitReminder(kind, minutes: minutes) else { return }
        Task {
            if minutes != nil { await reminders.requestPermission() }
            reminders.replan()
        }
    }

    /// A changed choice is stored, then the pending reminders are planned again with it.
    private func setAdhanSound(_ sound: AdhanSound) {
        guard sound != prayer.adhanSound, prayer.setAdhanSound(sound) else { return }
        reminders.replan()
    }

    static func adhanLabel(_ sound: AdhanSound) -> String {
        switch sound {
        case .system: "الافتراضي"
        case .takbeer: "التكبير — ناصر القطامي"
        case .full: "الأذان كاملًا — ناصر القطامي"
        }
    }

    static func exitLabel(_ kind: ExitReminders.Kind) -> String {
        switch kind {
        case .asr: "قبل اصفرار الشمس"
        case .midnight: "قبل منتصف الليل"
        }
    }

    /// The minutes a reminder starts with when turned on.
    static func defaultLead(_ kind: ExitReminders.Kind) -> Int {
        switch kind {
        case .asr: 15
        case .midnight: 30
        }
    }

    static func offsetLabel(_ minutes: Int) -> String {
        minutes == 0 ? "عند الأذان" : "قبل الأذان بـ\(ReminderModel.minutesLabel(-minutes))"
    }
}

/// The PWA's `reminder-status` note, for iOS: what keeps reminders from being delivered, if anything.
struct ReminderStatusNote: View {
    let reminders: ReminderModel
    let hasLocation: Bool
    let enabled: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(message)
            if enabled, reminders.authorization == .denied,
               let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                Link("فتح إعدادات الإشعارات", destination: url)
                    .font(.footnote.weight(.semibold))
                    .accessibilityIdentifier("reminders.openSettings")
            }
        }
        .accessibilityIdentifier("reminders.status")
    }

    /// «اليوم ٥:٥٥ ص»، «غدًا ٤:٤٥ م»، or the weekday beyond that.
    private static func when(_ date: Date) -> String {
        let time = ArabicFormat.time(date)
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "اليوم \(time)" }
        if calendar.isDateInTomorrow(date) { return "غدًا \(time)" }
        return date.formatted(Date.FormatStyle(locale: Locale(identifier: "ar")).weekday(.wide)) + " " + time
    }

    private var message: String {
        if !hasLocation { return "حدّد الموقع في «أوقات الصلاة» لحساب المواعيد محليًا دون إرسال موقعك." }
        if !enabled { return "التذكيرات متوقفة، وإعداداتها محفوظة على هذا الجهاز." }
        switch reminders.authorization {
        case .denied: return "الإشعارات غير مسموح بها لهذا التطبيق. اسمح بها من الإعدادات لتصلك التذكيرات."
        case .notDetermined: return "سيُطلب إذن الإشعارات عند تشغيل أول تذكير."
        case .allowed:
            let base = "يحسب التطبيق المواعيد على جهازك، وتصل التذكيرات ولو كان التطبيق مغلقًا. يجدولها لسبعة أيام قادمة، ويجدول ما بعدها عند فتحه."
            guard let next = reminders.nextPending else { return base }
            return base + " التذكير القادم: \(next.title) \(Self.when(next.fireAt))."
        }
    }
}

/// While the whole adhan plays (``AdhanPlayer``): what plays, and «إيقاف».
struct AdhanBar: View {
    let player: AdhanPlayer

    @Environment(\.palette) private var palette

    var body: some View {
        if player.isPlaying {
            HStack(spacing: 12) {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.body.weight(.medium))
                    .foregroundStyle(palette.accentStrong)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("الأذان").font(.body.weight(.semibold)).foregroundStyle(palette.textPrimary)
                    Text("بصوت الشيخ ناصر القطامي").font(.footnote).foregroundStyle(palette.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                Button { player.stop() } label: {
                    Text("إيقاف")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(palette.onAccent)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(palette.accent))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("adhan.stop")
            }
            .padding(.leading, 14)
            .padding(.trailing, 8)
            .padding(.vertical, 8)
            .background(Corner.box.fill(palette.surface))
            .overlay(Corner.box.stroke(palette.border))
            .padding(.horizontal, 13)
            .padding(.vertical, 6)
            .transition(.move(edge: .top).combined(with: .opacity))
            .accessibilityIdentifier("adhan.bar")
        }
    }
}

extension View {
    /// ``AdhanBar`` across the top while the whole adhan plays, so «إيقاف» is in reach wherever the user is. The root
    /// takes it around the tab bar, and every sheet around its own root, the screens it pushes included; a sheet
    /// covers the root's. The player goes into the environment, where a view that presents a sheet reads it
    /// (`@Environment(AdhanPlayer.self)`) and hands it to the sheet.
    func adhanBar(_ player: AdhanPlayer?) -> some View {
        modifier(AdhanBarInset(player: player))
    }
}

private struct AdhanBarInset: ViewModifier {
    let player: AdhanPlayer?

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .top, spacing: 0) {
                if let player {
                    AdhanBar(player: player)
                        .animation(.default, value: player.isPlaying)
                }
            }
            .environment(player)
    }
}
