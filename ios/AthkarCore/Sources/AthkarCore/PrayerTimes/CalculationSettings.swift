import Foundation
import GRDB

/// Calculation methods (NATIVE_APP_PLAN.md §7.3). The PWA's `prayerCalculationMethods` keys come first and are
/// surfaced first; the rest are the adhan-swift presets the PWA does not offer. Parameters per method, including
/// Isha, are listed in spec/prayer-times/README.md.
public enum CalculationMethod: String, Codable, Sendable, CaseIterable {
    case mwl
    case ummAlQura = "umm-al-qura"
    case egyptian
    case karachi
    case northAmerica = "north-america"
    case dubai
    case moonsightingCommittee = "moonsighting-committee"
    case kuwait
    case qatar
    case singapore
    case tehran
    case turkey

    /// Beyond this latitude, north or south, Umm al-Qura's fixed 90-minute Isha can fall after the next Fajr in
    /// summer; there an unset method is `mwl`, whose angle-based Isha the high-latitude rule bounds.
    public static let ummAlQuraLatitudeLimit = 48.0

    /// What the app calculates with while the user has not chosen a method: Umm al-Qura, except beyond
    /// ``ummAlQuraLatitudeLimit`` (content owner's decision, 2026-09-26). The PWAs, and the settings key's
    /// `defaultValue`, stay `mwl`.
    public static func unsetDefault(latitude: Double?) -> CalculationMethod {
        guard let latitude else { return .ummAlQura }
        return abs(latitude) > ummAlQuraLatitudeLimit ? .mwl : .ummAlQura
    }

    /// The methods the PWA offers; backup envelope v1 carries only these.
    public var isPWAMethod: Bool {
        switch self {
        case .mwl, .ummAlQura, .egyptian, .karachi, .northAmerica: true
        case .dubai, .moonsightingCommittee, .kuwait, .qatar, .singapore, .tehran, .turkey: false
        }
    }
}

/// The PWA's `asrShadowFactors` keys: shadow factor 1 (standard) or 2 (hanafi).
public enum AsrSchool: String, Codable, Sendable, CaseIterable {
    case standard, hanafi
}

/// How Fajr and Isha are bounded when twilight is long or never ends: Fajr is never earlier than sunrise minus a
/// portion of the night, Isha never later than sunset plus a portion (adhan-swift's three rules).
public enum HighLatitudeRule: String, Codable, Sendable, CaseIterable {
    /// Portion 1/2.
    case middleOfTheNight = "middle-of-the-night"
    /// Portion 1/7.
    case seventhOfTheNight = "seventh-of-the-night"
    /// Portion angle/60: the PWA's fixed Fajr clamp (spec/prayer-times/README.md).
    case twilightAngle = "twilight-angle"
}

/// Isha in Ramadan (plans/reference-app-adoption.md, slice D). Some mosques delay Isha in Ramadan for the
/// congregation, so the user can set it to what their mosque does.
public enum RamadanIsha: String, Codable, Sendable, CaseIterable {
    /// The method's own rule: Umm al-Qura puts Isha 120 minutes after Maghrib, every other method changes nothing
    /// (spec/prayer-times/README.md, "Ramadan Isha").
    case automatic
    /// Isha as calculated on any other day, whatever the method.
    case calculated
    /// Isha 90 minutes after Maghrib.
    case maghribPlus90 = "maghrib-90"
    /// Isha 120 minutes after Maghrib.
    case maghribPlus120 = "maghrib-120"

    /// Minutes from Maghrib to Isha on a Ramadan day for `method`, or `nil` to keep the method's Isha.
    public func interval(for method: CalculationMethod) -> Int? {
        switch self {
        case .automatic: method == .ummAlQura ? 120 : nil
        case .calculated: nil
        case .maghribPlus90: 90
        case .maghribPlus120: 120
        }
    }
}

/// Whole minutes added to each computed time; negative is earlier.
public struct PrayerAdjustments: Codable, Equatable, Sendable {
    public var fajr: Int
    public var sunrise: Int
    public var dhuhr: Int
    public var asr: Int
    public var maghrib: Int
    public var isha: Int

    public init(fajr: Int = 0, sunrise: Int = 0, dhuhr: Int = 0, asr: Int = 0, maghrib: Int = 0, isha: Int = 0) {
        self.fajr = fajr
        self.sunrise = sunrise
        self.dhuhr = dhuhr
        self.asr = asr
        self.maghrib = maghrib
        self.isha = isha
    }
}

/// The calculation profile (§7.3). Each field is its own `settings` key (spec/schema.md): read the profile with
/// `SettingsRepository.calculationSettings()`, and write the field the user chose with `set(_:for:)` on its key. That
/// records an explicit choice even when it equals the default, so a later PWA import cannot override it, while
/// fields the user never touched keep no row and still take an import.
public struct CalculationSettings: Codable, Equatable, Sendable {
    public var method: CalculationMethod
    public var asrSchool: AsrSchool
    public var highLatitudeRule: HighLatitudeRule
    public var adjustments: PrayerAdjustments
    /// Days added to the computed Hijri date. It also decides which days are Ramadan, when ``ramadanIsha`` applies and
    /// the iftar and suhoor reminders fire, and the days of the Eid reminder.
    public var hijriOffset: Int
    /// Isha on the days that offset date counts as Ramadan.
    public var ramadanIsha: RamadanIsha

    /// Defaults are the settings keys' defaults: the PWA's behaviour.
    public init(method: CalculationMethod = SettingKey.calculationMethod.defaultValue,
                asrSchool: AsrSchool = SettingKey.asrSchool.defaultValue,
                highLatitudeRule: HighLatitudeRule = SettingKey.highLatitudeRule.defaultValue,
                adjustments: PrayerAdjustments = SettingKey.prayerAdjustments.defaultValue,
                hijriOffset: Int = SettingKey.hijriOffset.defaultValue,
                ramadanIsha: RamadanIsha = SettingKey.ramadanIsha.defaultValue) {
        self.method = method
        self.asrSchool = asrSchool
        self.highLatitudeRule = highLatitudeRule
        self.adjustments = adjustments
        self.hijriOffset = hijriOffset
        self.ramadanIsha = ramadanIsha
    }
}

extension SettingsRepository {
    /// The stored profile, with each key's default where no row exists. This is the profile a backup exports.
    public func calculationSettings() throws -> CalculationSettings {
        try calculationSettings(unsetMethod: SettingKey.calculationMethod.defaultValue)
    }

    /// The profile to calculate with at `latitude`: as ``calculationSettings()``, except that an unset method is
    /// ``CalculationMethod/unsetDefault(latitude:)``.
    public func calculationSettings(latitude: Double?) throws -> CalculationSettings {
        try calculationSettings(unsetMethod: CalculationMethod.unsetDefault(latitude: latitude))
    }

    private func calculationSettings(unsetMethod: CalculationMethod) throws -> CalculationSettings {
        try writer.read { db in
            func value<Value>(_ key: SettingKey<Value>) throws -> Value {
                try Self.value(in: db, for: key) ?? key.defaultValue
            }
            return CalculationSettings(method: try Self.value(in: db, for: .calculationMethod) ?? unsetMethod,
                                       asrSchool: try value(.asrSchool),
                                       highLatitudeRule: try value(.highLatitudeRule),
                                       adjustments: try value(.prayerAdjustments),
                                       hijriOffset: try value(.hijriOffset),
                                       ramadanIsha: try value(.ramadanIsha))
        }
    }
}
