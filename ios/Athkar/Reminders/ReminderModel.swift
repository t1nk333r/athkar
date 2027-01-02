import AthkarCore
import Foundation
import Observation

/// Local reminders (NATIVE_APP_PLAN.md §7.5): the rules in SQLite, turned into pending `UNNotificationRequest`s by
/// `ReminderPlanner`. The whole plan is rebuilt on every trigger (foreground, clock or zone change, a rule, the
/// location or the calculation settings, a period completed or reopened, an import); requests keep stable IDs, so
/// rebuilding replaces them instead of adding duplicates. Permission is asked only when a reminder is turned on.
/// An opportunistic background refresh replans while the app is not opened (`runBackgroundRefresh()`).
/// iOS's notification centre is reached through `ReminderNotificationCenter` (`ReminderNotifications.swift`), its
/// background scheduler through `ReminderRefreshScheduler` (`BackgroundRefresh.swift`). On iOS 26 and later, the adhkar
/// follow-ups with their «منبّه», and the prayer reminders with theirs, ring as AlarmKit alarms instead, through
/// `ReminderAlarmScheduler`.
@MainActor
@Observable
final class ReminderModel {
    enum Authorization: Equatable {
        case notDetermined, denied, allowed
    }

    private(set) var rules: [String: ReminderRule] = [:]
    private(set) var authorization: Authorization = .notDetermined
    /// AlarmKit's permission, for the «منبّه» of the follow-ups and the prayers; `nil` where there are no alarms (before
    /// iOS 26).
    private(set) var alarmAuthorization: Authorization?
    /// The earliest pending reminder as iOS holds it, after the last replan.
    private(set) var nextPending: (title: String, fireAt: Date)?
    /// What the diagnostics screen shows (NATIVE_APP_PLAN.md §8.4): counts and times, never worship data.
    private(set) var diagnostics: Diagnostics

    @ObservationIgnored private let repository: ReminderRepository
    @ObservationIgnored private let report: (any Error) -> Void
    @ObservationIgnored private let center: any ReminderNotificationCenter
    /// The current instant, for rule timestamps and planning.
    @ObservationIgnored private let clock: () -> Date
    /// Supplies what the planner needs from the rest of the app at a pass's planning instant, which it is given.
    @ObservationIgnored var inputs: (Date) -> PlanInputs? = { _ in nil }
    /// Counts `replan()` calls. A pass started for an earlier count is outdated.
    @ObservationIgnored private var replanRequests = 0
    /// The single writer: it runs passes until one finishes with no newer request. Internal so tests can wait for it.
    @ObservationIgnored private(set) var replanTask: Task<Void, Never>?
    /// Asks iOS for the next background refresh; `nil` where there is none (the portable tests that do not set one).
    @ObservationIgnored var refreshScheduler: (any ReminderRefreshScheduler)?
    /// When the prayer Live Activity on screen, or the next one, is finished: a background refresh can then end it.
    @ObservationIgnored var nextActivityEnd: () -> Date? = { nil }
    /// Schedules the alarms; `nil` before iOS 26 and in the portable tests that do not set one.
    @ObservationIgnored var alarms: (any ReminderAlarmScheduler)? {
        didSet { alarmAuthorization = alarms?.authorization() }
    }
    @ObservationIgnored private let diagnosticsStore: any ReminderDiagnosticsStore
    /// The zone of the last pass, which places the next background refresh after its midnight.
    @ObservationIgnored private var planZone: TimeZone = .current

    struct PlanInputs {
        let zone: TimeZone
        let schedule: (String) -> PrayerSchedule?
        let completeToday: Set<Period>
        /// The Ramadan reminders turned on, and the days the shown Hijri date is moved by, which decides their days.
        var ramadan = RamadanReminders()
        var hijriOffset = 0
        /// The exit reminders turned on, and the Asr school, which decides whether Asr has a yellowing.
        var exits = ExitReminders()
        var asrSchool = AsrSchool.standard
        /// «صوت الأذان», which the reminders at a prayer's adhan sound. Other than «الافتراضي», a prayer's reminder
        /// before its adhan gets one at the adhan too (``ReminderPlanner``).
        var adhanSound = AdhanSound.system
        /// «إعادة التذكير» for the adhkar reminders.
        var followUps = AdhkarFollowUps()
        /// «منبّه» for the prayer reminders.
        var prayerAlarm = false
    }

    /// Counts and times for the diagnostics screen. A count is `nil` until a pass or a read sets it.
    struct Diagnostics: Equatable {
        /// What the last finished pass planned, and how many its budget left out.
        var planned: Int?
        var droppedByBudget: Int?
        /// The app's pending requests as iOS holds them, after the last pass or diagnostics read.
        var pending: Int?
        var lastReplanAt: Date?
        var lastBackgroundRefreshAt: Date?
        /// The last request for a background refresh: its earliest start, or `nil` when iOS refused it (the simulator
        /// does) or none was made.
        var refreshRequest: RefreshRequest?
    }

    enum RefreshRequest: Equatable {
        case accepted(earliestBegin: Date)
        case refused
    }

    /// Prefixes of the request IDs this model owns (`PlannedNotification.id`).
    private static let ownedPrefixes = ["adhkar.", "prayer.", "ramadan.", "exit."]
    nonisolated static let ruleIdKey = "ruleId"
    nonisolated static let targetKey = "target"
    /// Set (`true`) on a reminder the app answers with the whole adhan (``AdhanSound/playsFullAdhan(for:)``).
    nonisolated static let adhanKey = "adhan"

    init(repository: ReminderRepository, report: @escaping (any Error) -> Void,
         center: any ReminderNotificationCenter, clock: @escaping () -> Date = { Date() },
         diagnosticsStore: any ReminderDiagnosticsStore = MemoryDiagnosticsStore()) throws {
        self.repository = repository
        self.report = report
        self.center = center
        self.clock = clock
        self.diagnosticsStore = diagnosticsStore
        diagnostics = Diagnostics(lastReplanAt: diagnosticsStore.lastReplanAt,
                                  lastBackgroundRefreshAt: diagnosticsStore.lastBackgroundRefreshAt)
        rules = Dictionary(uniqueKeysWithValues: try repository.rules().map { ($0.id, $0) })
    }

    // MARK: Rules

    func isEnabled(_ period: Period) -> Bool { rules[ReminderRule.adhkarId(period)]?.enabled ?? false }

    func prayerRule(_ key: ReminderRule.PrayerKey) -> ReminderRule? { rules[ReminderRule.prayerId(key)] }

    var anyEnabled: Bool { rules.values.contains { $0.enabled && $0.kind != .personal } }

    func setAdhkar(_ period: Period, enabled: Bool) async {
        guard save(.adhkar(period, enabled: enabled, updatedAt: clock())) else { return }
        if enabled { await requestAuthorization() }
        replan()
    }

    /// Turns a prayer's reminder on or off, or moves it (`offsetMinutes` from the prayer; negative is before).
    func setPrayer(_ key: ReminderRule.PrayerKey, enabled: Bool, offsetMinutes: Int) async {
        guard save(.prayer(key, offsetMinutes: offsetMinutes, enabled: enabled, updatedAt: clock())) else { return }
        if enabled { await requestAuthorization() }
        replan()
    }

    /// A failed save is reported and changes nothing, so neither a permission request nor a replan follows it.
    private func save(_ rule: ReminderRule) -> Bool {
        do {
            try repository.save(rule)
            rules[rule.id] = rule
            return true
        } catch {
            report(error)
            return false
        }
    }

    /// Rules changed outside this model (a backup import).
    func reload() {
        do {
            rules = Dictionary(uniqueKeysWithValues: try repository.rules().map { ($0.id, $0) })
        } catch {
            report(error)
        }
        replan()
    }

    // MARK: Permission

    /// Asks for permission if it was never asked: a reminder kept outside this model was turned on.
    func requestPermission() async {
        await requestAuthorization()
    }

    private func requestAuthorization() async {
        await refreshAuthorization()
        guard authorization == .notDetermined else { return }
        do {
            try await center.requestAuthorization()
        } catch {
            report(error)
        }
        await refreshAuthorization()
    }

    func refreshAuthorization() async {
        authorization = await center.authorization()
        alarmAuthorization = alarms?.authorization()
    }

    /// Asks for AlarmKit's permission if it was never asked: a «منبّه» was turned on. A refusal is not an error; the
    /// reminders then stay notifications.
    func requestAlarmPermission() async {
        guard let alarms else { return }
        if alarms.authorization() == .notDetermined {
            do {
                try await alarms.requestAuthorization()
            } catch {
                report(error)
            }
        }
        alarmAuthorization = alarms.authorization()
    }

    // MARK: Planning

    /// Rebuilds the pending requests. One pass runs at a time; calls made while it runs coalesce into one more pass,
    /// which reads the latest rules and inputs.
    func replan() {
        replanRequests &+= 1
        guard replanTask == nil else { return }
        replanTask = Task { [weak self] in
            await self?.drainReplans()
        }
    }

    /// A replan the caller waits for: a notification action or a background refresh, which iOS may suspend once it
    /// returns.
    func replanAndWait() async {
        replan()
        await replanTask?.value
    }

    private func drainReplans() async {
        var planned: Int
        repeat {
            planned = replanRequests
            await performReplan(planned)
        } while planned != replanRequests
        replanTask = nil
    }

    /// One pass for request `generation`. Once a newer request arrives it stops at its next check, so it never
    /// removes, adds or publishes for an outdated plan. Nothing cancels it, so an `add` already started completes
    /// before the next pass reads what is pending.
    private func performReplan(_ generation: Int) async {
        func isCurrent() -> Bool { generation == replanRequests }

        let status = await center.authorization()
        authorization = status
        let alarmStatus = alarms?.authorization()
        alarmAuthorization = alarmStatus
        guard isCurrent() else { return }
        let now = clock()
        let inputs = inputs(now)
        let zone = inputs?.zone ?? .current
        let today = SessionCalendar.localDate(of: now, in: zone)
        let delivered = await center.deliveredNotifications()
        guard isCurrent() else { return }
        recordDelivered(delivered, today: today, zone: zone)

        var result = ReminderPlan(notifications: [], droppedByBudget: 0)
        if status == .allowed, let inputs {
            let firedToday = Set(rules.keys.filter { (try? repository.lastShown(ruleId: $0)) == today })
            result = ReminderPlanner.makePlan(now: now, zone: zone, rules: Array(rules.values),
                                              schedule: inputs.schedule, completeToday: inputs.completeToday,
                                              firedToday: firedToday,
                                              ramadan: inputs.ramadan, hijriOffset: inputs.hijriOffset,
                                              exits: inputs.exits, asrSchool: inputs.asrSchool,
                                              followUps: inputs.followUps, adhanSound: inputs.adhanSound)
        }
        // With «منبّه» allowed, the follow-ups and the prayer reminders it is on for ring as alarms and are not
        // notifications too. One list holds them all: a sync cancels every alarm it is not given.
        let alarmsAllowed = alarmStatus == .allowed
        let followUpSetting = inputs?.followUps ?? AdhkarFollowUps()
        let prayerAlarm = inputs?.prayerAlarm ?? false
        let rings = { (item: PlannedNotification) in
            alarmsAllowed && Self.ringsAsAlarm(item, followUps: followUpSetting, prayerAlarm: prayerAlarm)
        }
        let alarmPlan = result.notifications.filter(rings)
        let plan = result.notifications.filter { item in
            // A prayer's catch-up would repeat an alarm that may already have rung: the app cannot tell.
            !rings(item) && !(alarmsAllowed && prayerAlarm && item.isCatchUp && Self.isPrayer(item))
        }

        let wanted = Set(plan.map(\.id))
        let pending = await center.pendingRequests().map(\.id).filter(Self.isOwned)
        guard isCurrent() else { return }
        center.removePendingRequests(withIdentifiers: pending.filter { !wanted.contains($0) })
        // Today's delivered adhkar reminder and its follow-ups go once its period is complete (`periodIsComplete`).
        let firsts = (inputs?.completeToday ?? []).map { "adhkar.\($0.rawValue).\(today)" }
        let followUps = delivered.map(\.id).filter { id in firsts.contains { id.hasPrefix($0 + ".") } }
        let settled = (firsts + followUps).sorted()
        if !settled.isEmpty {
            center.removeDeliveredNotifications(withIdentifiers: settled)
        }
        for item in plan {
            guard isCurrent() else { return }
            guard let rule = ruleId(for: item) else { continue }
            do {
                try await center.add(ReminderRequest(item: item, ruleId: rule, now: now, zone: zone,
                                                     adhanSound: inputs?.adhanSound ?? .system))
            } catch {
                // An outdated pass leaves the failure to the newer one, which adds every wanted request again.
                if isCurrent() { report(error) }
            }
        }
        // Without AlarmKit's permission the app has no alarms to keep or cancel, so AlarmKit is not asked.
        if let alarms, alarmStatus == .allowed {
            guard isCurrent() else { return }
            do {
                try await alarms.sync(alarmPlan, adhanSound: inputs?.adhanSound ?? .system)
            } catch {
                if isCurrent() { report(error) }
            }
        }

        let held = await center.pendingRequests().filter { Self.isOwned($0.id) }
        let next = held
            .compactMap { request -> (String, Date)? in request.fireAt.map { (request.title, $0) } }
            .min { $0.1 < $1.1 }
        guard isCurrent() else { return }
        nextPending = next.map { (title: $0.0, fireAt: $0.1) }
        planZone = zone
        diagnostics.planned = plan.count
        diagnostics.droppedByBudget = result.droppedByBudget
        diagnostics.pending = held.count
        diagnostics.lastReplanAt = now
        diagnosticsStore.lastReplanAt = now
    }

    /// «حذف كل البيانات», after the rules were deleted: reads them again and replans, which leaves nothing pending,
    /// removes every delivered notification the app owns, then forgets the diagnostics times (the replan's included).
    func eraseAll() async {
        reload()
        await replanAndWait()
        let pending = await center.pendingRequests().map(\.id).filter(Self.isOwned)
        if !pending.isEmpty { center.removePendingRequests(withIdentifiers: pending) }
        let delivered = await center.deliveredNotifications().map(\.id).filter(Self.isOwned)
        if !delivered.isEmpty { center.removeDeliveredNotifications(withIdentifiers: delivered) }
        nextPending = nil
        diagnosticsStore.lastReplanAt = nil
        diagnosticsStore.lastBackgroundRefreshAt = nil
        diagnostics = Diagnostics(pending: 0)
    }

    // MARK: Diagnostics and background refresh

    /// Reads what the diagnostics screen shows from iOS again: the permission and the pending requests.
    func refreshDiagnostics() async {
        await refreshAuthorization()
        let pending = await center.pendingRequests().filter { Self.isOwned($0.id) }.count
        diagnostics.pending = pending
    }

    /// The `BGAppRefreshTask` identifier: the one Info.plist's `BGTaskSchedulerPermittedIdentifiers` lists, which
    /// `ios/project.yml` derives from the bundle ID. The Feather build's when there is no Info.plist (the portable tests).
    nonisolated static let refreshTaskIdentifier =
        (Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String])?.first
            ?? "local.dev.athkar.reminders.refresh"

    /// Asks iOS for one background refresh, not before the next local midnight, when a new day enters the horizon, or
    /// before the next prayer Live Activity is finished, whichever comes first.
    /// iOS decides whether and when it runs. Called on going to the background and from each refresh.
    func scheduleBackgroundRefresh() {
        guard let refreshScheduler else { return }
        let now = clock()
        let midnight = Self.nextRefresh(after: now, zone: planZone)
        let earliest = nextActivityEnd().map { min(max($0, now), midnight) } ?? midnight
        do {
            try refreshScheduler.submit(earliestBegin: earliest)
            diagnostics.refreshRequest = .accepted(earliestBegin: earliest)
        } catch {
            // Not a failed save: iOS refuses where there is no background refresh (the simulator, or the user's
            // «تحديث التطبيق في الخلفية» turned off). The diagnostics screen shows it.
            diagnostics.refreshRequest = .refused
        }
    }

    /// One background refresh run: the next one is asked for first, in case iOS ends this run early, then a replan
    /// that is waited for.
    func runBackgroundRefresh() async {
        let now = clock()
        diagnostics.lastBackgroundRefreshAt = now
        diagnosticsStore.lastBackgroundRefreshAt = now
        scheduleBackgroundRefresh()
        await replanAndWait()
    }

    /// Five minutes after the next local midnight in `zone`.
    nonisolated static func nextRefresh(after now: Date, zone: TimeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
            ?? now.addingTimeInterval(86_400)
        return tomorrow.addingTimeInterval(5 * 60)
    }

    /// The rule a request comes from. A Ramadan or exit reminder has no `reminder_rules` row: its ID names the setting,
    /// and `markShown` passes over it.
    private func ruleId(for item: PlannedNotification) -> String? {
        switch item.target {
        case .adhkar(let period): ReminderRule.adhkarId(period)
        case .prayer(let key): ReminderRule.prayerId(key)
        case .ramadan(let kind): "ramadan_\(kind.rawValue)"
        case .exit(let kind): "exit_\(kind.rawValue)"
        }
    }

    private static func isOwned(_ id: String) -> Bool { ownedPrefixes.contains { id.hasPrefix($0) } }

    /// Whether a planned reminder rings as an alarm while AlarmKit is allowed: a follow-up with «إعادة التذكير»'s
    /// «منبّه», a prayer's reminder with «تنبيهات الصلاة»'s, unless it is a catch-up, which fires at once.
    nonisolated static func ringsAsAlarm(_ item: PlannedNotification, followUps: AdhkarFollowUps,
                                         prayerAlarm: Bool) -> Bool {
        if item.isFollowUp { return followUps.alarm }
        return prayerAlarm && isPrayer(item) && !item.isCatchUp
    }

    nonisolated static func isPrayer(_ item: PlannedNotification) -> Bool {
        if case .prayer = item.target { return true }
        return false
    }

    /// Delivered notifications become `lastShown` (the PWA's `reminderPreferences.lastShown`), so a replan the same
    /// day neither repeats nor catches them up.
    private func recordDelivered(_ delivered: [DeliveredReminder], today: String, zone: TimeZone) {
        for notification in delivered {
            guard Self.isOwned(notification.id) else { continue }
            let date = SessionCalendar.localDate(of: notification.date, in: zone)
            guard date == today else { continue }
            markShown(ReminderPayload(ruleId: notification.ruleId, requestId: notification.id), localDate: date)
        }
    }

    /// Records that a reminder was shown on `localDate`.
    func markShown(_ payload: ReminderPayload, localDate: String) {
        guard let ruleId = payload.ruleId, rules[ruleId] != nil,
              (try? repository.lastShown(ruleId: ruleId)) != localDate else { return }
        do {
            try repository.setLastShown(localDate, ruleId: ruleId)
        } catch {
            report(error)
        }
    }

    // MARK: Wording

    /// The notification's title; the screen names the row «قبل اصفرار الشمس» or «قبل منتصف الليل».
    static func exitTitle(_ kind: ExitReminders.Kind) -> String {
        switch kind {
        case .asr: "خروج وقت العصر"
        case .midnight: "منتصف الليل"
        }
    }

    /// «بقي ١٥ دقيقة على اصفرار الشمس تقديرًا، وبه يخرج وقت العصر المختار.»
    static func exitBody(_ kind: ExitReminders.Kind, minutes: Int) -> String {
        let end = switch kind {
        case .asr: "اصفرار الشمس تقديرًا، وبه يخرج وقت العصر المختار"
        case .midnight: "منتصف الليل، وبه يخرج وقت العشاء المختار"
        }
        return minutes == 0 ? "حان الآن \(end)." : "بقي \(minutesLabel(minutes)) على \(end)."
    }

    static func prayerBody(_ name: String, offsetMinutes offset: Int) -> String {
        if offset == 0 { return "حان الآن وقت صلاة \(name)." }
        let minutes = minutesLabel(abs(offset))
        return offset < 0 ? "بقي \(minutes) على أذان \(name)." : "مضى \(minutes) على أذان \(name)."
    }

    /// «دقيقة واحدة»، «دقيقتان»، «٥ دقائق»، «١٥ دقيقة».
    static func minutesLabel(_ count: Int) -> String {
        switch count {
        case 1: "دقيقة واحدة"
        case 2: "دقيقتان"
        case 3...10: "\(ArabicFormat.number(count)) دقائق"
        default: "\(ArabicFormat.number(count)) دقيقة"
        }
    }

}

/// The notification centre calls reminders make, in the app's own types: `UNUserNotificationCenter` in the app
/// (`ReminderNotifications.swift`), a controlled centre in the portable tests.
@MainActor
protocol ReminderNotificationCenter: AnyObject {
    func authorization() async -> ReminderModel.Authorization
    /// Asks for alert, sound and badge permission.
    func requestAuthorization() async throws
    func deliveredNotifications() async -> [DeliveredReminder]
    func pendingRequests() async -> [PendingReminder]
    func removePendingRequests(withIdentifiers ids: [String])
    func removeDeliveredNotifications(withIdentifiers ids: [String])
    /// Adds a request, replacing a pending one with the same ID. Cancellation does not stop it: once called, it
    /// completes.
    func add(_ request: ReminderRequest) async throws
}

/// The reminders that ring as alarms (AlarmKit, iOS 26 and later): `AlarmKitReminderScheduler` in the app
/// (`ReminderNotifications.swift`), a recording scheduler in the tests.
@MainActor
protocol ReminderAlarmScheduler: AnyObject {
    func authorization() -> ReminderModel.Authorization
    /// Asks for permission to schedule alarms.
    func requestAuthorization() async throws
    /// Leaves exactly `alarms` scheduled: adds the missing ones and cancels every other alarm the app scheduled.
    /// «صوت الأذان» decides what a prayer's alarm at its adhan rings.
    func sync(_ alarms: [PlannedNotification], adhanSound: AdhanSound) async throws
}

/// Asks iOS for a background refresh: `BGTaskScheduler` in the app (`BackgroundRefresh.swift`), a recording scheduler
/// in the tests.
@MainActor
protocol ReminderRefreshScheduler: AnyObject {
    /// Replaces any refresh already asked for. Throws when iOS refuses it.
    func submit(earliestBegin: Date) throws
}

/// Where the diagnostics times are kept between launches: not in SQLite, so they never reach a backup.
@MainActor
protocol ReminderDiagnosticsStore: AnyObject {
    var lastReplanAt: Date? { get set }
    var lastBackgroundRefreshAt: Date? { get set }
}

/// The app's diagnostics times, in `UserDefaults`.
@MainActor
final class UserDefaultsDiagnosticsStore: ReminderDiagnosticsStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var lastReplanAt: Date? {
        get { defaults.object(forKey: "diagnostics.lastReplanAt") as? Date }
        set { defaults.set(newValue, forKey: "diagnostics.lastReplanAt") }
    }

    var lastBackgroundRefreshAt: Date? {
        get { defaults.object(forKey: "diagnostics.lastBackgroundRefreshAt") as? Date }
        set { defaults.set(newValue, forKey: "diagnostics.lastBackgroundRefreshAt") }
    }
}

/// Diagnostics times for one model's lifetime: the tests.
@MainActor
final class MemoryDiagnosticsStore: ReminderDiagnosticsStore {
    var lastReplanAt: Date?
    var lastBackgroundRefreshAt: Date?

    init() {}
}

/// A delivered notification: its request ID, the rule in its payload, and when it was shown.
struct DeliveredReminder: Equatable, Sendable {
    let id: String
    let ruleId: String?
    let date: Date
}

/// A pending request: its ID, title and next fire date.
struct PendingReminder: Equatable, Sendable {
    let id: String
    let title: String
    let fireAt: Date?
}

/// A planned notification to add, the rule it comes from, and the instant and zone it was planned in: a catch-up's
/// delay and a calendar trigger's wall clock come from them. «صوت الأذان» decides its sound.
struct ReminderRequest: Equatable, Sendable {
    let item: PlannedNotification
    let ruleId: String
    let now: Date
    let zone: TimeZone
    var adhanSound = AdhanSound.system
}

/// What the app reads from a reminder's `userInfo`.
struct ReminderPayload: Sendable, Equatable {
    let ruleId: String?
    /// The request ID (`PlannedNotification.id`).
    let requestId: String?
    /// A reminder at a prayer's adhan that the app answers with the whole adhan («الأذان كاملًا»).
    let playsAdhan: Bool

    init(ruleId: String?, requestId: String?, playsAdhan: Bool = false) {
        self.ruleId = ruleId
        self.requestId = requestId
        self.playsAdhan = playsAdhan
    }

    init(_ userInfo: [AnyHashable: Any]) {
        ruleId = userInfo[ReminderModel.ruleIdKey] as? String
        requestId = userInfo[ReminderModel.targetKey] as? String
        playsAdhan = userInfo[ReminderModel.adhanKey] as? Bool ?? false
    }

    /// The deck a tapped reminder opens; `nil` for a prayer reminder (it opens أوقات الصلاة).
    var deck: DeckID? {
        guard let requestId else { return nil }
        if requestId.hasPrefix("adhkar.morning.") { return .morning }
        if requestId.hasPrefix("adhkar.evening.") { return .evening }
        return nil
    }

    var isPrayer: Bool { requestId?.hasPrefix("prayer.") ?? false }

    /// A Ramadan reminder, which opens «رمضان».
    var isRamadan: Bool { requestId?.hasPrefix("ramadan.") ?? false }

    /// A reminder before the yellowing or midnight, which opens أوقات الصلاة.
    var isExit: Bool { requestId?.hasPrefix("exit.") ?? false }
}

extension ReminderRule.PrayerKey {
    var prayerTime: PrayerTime {
        switch self {
        case .fajr: .fajr
        case .dhuhr: .dhuhr
        case .asr: .asr
        case .maghrib: .maghrib
        case .isha: .isha
        }
    }
}
