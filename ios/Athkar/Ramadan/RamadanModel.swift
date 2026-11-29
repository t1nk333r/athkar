import AthkarCore
import Foundation
import Observation

/// «رمضان»'s two settings (plans/reference-app-adoption.md, slice D): the iftar, suhoor and Eid reminders
/// (`ramadan_reminders`) and «أيام القضاء», the fasts owed (`qada_owed`). Isha in Ramadan is a calculation setting and
/// lives in ``PrayerTimesModel``. A change is shown only once it is stored; a refused one is reported and changes
/// nothing.
@MainActor
@Observable
final class RamadanModel {
    private(set) var reminders: RamadanReminders
    private(set) var qadaOwed: Int

    @ObservationIgnored private let repository: SettingsRepository
    @ObservationIgnored private let report: (any Error) -> Void
    /// After a reminder is turned on (`true`) or off: the app asks for permission and replans.
    @ObservationIgnored var didChangeReminders: (Bool) async -> Void = { _ in }

    init(repository: SettingsRepository, report: @escaping (any Error) -> Void) throws {
        self.repository = repository
        self.report = report
        reminders = try repository.value(for: .ramadanReminders)
        qadaOwed = try repository.value(for: .qadaOwed)
    }

    func setReminder(_ kind: RamadanReminders.Kind, enabled: Bool) async {
        var next = reminders
        next[kind] = enabled
        do {
            try repository.set(next, for: .ramadanReminders)
        } catch {
            report(error)
            return
        }
        reminders = next
        await didChangeReminders(enabled)
    }

    /// Adds `delta` fasts owed (negative: one was made up), kept within ``RamadanReminders/qadaRange``.
    func changeQada(by delta: Int) {
        let range = RamadanReminders.qadaRange
        let next = min(max(qadaOwed + delta, range.lowerBound), range.upperBound)
        guard next != qadaOwed else { return }
        do {
            try repository.set(next, for: .qadaOwed)
            qadaOwed = next
        } catch {
            report(error)
        }
    }

    /// After a backup import or «حذف كل البيانات».
    func reload() {
        do {
            reminders = try repository.value(for: .ramadanReminders)
            qadaOwed = try repository.value(for: .qadaOwed)
        } catch {
            report(error)
        }
    }
}

/// «رمضان»'s wording, shared by its screen and its notifications.
enum RamadanText {
    static func title(_ kind: RamadanReminders.Kind) -> String {
        switch kind {
        case .iftar: "منبه الإفطار"
        case .suhoor: "منبه السحور"
        case .eid: "منبه العيد"
        }
    }

    /// «نبّهني قبل المغرب بنصف ساعة».
    static func lead(_ kind: RamadanReminders.Kind) -> String {
        switch kind {
        case .iftar: "نبّهني قبل المغرب بنصف ساعة"
        case .suhoor: "نبّهني قبل الفجر بساعة"
        case .eid: "نبّهني قبل الشروق بنصف ساعة"
        }
    }

    static func body(_ kind: RamadanReminders.Kind) -> String {
        switch kind {
        case .iftar: "بقيت نصف ساعة على أذان المغرب."
        case .suhoor: "بقيت ساعة على أذان الفجر، وقت السحور."
        case .eid: "بقيت نصف ساعة على الشروق، فاستعدّ لصلاة العيد."
        }
    }

    static func ramadanIsha(_ choice: RamadanIsha) -> String {
        switch choice {
        case .automatic: "حسب طريقة الحساب"
        case .calculated: "الوقت الأصلي"
        case .maghribPlus90: "ساعة ونصف بعد المغرب"
        case .maghribPlus120: "ساعتان بعد المغرب"
        }
    }

    static func ramadanIshaDetail(_ choice: RamadanIsha, method: CalculationMethod) -> String? {
        switch choice {
        case .automatic:
            method == .ummAlQura ? "أم القرى: ساعتان بعد المغرب في رمضان" : "كما في سائر الأيام"
        case .calculated: "كما في سائر الأيام"
        case .maghribPlus90, .maghribPlus120: nil
        }
    }
}
