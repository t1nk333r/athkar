import Foundation
import GRDB

public enum Theme: String, Codable, Sendable, CaseIterable {
    case system, light, dark
}

/// The app's colours (`ColourTheme` in the app's Palette): «الكلاسيكي», paper and ink with a terracotta accent;
/// «الأزرق», navy with a red accent; «أسود», black for OLED screens in the dark appearance and the classic colours in
/// the light one. Independent of ``Theme``, which picks light or dark.
public enum ColourTheme: String, Codable, Sendable, CaseIterable {
    case classic, navy, amoled
}

public enum TextSize: String, Codable, Sendable, CaseIterable {
    case small, medium, large
}

public enum LineSpacing: String, Codable, Sendable, CaseIterable {
    case compact, comfortable, wide
}

/// Deck order for long adhkar (the PWA's `athkar-long-order-v1`).
public enum LongOrder: String, Codable, Sendable, CaseIterable {
    case last, original
}

/// A typed `settings` key. `defaultValue` is what readers get when no row exists; it is never written.
public struct SettingKey<Value: Codable & Sendable>: Sendable {
    public let name: String
    public let defaultValue: Value

    public init(name: String, defaultValue: Value) {
        self.name = name
        self.defaultValue = defaultValue
    }
}

// Defaults are the PWAs' effective values when nothing is stored.
extension SettingKey where Value == Theme {
    public static var theme: Self { Self(name: "theme", defaultValue: .system) }
}

extension SettingKey where Value == ColourTheme {
    public static var colourTheme: Self { Self(name: "colour_theme", defaultValue: .classic) }
}

extension SettingKey where Value == TextSize {
    public static var textSize: Self { Self(name: "text_size", defaultValue: .medium) }
}

extension SettingKey where Value == LineSpacing {
    public static var lineSpacing: Self { Self(name: "line_spacing", defaultValue: .comfortable) }
}

extension SettingKey where Value == LongOrder {
    public static var longOrder: Self { Self(name: "long_order", defaultValue: .original) }
}

extension SettingKey where Value == CalculationMethod {
    public static var calculationMethod: Self { Self(name: "calculation_method", defaultValue: .mwl) }
}

extension SettingKey where Value == AsrSchool {
    public static var asrSchool: Self { Self(name: "asr_school", defaultValue: .standard) }
}

extension SettingKey where Value == HighLatitudeRule {
    /// The PWA's fixed Fajr clamp, and the closest rule to it in P1 (spec/prayer-times/README.md).
    public static var highLatitudeRule: Self { Self(name: "high_latitude_rule", defaultValue: .twilightAngle) }
}

extension SettingKey where Value == PrayerAdjustments {
    public static var prayerAdjustments: Self { Self(name: "prayer_adjustments", defaultValue: PrayerAdjustments()) }
}

extension SettingKey where Value == RamadanIsha {
    public static var ramadanIsha: Self { Self(name: "ramadan_isha", defaultValue: .automatic) }
}

extension SettingKey where Value == RamadanReminders {
    /// «منبه الإفطار», «منبه السحور» and «منبه العيد» (``RamadanReminders``).
    public static var ramadanReminders: Self { Self(name: "ramadan_reminders", defaultValue: RamadanReminders()) }
}

extension SettingKey where Value == ExitReminders {
    /// «قبل اصفرار الشمس» and «قبل منتصف الليل» (``ExitReminders``).
    public static var exitReminders: Self { Self(name: "exit_reminders", defaultValue: ExitReminders()) }
}

extension SettingKey where Value == AdhkarFollowUps {
    /// «إعادة التذكير» (``AdhkarFollowUps``).
    public static var adhkarFollowUps: Self { Self(name: "adhkar_follow_ups", defaultValue: AdhkarFollowUps()) }
}

extension SettingKey where Value == AdhanSound {
    /// «صوت الأذان» (``AdhanSound``): native only.
    public static var adhanSound: Self { Self(name: "adhan_sound", defaultValue: .system) }
}

extension SettingKey where Value == IqamaDelays {
    public static var iqamaDelays: Self { Self(name: "iqama_delays", defaultValue: IqamaDelays()) }
}

extension SettingKey where Value == Int {
    public static var hijriOffset: Self { Self(name: "hijri_offset", defaultValue: 0) }
    /// The «مسبحة» target (`athkar-tasbih-v1.target`): 1…9999, or 0 for «بلا هدف» (the PWA's `null`). A preference:
    /// resets keep it.
    public static var tasbihTarget: Self { Self(name: "tasbih_target", defaultValue: 33) }
    /// «أيام القضاء»: the fasts the user owes, 0…``RamadanReminders/qadaRange``. Stays on the device; a backup
    /// carries it, the diagnostics never do.
    public static var qadaOwed: Self { Self(name: "qada_owed", defaultValue: 0) }
    /// «عدّاد الصلاة»: on iOS 26 and later, the minutes before each adhan its Live Activity appears
    /// (``PrayerActivityItem``), or 0 for none. Native only.
    public static var prayerActivity: Self { Self(name: "prayer_activity", defaultValue: 0) }
}

extension SettingKey where Value == Bool {
    public static var haptics: Self { Self(name: "haptics", defaultValue: true) }
    public static var longOrderPromptAnswered: Self { Self(name: "long_order_prompt_answered", defaultValue: false) }
    /// The home header shows the prayer row (current prayer, Hijri date, next prayer) instead of the title.
    public static var homePrayerRow: Self { Self(name: "home_prayer_row", defaultValue: true) }
    /// «التنقل دون إكمال العدد»: «التالي» and a forward swipe leave a card whose count is not finished, in every deck,
    /// without counting it (the PWA's `athkar-advance-unfinished-v1`).
    public static var advanceUnfinished: Self { Self(name: "advance_unfinished", defaultValue: false) }
    /// «منبّه» in «تنبيهات الصلاة»: on iOS 26 and later, each prayer's reminder rings as an AlarmKit alarm instead of
    /// arriving as a notification. Native only.
    public static var prayerAlarm: Self { Self(name: "prayer_alarm", defaultValue: false) }
}

extension SettingKey where Value == String {
    /// The «سور» sura shown (`athkar-suwar-v1.selected`). A preference: resets keep it.
    public static var suwarSelectedSura: Self { Self(name: "suwar_selected_sura", defaultValue: "kahf") }
    /// The «مسبحة» phrase counted (`athkar-tasbih-v1.selected`): a preset ID, or `c:` and a saved phrase. A
    /// preference: resets keep it.
    public static var tasbihSelected: Self { Self(name: "tasbih_selected", defaultValue: "subhan") }
}

extension SettingKey where Value == [String] {
    /// The «مسبحة» saved phrases (`athkar-tasbih-v1.custom`), newest first, at most eight. A preference: resets keep
    /// them.
    public static var tasbihCustomPhrases: Self { Self(name: "tasbih_custom_phrases", defaultValue: []) }
}

/// Who wrote a `settings` row. Import precedence: native > athkar-pwa > ruqyah-pwa; ties keep the existing row.
enum SettingOrigin: String, Codable, Sendable, DatabaseValueConvertible {
    case native
    case athkarPWA = "athkar-pwa"
    case ruqyahPWA = "ruqyah-pwa"

    var precedence: Int {
        switch self {
        case .native: 2
        case .athkarPWA: 1
        case .ruqyahPWA: 0
        }
    }
}

struct Setting: Equatable, StoredRecord {
    static let databaseTableName = "settings"

    var key: String
    var valueJson: String
    var origin: SettingOrigin
    var updatedAt: Date
}

public struct SettingsRepository: Sendable {
    let writer: any DatabaseWriter

    /// The stored value, or `key.defaultValue` when there is no row.
    public func value<Value>(for key: SettingKey<Value>) throws -> Value {
        try writer.read { try Self.value(in: $0, for: key) } ?? key.defaultValue
    }

    /// Writes a value chosen in the app. Native rows are never overwritten by an import.
    public func set<Value>(_ value: Value, for key: SettingKey<Value>, at now: Date = Date()) throws {
        let json = try Self.json(value)
        try writer.write { db in
            try Setting(key: key.name, valueJson: json, origin: .native, updatedAt: now).upsert(db)
        }
    }

    /// Writes the answer to the one-time long-order question: the chosen order and the answered flag commit in one
    /// transaction, or neither row changes.
    public func setLongOrderDecision(_ value: LongOrder, at now: Date = Date()) throws {
        let order = try Self.json(value)
        let answered = try Self.json(true)
        try writer.write { db in
            try Setting(key: SettingKey<LongOrder>.longOrder.name, valueJson: order, origin: .native,
                        updatedAt: now).upsert(db)
            try Setting(key: SettingKey<Bool>.longOrderPromptAnswered.name, valueJson: answered, origin: .native,
                        updatedAt: now).upsert(db)
        }
    }

    public func removeValue<Value>(for key: SettingKey<Value>) throws {
        try writer.write { _ = try Setting.deleteOne($0, key: key.name) }
    }

    static func value<Value>(in db: Database, for key: SettingKey<Value>) throws -> Value? {
        guard let row = try Setting.fetchOne(db, key: key.name) else { return nil }
        return try JSONDecoder().decode(Value.self, from: Data(row.valueJson.utf8))
    }

    /// Writes an imported value unless the existing row's origin takes precedence (or ties). `true` when written.
    @discardableResult
    static func importValue<Value>(_ value: Value, for key: SettingKey<Value>, in db: Database,
                                   origin: SettingOrigin, updatedAt: Date) throws -> Bool {
        if let existing = try Setting.fetchOne(db, key: key.name), existing.origin.precedence >= origin.precedence {
            return false
        }
        try Setting(key: key.name, valueJson: try json(value), origin: origin, updatedAt: updatedAt).upsert(db)
        return true
    }

    static func json<Value: Encodable>(_ value: Value) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }
}
