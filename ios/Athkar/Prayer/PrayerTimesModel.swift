import AthkarCore
import Foundation
import Observation

/// The prayer-times section (NATIVE_APP_PLAN.md §7.3–7.4): the saved cities and the active one, the calculation
/// settings, and the schedule of the day on screen. Every choice is written to SQLite at once, the default included, so a later PWA
/// import cannot override it.
@MainActor
@Observable
final class PrayerTimesModel {
    /// The active city: the times, the reminders and the lock-screen widget follow it.
    private(set) var location: LocationProfile?
    /// Every saved city, in the order they were added.
    private(set) var cities: [LocationProfile] = []
    private(set) var settings: CalculationSettings
    /// Minutes from each adhan to its iqama, which the counters count to after the adhan.
    private(set) var iqama: IqamaDelays
    /// «قبل اصفرار الشمس» and «قبل منتصف الليل» (`exit_reminders`), which follow these times.
    private(set) var exitReminders: ExitReminders
    /// «إعادة التذكير» (`adhkar_follow_ups`) for the adhkar reminders, which follow these times too.
    private(set) var adhkarFollowUps: AdhkarFollowUps
    /// «صوت الأذان» (`adhan_sound`), which the reminders at each adhan sound.
    private(set) var adhanSound: AdhanSound
    /// «منبّه» (`prayer_alarm`): on iOS 26 and later, each prayer's reminder rings as an alarm.
    private(set) var prayerAlarm: Bool
    /// «عدّاد الصلاة» (`prayer_activity`): the minutes before each adhan its Live Activity appears, 0 for none.
    private(set) var activityLead: Int
    /// The prayers whose Live Activity iOS holds, by adhan, after the last sync.
    private(set) var heldActivities: [PrayerActivityItem] = []
    /// Whether the system's «الأنشطة المباشرة» is on for the app; `nil` where none can be scheduled (before iOS 26).
    private(set) var activitiesAllowed: Bool?
    /// Schedules the Live Activities; `nil` before iOS 26 and in the tests that do not set one.
    @ObservationIgnored var activities: (any PrayerActivityScheduler)? {
        didSet { activitiesAllowed = activities?.isAllowed }
    }
    /// The plan the next sync takes, and the single task that runs the syncs, one at a time.
    @ObservationIgnored private var activityPlan: (items: [PrayerActivityItem], now: Date)?
    @ObservationIgnored private(set) var activityTask: Task<Void, Never>?
    /// Days from today of the schedule on screen.
    private(set) var dayOffset = 0
    private(set) var isLocating = false
    /// Why the last «تحديد الموقع» failed, as shown under the button.
    private(set) var locationProblem: String?

    private let locations: LocationRepository
    private let settingsRepository: SettingsRepository
    private let port: any PrayerTimesPort
    private let widget: any PrayerWidgetPublisher
    /// Today's adhkar for the widgets, which the adhkar session supplies (``AdhkarSessionModel/widgetProgress``).
    private let widgetAdhkar: @MainActor () -> PrayerWidgetAdhkar?
    private let report: (any Error) -> Void
    private let deviceLocation = DeviceLocation()

    init(database: AppDatabase, port: any PrayerTimesPort = AdhanPrayerTimes(),
         widget: any PrayerWidgetPublisher = KeychainPrayerWidget(),
         widgetAdhkar: @escaping @MainActor () -> PrayerWidgetAdhkar? = { nil },
         report: @escaping (any Error) -> Void) throws {
        locations = database.location
        settingsRepository = database.settings
        self.port = port
        self.widget = widget
        self.widgetAdhkar = widgetAdhkar
        self.report = report
        let location = try locations.profile()
        self.location = location
        cities = try locations.cities()
        settings = try settingsRepository.calculationSettings(latitude: location?.latitude)
        iqama = try settingsRepository.value(for: .iqamaDelays)
        exitReminders = try settingsRepository.value(for: .exitReminders)
        adhkarFollowUps = try settingsRepository.value(for: .adhkarFollowUps)
        adhanSound = try settingsRepository.value(for: .adhanSound)
        prayerAlarm = try settingsRepository.value(for: .prayerAlarm)
        activityLead = try settingsRepository.value(for: .prayerActivity)
        publishWidget()
    }

    // MARK: Schedules

    /// The device's current zone: the only 1.0 behaviour (§7.4).
    var zone: TimeZone { location?.zoneId.flatMap(TimeZone.init(identifier:)) ?? .current }

    /// The schedule `offset` days from today, or `nil` without a location.
    func schedule(dayOffset offset: Int, now: Date = Date()) -> PrayerSchedule? {
        schedule(on: Self.localDate(daysFromToday: offset, now: now, in: zone))
    }

    /// The schedule of a civil date (`YYYY-MM-DD`) in `zone`, or `nil` without a location.
    func schedule(on localDate: String) -> PrayerSchedule? {
        guard let location else { return nil }
        return try? port.schedule(on: localDate, at: GeoCoordinates(latitude: location.latitude,
                                                                    longitude: location.longitude),
                                  in: zone, settings: settings)
    }

    var shownSchedule: PrayerSchedule? { schedule(dayOffset: dayOffset) }

    /// A civil date's Maghrib and Fajr, for the Friday window and the last third of the night.
    func nightTimes(on localDate: String) -> NightTimes? {
        schedule(on: localDate).map(NightTimes.init)
    }

    /// The adhkar period of `now`, as the widgets show it (``PrayerWidgetSnapshot/day(at:)``): the morning until the
    /// day's Asr adhan, the evening from it until midnight. A day without Asr turns at Maghrib, and one without either
    /// at noon. Without a location the Asr is unknown, and the evening starts at 15:00.
    func adhkarPeriod(at now: Date) -> Period {
        let schedule = schedule(on: SessionCalendar.localDate(of: now, in: zone))
        if let turn = (schedule?.asrClamped == true ? nil : schedule?.asr) ?? schedule?.maghrib {
            return now >= turn ? .evening : .morning
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.component(.hour, from: now) >= (location == nil ? 15 : 12) ? .evening : .morning
    }

    /// The countdown's target: today's next prayer, or tomorrow's Fajr.
    func nextPrayer(now: Date = Date()) -> NextPrayer? {
        upcoming(now: now)?.next
    }

    /// The next prayer with its calculation date, taken by civil date so a DST change names the right day
    /// (``NextPrayer/upcoming(after:in:schedule:)``).
    func upcoming(now: Date = Date()) -> UpcomingPrayer? {
        guard location != nil else { return nil }
        return NextPrayer.upcoming(after: now, in: zone) { schedule(on: $0) }
    }

    /// What the counters count to: the iqama of the prayer whose adhan has sounded, then the next adhan
    /// (``PrayerCountdown``).
    func countdown(now: Date = Date()) -> PrayerCountdown? {
        guard location != nil else { return nil }
        return PrayerCountdown.at(now, in: zone, delays: iqama) { schedule(on: $0) }
    }

    func showDay(_ offset: Int) {
        dayOffset = max(-30, min(30, offset))
    }

    /// What the widgets show (``PrayerWidgetSnapshot``): yesterday's times and those of the next
    /// ``PrayerWidgetSnapshot/days`` days, the Hijri offset and today's adhkar, or nothing without a location. After
    /// every change to the location, the calculation or the iqama, when the day changes, so the days ahead stay
    /// filled, and when an adhkar period's progress changes (`AthkarApp`). The Live Activities follow the same times.
    func publishWidget(now: Date = Date()) {
        guard location != nil else {
            widget.publish(nil)
            syncActivities(with: nil, now: now)
            return
        }
        let schedules = (-1..<PrayerWidgetSnapshot.days).compactMap { schedule(dayOffset: $0, now: now) }
        let snapshot = PrayerWidgetSnapshot(zone: zone, schedules: schedules, delays: iqama,
                                            hijriOffset: settings.hijriOffset, adhkar: widgetAdhkar())
        widget.publish(snapshot)
        syncActivities(with: snapshot, now: now)
    }

    /// Plans the Live Activities of `snapshot`'s next prayers and hands them to iOS. A call made while a sync runs is
    /// taken up after it; only the last plan is.
    private func syncActivities(with snapshot: PrayerWidgetSnapshot?, now: Date) {
        guard let activities else { return }
        activitiesAllowed = activities.isAllowed
        activityPlan = (PrayerActivityItem.plan(snapshot, lead: activityLead, now: now), now)
        guard activityTask == nil else { return }
        activityTask = Task { [weak self] in
            while let self, let plan = self.activityPlan {
                self.activityPlan = nil
                self.heldActivities = await activities.sync(plan.items, now: plan.now)
            }
            self?.activityTask = nil
        }
    }

    static func localDate(daysFromToday offset: Int, now: Date, in zone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let day = calendar.date(byAdding: .day, value: offset, to: now) ?? now
        return SessionCalendar.localDate(of: day, in: zone)
    }

    // MARK: Location

    /// «تحديد الموقع» and «الموقع الحالي»: one fix, rounded to two decimals, saved as the current-location city (moved,
    /// not added again) and made active.
    func locate() async {
        guard !isLocating else { return }
        isLocating = true
        locationProblem = nil
        defer { isLocating = false }
        do {
            let coordinates = try await deviceLocation.currentCoordinates()
            save(LocationProfile(latitude: coordinates.latitude, longitude: coordinates.longitude, source: .device,
                                 updatedAt: Date()))
        } catch {
            locationProblem = switch error {
            case .denied: "لم يُسمح للتطبيق بالوصول إلى الموقع. يمكنك السماح به من الإعدادات، أو إدخال الإحداثيات يدويًا."
            case .restricted: "الوصول إلى الموقع مقيّد على هذا الجهاز. أدخل الإحداثيات يدويًا."
            case .unavailable: "تعذّر تحديد الموقع الآن. حاول مرة أخرى، أو أدخل الإحداثيات يدويًا."
            case .busy, .cancelled: nil
            }
        }
    }

    /// Manual coordinates (§7.4), for users who deny location, or a city picked from the bundled list (`label` is its
    /// name): added to the saved cities and made active.
    func setManualLocation(latitude: Double, longitude: Double, label: String? = nil) {
        locationProblem = nil
        save(LocationProfile(label: label, latitude: latitude, longitude: longitude,
                             source: label == nil ? .manual : .list, updatedAt: Date()))
    }

    /// Makes a saved city the active one.
    func activate(_ city: LocationProfile) {
        guard let id = city.id, id != location?.id else { return }
        change { _ = try locations.activate(id) }
    }

    /// Deletes a saved city; deleting the active one activates the first remaining city, or leaves none.
    func delete(_ city: LocationProfile) {
        guard let id = city.id else { return }
        change { _ = try locations.delete(id) }
    }

    func rename(_ city: LocationProfile, to label: String) {
        guard let id = city.id else { return }
        change { try locations.rename(id, to: label) }
    }

    private func save(_ profile: LocationProfile) {
        change { _ = try locations.save(profile) }
    }

    /// Writes the cities, then reads the active one and the list again. The calculation follows the active city's
    /// latitude while no method is set (Umm al-Qura except beyond 48°); the widget follows the city, and the reminders
    /// replan when `location` changes (`AthkarApp`).
    private func change(_ write: () throws -> Void) {
        do {
            try write()
            let location = try locations.profile()
            self.location = location
            cities = try locations.cities()
            settings = try settingsRepository.calculationSettings(latitude: location?.latitude)
        } catch {
            report(error)
        }
        publishWidget()
    }

    // MARK: Settings

    /// After a transfer import (``TransferImportModel``): the calculation settings are read again.
    func reloadSettings() {
        do {
            settings = try settingsRepository.calculationSettings(latitude: location?.latitude)
            iqama = try settingsRepository.value(for: .iqamaDelays)
            exitReminders = try settingsRepository.value(for: .exitReminders)
            adhkarFollowUps = try settingsRepository.value(for: .adhkarFollowUps)
            adhanSound = try settingsRepository.value(for: .adhanSound)
            prayerAlarm = try settingsRepository.value(for: .prayerAlarm)
            activityLead = try settingsRepository.value(for: .prayerActivity)
        } catch {
            report(error)
        }
        publishWidget()
    }

    /// After a backup import or «حذف كل البيانات»: the cities, the calculation settings and the iqama delays are
    /// read again.
    func reload() {
        do {
            let location = try locations.profile()
            self.location = location
            cities = try locations.cities()
            settings = try settingsRepository.calculationSettings(latitude: location?.latitude)
            iqama = try settingsRepository.value(for: .iqamaDelays)
            exitReminders = try settingsRepository.value(for: .exitReminders)
            adhkarFollowUps = try settingsRepository.value(for: .adhkarFollowUps)
            adhanSound = try settingsRepository.value(for: .adhanSound)
            prayerAlarm = try settingsRepository.value(for: .prayerAlarm)
            activityLead = try settingsRepository.value(for: .prayerActivity)
            locationProblem = nil
        } catch {
            report(error)
        }
        publishWidget()
    }

    func setMethod(_ method: CalculationMethod) { write(method, .calculationMethod) { $0.method = method } }
    func setAsrSchool(_ school: AsrSchool) { write(school, .asrSchool) { $0.asrSchool = school } }
    func setHighLatitudeRule(_ rule: HighLatitudeRule) {
        write(rule, .highLatitudeRule) { $0.highLatitudeRule = rule }
    }
    func setAdjustments(_ adjustments: PrayerAdjustments) {
        write(adjustments, .prayerAdjustments) { $0.adjustments = adjustments }
    }
    func setHijriOffset(_ offset: Int) { write(offset, .hijriOffset) { $0.hijriOffset = offset } }
    func setRamadanIsha(_ choice: RamadanIsha) { write(choice, .ramadanIsha) { $0.ramadanIsha = choice } }

    /// One prayer's iqama delay; the five are stored together, so the others are written as they read.
    func setIqama(_ minutes: Int, for prayer: ObligatoryPrayer) {
        var delays = iqama
        delays[prayer] = minutes
        do {
            try settingsRepository.set(delays, for: .iqamaDelays)
            iqama = delays
        } catch {
            report(error)
        }
        publishWidget()
    }

    /// Turns an exit reminder off (`nil`) or sets its minutes before. Returns whether it was stored; a refused write is
    /// reported and changes nothing.
    @discardableResult
    func setExitReminder(_ kind: ExitReminders.Kind, minutes: Int?) -> Bool {
        var next = exitReminders
        next[kind] = minutes
        do {
            try settingsRepository.set(next, for: .exitReminders)
            exitReminders = next
            return true
        } catch {
            report(error)
            return false
        }
    }

    /// Stores «إعادة التذكير». Returns whether it was stored; a refused write is reported and changes nothing.
    @discardableResult
    func setAdhkarFollowUps(_ followUps: AdhkarFollowUps) -> Bool {
        do {
            try settingsRepository.set(followUps, for: .adhkarFollowUps)
            adhkarFollowUps = followUps
            return true
        } catch {
            report(error)
            return false
        }
    }

    /// Stores «منبّه» for the prayer reminders. Returns whether it was stored; a refused write is reported and changes
    /// nothing.
    @discardableResult
    func setPrayerAlarm(_ on: Bool) -> Bool {
        do {
            try settingsRepository.set(on, for: .prayerAlarm)
            prayerAlarm = on
            return true
        } catch {
            report(error)
            return false
        }
    }

    /// Stores «عدّاد الصلاة», then schedules its Live Activities with the new minutes, or ends them with 0. A refused
    /// write is reported and changes nothing.
    func setActivityLead(_ minutes: Int) {
        do {
            try settingsRepository.set(minutes, for: .prayerActivity)
            activityLead = minutes
        } catch {
            report(error)
            return
        }
        publishWidget()
    }

    /// Sets «صوت الأذان». Returns whether it was stored; a refused write is reported and changes nothing.
    @discardableResult
    func setAdhanSound(_ sound: AdhanSound) -> Bool {
        do {
            try settingsRepository.set(sound, for: .adhanSound)
            adhanSound = sound
            return true
        } catch {
            report(error)
            return false
        }
    }

    private func write<Value>(_ value: Value, _ key: SettingKey<Value>, apply: (inout CalculationSettings) -> Void) {
        do {
            try settingsRepository.set(value, for: key)
            apply(&settings)
        } catch {
            report(error)
        }
        publishWidget()
    }
}
