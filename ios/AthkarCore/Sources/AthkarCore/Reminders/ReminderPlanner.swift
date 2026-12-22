import Foundation

/// One local notification the app should have pending (NATIVE_APP_PLAN.md §7.5).
public struct PlannedNotification: Equatable, Sendable {
    public enum Target: Equatable, Hashable, Sendable {
        case adhkar(Period)
        case prayer(ReminderRule.PrayerKey)
        case ramadan(RamadanReminders.Kind)
        case exit(ExitReminders.Kind)
    }

    /// Stable: `adhkar.morning.<local_date>`, `prayer.fajr.<local_date>`, `ramadan.iftar.<local_date>`,
    /// `exit.asr.<local_date>` (midnight: the date of the night's Maghrib). Replanning
    /// replaces a request with the same ID instead of adding a second one.
    public let id: String
    public let target: Target
    /// The civil date, in the plan's zone, of the prayer the notification belongs to.
    public let localDate: String
    public let fireAt: Date
    /// Minutes from the prayer: the adhkar rules' 60, a prayer rule's offset (negative is before), or a Ramadan or
    /// exit reminder's minutes before its time, negated.
    public let offsetMinutes: Int
    /// Planned late, inside the catch-up window, to fire at once.
    public let isCatchUp: Bool
    /// `0` for a reminder's first notification; *n* for an adhkar reminder's *n*th follow-up (``AdhkarFollowUps``).
    public let followUp: Int

    public init(id: String, target: Target, localDate: String, fireAt: Date, offsetMinutes: Int, isCatchUp: Bool,
                followUp: Int = 0) {
        self.id = id
        self.target = target
        self.localDate = localDate
        self.fireAt = fireAt
        self.offsetMinutes = offsetMinutes
        self.isCatchUp = isCatchUp
        self.followUp = followUp
    }

    /// An adhkar reminder's follow-up, which the app sends Time Sensitive or as an alarm.
    public var isFollowUp: Bool { followUp > 0 }
}

/// A plan and what the budget left out of it.
public struct ReminderPlan: Equatable, Sendable {
    /// The earliest `budget` notifications, by fire time.
    public let notifications: [PlannedNotification]
    /// Wanted inside the horizon but beyond the budget: the furthest ones, left out.
    public let droppedByBudget: Int

    public init(notifications: [PlannedNotification], droppedByBudget: Int) {
        self.notifications = notifications
        self.droppedByBudget = droppedByBudget
    }
}

/// Which pending notifications the app should have, from the rules and the prayer times: a pure function of its
/// inputs so the fixtures can check it (NATIVE_APP_PLAN.md §7.5). The PWA's `nextReminderTime` and
/// `scheduleReminders` are its adhkar part:
/// - a time still ahead is planned;
/// - a rule that already fired today is not planned again today;
/// - a time up to 15 minutes past (inclusive) is planned to fire at once (catch-up);
/// - an adhkar period already complete today is not planned today;
/// - a day without times (polar day or night, no location) plans nothing;
/// - an Asr clamped to Maghrib is undetermined: neither the Asr prayer reminder nor evening adhkar (Asr + 60) that day;
/// - the Ramadan reminders (``RamadanReminders``) are planned on their Hijri days while still ahead, with no catch-up:
///   an iftar or suhoor reminder past its time has nothing left to prepare for.
/// - the exit reminders (``ExitReminders``) are planned before the yellowing and before midnight in the same way.
/// - an adhkar reminder's follow-ups (``AdhkarFollowUps``) are planned today and tomorrow while its period is not
///   complete, after its time whether or not it already fired, still ahead and before the period's end; no catch-up.
/// - with «صوت الأذان» other than «الافتراضي» (``AdhanSound``), a prayer's reminder set before its adhan also gets one
///   at the adhan (``adhanSuffix``), so the adhan sounds at its time. It is planned while still ahead, whether or not
///   the reminder before it fired, with no catch-up: the adhan is not called late.
/// Prayer records (`prayer_records`) play no part: a prayer reminder fires as scheduled.
/// It plans `horizonDays` days ahead and keeps the earliest `budget` (iOS allows 64 pending requests per app).
public enum ReminderPlanner {
    public static let horizonDays = 7
    public static let budget = 64
    public static let catchUpWindow: TimeInterval = 15 * 60
    /// How far after planning a catch-up fires: soon, but after the request is added.
    public static let catchUpDelay: TimeInterval = 1
    /// Ends the ID of the reminder at the adhan that follows one set before it: `prayer.fajr.<local_date>.adhan`.
    public static let adhanSuffix = ".adhan"

    /// - Parameters:
    ///   - rules: enabled and disabled rules; personal (fixed-time) rules are not planned in 1.0.
    ///   - schedule: the prayer times of a civil date in `zone`, or `nil` when there are none.
    ///   - completeToday: adhkar periods complete today (`periodIsComplete`).
    ///   - firedToday: IDs of rules whose notification already fired today (delivered, or `lastShown` is today).
    ///   - ramadan: the Ramadan reminders turned on, and `hijriOffset` the days the shown Hijri date is moved by.
    ///   - exits: the exit reminders turned on, and `asrSchool` the school, which decides whether Asr has a yellowing.
    ///   - followUps: «إعادة التذكير» for the adhkar reminders.
    ///   - adhanSound: «صوت الأذان»; other than «الافتراضي», a prayer's reminder before its adhan gets one at it too.
    public static func plan(now: Date, zone: TimeZone, rules: [ReminderRule],
                            schedule: (String) -> PrayerSchedule?, completeToday: Set<Period>,
                            firedToday: Set<String>,
                            ramadan: RamadanReminders = RamadanReminders(),
                            hijriOffset: Int = 0, exits: ExitReminders = ExitReminders(),
                            asrSchool: AsrSchool = .standard,
                            followUps: AdhkarFollowUps = AdhkarFollowUps(),
                            adhanSound: AdhanSound = .system) -> [PlannedNotification] {
        makePlan(now: now, zone: zone, rules: rules, schedule: schedule, completeToday: completeToday,
                 firedToday: firedToday, ramadan: ramadan,
                 hijriOffset: hijriOffset, exits: exits, asrSchool: asrSchool, followUps: followUps,
                 adhanSound: adhanSound).notifications
    }

    /// ``plan(now:zone:rules:schedule:completeToday:firedToday:ramadan:hijriOffset:exits:asrSchool:followUps:adhanSound:)``,
    /// with how many notifications the budget left out (the diagnostics screen shows it). `budget` is the iOS limit
    /// unless a test lowers it.
    public static func makePlan(now: Date, zone: TimeZone, rules: [ReminderRule],
                                schedule: (String) -> PrayerSchedule?, completeToday: Set<Period>,
                                firedToday: Set<String>,
                                ramadan: RamadanReminders = RamadanReminders(), hijriOffset: Int = 0,
                                exits: ExitReminders = ExitReminders(), asrSchool: AsrSchool = .standard,
                                followUps: AdhkarFollowUps = AdhkarFollowUps(),
                                adhanSound: AdhanSound = .system,
                                budget: Int = ReminderPlanner.budget) -> ReminderPlan {
        let active = rules.filter { $0.enabled && $0.kind != .personal }
        guard !active.isEmpty || ramadan.anyEnabled || exits.anyEnabled else {
            return ReminderPlan(notifications: [], droppedByBudget: 0)
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        var planned: [PlannedNotification] = []
        for day in 0..<horizonDays {
            let instant = calendar.date(byAdding: .day, value: day, to: now) ?? now
            let localDate = SessionCalendar.localDate(of: instant, in: zone)
            guard let times = schedule(localDate) else { continue }
            for rule in active {
                guard let item = notification(for: rule, times: times, localDate: localDate) else { continue }
                if case .adhkar(let period) = item.target {
                    if day == 0, completeToday.contains(period) { continue }
                    // Whether or not the first one fired: the period is still not complete.
                    if day < AdhkarFollowUps.days {
                        planned += followUps.notifications(after: item, period: period, times: times, zone: zone,
                                                           now: now)
                    }
                }
                // Whether or not the reminder before it fired: only its own time decides.
                if let adhan = adhanReminder(after: item, adhanSound: adhanSound, times: times), adhan.fireAt > now {
                    planned.append(adhan)
                }
                // Once a day: shown today, it waits for tomorrow even if today's time is still ahead.
                if day == 0, firedToday.contains(rule.id) { continue }
                if item.fireAt > now {
                    planned.append(item)
                } else if day == 0, now.timeIntervalSince(item.fireAt) <= catchUpWindow {
                    planned.append(PlannedNotification(id: item.id, target: item.target, localDate: localDate,
                                                       fireAt: now.addingTimeInterval(catchUpDelay),
                                                       offsetMinutes: item.offsetMinutes, isCatchUp: true))
                }
            }
            for kind in RamadanReminders.Kind.allCases {
                guard let fireAt = ramadan.fireAt(kind, on: times, hijriOffset: hijriOffset), fireAt > now else {
                    continue
                }
                planned.append(PlannedNotification(id: "ramadan.\(kind.rawValue).\(localDate)", target: .ramadan(kind),
                                                   localDate: localDate, fireAt: fireAt,
                                                   offsetMinutes: -kind.minutesBefore, isCatchUp: false))
            }
        }
        // From yesterday: the midnight of the night that began at yesterday's Maghrib can still be ahead after 00:00.
        let today = SessionCalendar.localDate(of: now, in: zone)
        for day in -1..<horizonDays where exits.anyEnabled {
            guard let localDate = LocalDate.adding(day, to: today) else { continue }
            for kind in ExitReminders.Kind.allCases {
                guard let minutes = exits[kind],
                      let fireAt = exits.fireAt(kind, on: localDate, asrSchool: asrSchool, schedule: schedule),
                      fireAt > now else { continue }
                planned.append(PlannedNotification(id: "exit.\(kind.rawValue).\(localDate)", target: .exit(kind),
                                                   localDate: localDate, fireAt: fireAt, offsetMinutes: -minutes,
                                                   isCatchUp: false))
            }
        }
        // One request per ID: a second rule for the same prayer (not something the UI creates) is dropped.
        var seen = Set<String>()
        planned = planned.filter { seen.insert($0.id).inserted }
        let kept = Array(planned.sorted { ($0.fireAt, $0.id) < ($1.fireAt, $1.id) }.prefix(budget))
        return ReminderPlan(notifications: kept, droppedByBudget: planned.count - kept.count)
    }

    private static func notification(for rule: ReminderRule, times: PrayerSchedule, localDate: String)
        -> PlannedNotification? {
        guard let key = rule.prayerKey else { return nil }
        if key == .asr, times.asrClamped { return nil }
        guard let base = times[prayerTime(key)] else { return nil }
        let offset = rule.offsetMinutes ?? 0
        let target: PlannedNotification.Target
        let id: String
        switch rule.kind {
        case .adhkarMorning:
            target = .adhkar(.morning)
            id = "adhkar.morning.\(localDate)"
        case .adhkarEvening:
            target = .adhkar(.evening)
            id = "adhkar.evening.\(localDate)"
        case .prayer:
            target = .prayer(key)
            id = "prayer.\(key.rawValue).\(localDate)"
        case .personal:
            return nil
        }
        return PlannedNotification(id: id, target: target, localDate: localDate,
                                   fireAt: base.addingTimeInterval(TimeInterval(offset * 60)),
                                   offsetMinutes: offset, isCatchUp: false)
    }

    /// The reminder at the adhan that follows a prayer's reminder set before it, while «صوت الأذان» has the adhan to
    /// sound; `nil` for any other reminder.
    static func adhanReminder(after item: PlannedNotification, adhanSound: AdhanSound,
                              times: PrayerSchedule) -> PlannedNotification? {
        guard adhanSound != .system, item.offsetMinutes < 0, case .prayer(let key) = item.target,
              let base = times[prayerTime(key)] else { return nil }
        return PlannedNotification(id: item.id + adhanSuffix, target: item.target, localDate: item.localDate,
                                   fireAt: base, offsetMinutes: 0, isCatchUp: false)
    }

    /// The prayer time a rule's prayer key names.
    private static func prayerTime(_ key: ReminderRule.PrayerKey) -> PrayerTime {
        switch key {
        case .fajr: .fajr
        case .dhuhr: .dhuhr
        case .asr: .asr
        case .maghrib: .maghrib
        case .isha: .isha
        }
    }
}

extension ReminderRule {
    /// The reminder for one prayer, `offsetMinutes` from its time (negative is before). One rule per prayer.
    public static func prayer(_ key: PrayerKey, offsetMinutes: Int, enabled: Bool, updatedAt: Date) -> ReminderRule {
        ReminderRule(id: prayerId(key), kind: .prayer, prayerKey: key, offsetMinutes: offsetMinutes, localTime: nil,
                     enabled: enabled, updatedAt: updatedAt)
    }

    public static func prayerId(_ key: PrayerKey) -> String { "prayer_\(key.rawValue)" }
}
