import Foundation

/// Which PWA wrote a backup file (`meta.app`).
public enum BackupApp: String, Codable, Sendable, CaseIterable {
    case athkarPWA = "athkar-pwa"
    case ruqyahPWA = "ruqyah-pwa"
}

public enum BackupError: Error, Equatable, Sendable {
    /// Not JSON, or JSON that does not have the envelope's shape.
    case malformed(String)
    /// `meta.format` is not one this version reads (1 or 2), or not the one the caller asked for.
    case unsupportedFormat(Int)
    /// Well-formed JSON that breaks a rule of spec/backup/envelope-v1.schema.json.
    case invalid(path: String, reason: String)
}

/// `athkar-backup` format 1 (spec/backup/envelope-v1.md, envelope-v1.schema.json).
///
/// Optional properties are sections or keys that may be absent; they are omitted when encoding. Keys the
/// schema requires but allows to be `null` are non-optional in shape: they are always written, as `null`
/// when empty. Instants are `Date`, read and written in the `toISOString()` form only by `decode(_:)` and
/// `encoded()`, so use those rather than a bare `JSONDecoder`/`JSONEncoder`.
public struct BackupEnvelope: Codable, Equatable, Sendable {
    public var meta: Meta
    public var adhkar: Adhkar?
    public var ruqyah: Ruqyah?
    public var reminders: Reminders?
    public var preferences: Preferences?

    public init(meta: Meta, adhkar: Adhkar? = nil, ruqyah: Ruqyah? = nil, reminders: Reminders? = nil,
                preferences: Preferences? = nil) {
        self.meta = meta
        self.adhkar = adhkar
        self.ruqyah = ruqyah
        self.reminders = reminders
        self.preferences = preferences
    }

    public static let format = 1

    public struct Meta: Codable, Equatable, Sendable {
        public var format: Int
        public var app: BackupApp
        public var exportedAt: Date
        /// IANA zone every `date` field is local to.
        public var timeZone: String

        public init(app: BackupApp, exportedAt: Date, timeZone: String) {
            self.format = BackupEnvelope.format
            self.app = app
            self.exportedAt = exportedAt
            self.timeZone = timeZone
        }
    }

    /// `{morning, evening}` pair; both keys are required.
    public struct PerPeriod<Value: Codable & Equatable & Sendable>: Codable, Equatable, Sendable {
        public var morning: Value
        public var evening: Value

        public init(morning: Value, evening: Value) {
            self.morning = morning
            self.evening = evening
        }

        public subscript(period: Period) -> Value {
            get { period == .morning ? morning : evening }
            set { if period == .morning { morning = newValue } else { evening = newValue } }
        }
    }

    public struct Adhkar: Codable, Equatable, Sendable {
        public var today: Today
        /// Newest first, at most 7, all before `today.date`.
        public var history: [HistoryEntry]

        public init(today: Today, history: [HistoryEntry]) {
            self.today = today
            self.history = history
        }

        /// `athkar-progress-v2` for the export's local date.
        public struct Today: Codable, Equatable, Sendable {
            public var date: String
            /// Item ID → tap count, as numbers: not floored, may exceed the target.
            public var progress: PerPeriod<[String: Double]>
            /// Item ID → chosen target.
            public var targets: PerPeriod<[String: Double]>
            public var completedAt: PerPeriod<Date?>
            public var manualCompletion: PerPeriod<Bool>

            public init(date: String, progress: PerPeriod<[String: Double]>, targets: PerPeriod<[String: Double]>,
                        completedAt: PerPeriod<Date?>, manualCompletion: PerPeriod<Bool>) {
                self.date = date
                self.progress = progress
                self.targets = targets
                self.completedAt = completedAt
                self.manualCompletion = manualCompletion
            }
        }

        public struct HistoryEntry: Codable, Equatable, Sendable {
            public var date: String
            public var morning: Bool
            public var evening: Bool
            public var morningAt: Date?
            public var eveningAt: Date?

            public init(date: String, morning: Bool, evening: Bool, morningAt: Date?, eveningAt: Date?) {
                self.date = date
                self.morning = morning
                self.evening = evening
                self.morningAt = morningAt
                self.eveningAt = eveningAt
            }

            private enum CodingKeys: String, CodingKey {
                case date, morning, evening, morningAt, eveningAt
            }

            public init(from decoder: any Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                date = try container.decode(String.self, forKey: .date)
                morning = try container.decode(Bool.self, forKey: .morning)
                evening = try container.decode(Bool.self, forKey: .evening)
                morningAt = try container.decode(Date?.self, forKey: .morningAt)
                eveningAt = try container.decode(Date?.self, forKey: .eveningAt)
            }

            public func encode(to encoder: any Encoder) throws {
                var container = encoder.container(keyedBy: CodingKeys.self)
                try container.encode(date, forKey: .date)
                try container.encode(morning, forKey: .morning)
                try container.encode(evening, forKey: .evening)
                try container.encode(morningAt, forKey: .morningAt)
                try container.encode(eveningAt, forKey: .eveningAt)
            }
        }
    }

    public struct Ruqyah: Codable, Equatable, Sendable {
        public var today: Today
        /// Local date → completion, at most 365, none after `today.date`.
        public var history: [String: HistoryEntry]

        public init(today: Today, history: [String: HistoryEntry]) {
            self.today = today
            self.history = history
        }

        /// `ruqyah-daily-v1` for the export's local date.
        public struct Today: Codable, Equatable, Sendable {
            public var date: String
            /// Segment ID → count, already clamped to the segment's `repeat`.
            public var counts: [String: Int]

            public init(date: String, counts: [String: Int]) {
                self.date = date
                self.counts = counts
            }
        }

        public struct HistoryEntry: Codable, Equatable, Sendable {
            public var completedAt: Date

            public init(completedAt: Date) {
                self.completedAt = completedAt
            }
        }
    }

    /// `athkar-reminders-v2`.
    public struct Reminders: Codable, Equatable, Sendable {
        public var morning: Toggle
        public var evening: Toggle
        public var calculationMethod: CalculationMethod
        public var asrSchool: AsrSchool
        /// Local date each period's reminder was last shown.
        public var lastShown: PerPeriod<String?>
        /// Present only when the user chose to include it in this export.
        public var location: Location?

        public init(morning: Toggle, evening: Toggle, calculationMethod: CalculationMethod, asrSchool: AsrSchool,
                    lastShown: PerPeriod<String?>, location: Location?) {
            self.morning = morning
            self.evening = evening
            self.calculationMethod = calculationMethod
            self.asrSchool = asrSchool
            self.lastShown = lastShown
            self.location = location
        }

        public subscript(period: Period) -> Toggle {
            period == .morning ? morning : evening
        }

        public struct Toggle: Codable, Equatable, Sendable {
            public var enabled: Bool

            public init(enabled: Bool) {
                self.enabled = enabled
            }
        }

        public struct Location: Codable, Equatable, Sendable {
            public var latitude: Double
            public var longitude: Double
            public var updatedAt: Date?

            public init(latitude: Double, longitude: Double, updatedAt: Date?) {
                self.latitude = latitude
                self.longitude = longitude
                self.updatedAt = updatedAt
            }

            private enum CodingKeys: String, CodingKey {
                case latitude, longitude, updatedAt
            }

            public init(from decoder: any Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                latitude = try container.decode(Double.self, forKey: .latitude)
                longitude = try container.decode(Double.self, forKey: .longitude)
                updatedAt = try container.decode(Date?.self, forKey: .updatedAt)
            }

            public func encode(to encoder: any Encoder) throws {
                var container = encoder.container(keyedBy: CodingKeys.self)
                try container.encode(latitude, forKey: .latitude)
                try container.encode(longitude, forKey: .longitude)
                try container.encode(updatedAt, forKey: .updatedAt)
            }
        }
    }

    /// Effective appearance and deck preferences. `longOrder` and `longOrderPromptAnswered` are athkar only;
    /// `advanceUnfinished` is athkar only and optional: the PWA writes it only when it is on.
    /// `colourTheme` is athkar only and optional: the athkar PWA writes it only when it is not «الكلاسيكي».
    public struct Preferences: Codable, Equatable, Sendable {
        public var theme: Theme
        public var textSize: TextSize
        public var lineSpacing: LineSpacing
        public var haptics: Bool
        public var longOrder: LongOrder?
        public var longOrderPromptAnswered: Bool?
        public var advanceUnfinished: Bool?
        public var colourTheme: ColourTheme?

        public init(theme: Theme, textSize: TextSize, lineSpacing: LineSpacing, haptics: Bool,
                    longOrder: LongOrder? = nil, longOrderPromptAnswered: Bool? = nil,
                    colourTheme: ColourTheme? = nil, advanceUnfinished: Bool? = nil) {
            self.theme = theme
            self.textSize = textSize
            self.lineSpacing = lineSpacing
            self.haptics = haptics
            self.longOrder = longOrder
            self.longOrderPromptAnswered = longOrderPromptAnswered
            self.colourTheme = colourTheme
            self.advanceUnfinished = advanceUnfinished
        }
    }
}

// MARK: - Reading and writing files

extension BackupEnvelope {
    /// Decodes and validates a format 1 backup file, accepting and rejecting what tools/backup-validate.mjs does.
    /// `BackupJSON.parse` reads the text as `JSON.parse` does; `Codable` then decodes the parsed value, re-encoded as
    /// plain JSON. Use ``BackupFile/decode(_:)`` for a file of either format.
    public static func decode(_ data: Data) throws -> BackupEnvelope {
        let (root, json, format) = try BackupJSON.parse(data)
        guard format == Self.format else { throw BackupError.unsupportedFormat(format) }
        let envelope: BackupEnvelope
        do {
            envelope = try BackupJSON.decoder.decode(BackupEnvelope.self, from: json)
        } catch {
            throw BackupError.malformed(BackupJSON.describe(error))
        }
        // `Codable` ignores keys it does not know, and reads `null` as an absent optional; the schema forbids
        // both (`additionalProperties: false`, and no optional property allows `null`).
        try KeyShape.envelope.check(root, path: "")
        try envelope.validate()
        return envelope
    }

    /// Pretty-printed JSON with sorted keys and instants in `toISOString()` form.
    public func encoded() throws -> Data {
        try BackupJSON.encoder.encode(self)
    }

    /// The rules of envelope-v1.schema.json and tools/backup-validate.mjs that the types cannot express:
    /// sections per app, calendar dates, number ranges, list sizes, history order relative to `today`, item and
    /// segment IDs without U+0000, and the PWA's five calculation methods (`CalculationMethod` also has the
    /// native-only presets).
    func validate() throws {
        func invalid(_ path: String, _ reason: String) -> BackupError { .invalid(path: path, reason: reason) }
        func checkDate(_ value: String, _ path: String) throws {
            guard LocalDate.isValid(value) else { throw invalid(path, "\(value) is not a YYYY-MM-DD calendar date") }
        }
        /// JSON numbers the PWAs can write exactly: finite, non-negative, at most `Number.MAX_SAFE_INTEGER`.
        func checkCount(_ value: Double, _ path: String) throws {
            guard value.isFinite, value >= 0, value <= Self.maxSafeInteger else {
                throw invalid(path, "\(value) is not a count between 0 and 2^53 - 1")
            }
        }
        /// SQLite binds text up to the first U+0000, so such an ID would be stored truncated (and could collide).
        /// No content ID contains one.
        func checkID(_ id: String, _ path: String) throws {
            guard !id.utf8.contains(0) else { throw invalid(path, "contains U+0000") }
        }

        guard !meta.timeZone.isEmpty else { throw invalid("meta.timeZone", "empty") }

        let isAthkar = meta.app == .athkarPWA
        let sections: [(String, Bool)] = [("adhkar", adhkar != nil), ("ruqyah", ruqyah != nil),
                                          ("reminders", reminders != nil), ("preferences", preferences != nil)]
        let required: Set = isAthkar ? ["adhkar", "reminders", "preferences"] : ["ruqyah", "preferences"]
        for (name, present) in sections where present != required.contains(name) {
            throw invalid(name, present ? "not allowed for \(meta.app.rawValue)" : "missing")
        }
        if let preferences {
            for (name, present) in [("longOrder", preferences.longOrder != nil),
                                    ("longOrderPromptAnswered", preferences.longOrderPromptAnswered != nil)]
            where present != isAthkar {
                throw invalid("preferences.\(name)", present ? "athkar-pwa only" : "missing")
            }
            if preferences.advanceUnfinished != nil, !isAthkar {
                throw invalid("preferences.advanceUnfinished", "athkar-pwa only")
            }
            if preferences.colourTheme != nil, !isAthkar {
                throw invalid("preferences.colourTheme", "athkar-pwa only")
            }
        }

        if let adhkar {
            let today = adhkar.today.date
            try checkDate(today, "adhkar.today.date")
            for period in Period.allCases {
                for (name, values) in [("progress", adhkar.today.progress[period]),
                                       ("targets", adhkar.today.targets[period])] {
                    for (itemId, value) in values {
                        let path = "adhkar.today.\(name).\(period.rawValue).\(itemId)"
                        try checkID(itemId, path)
                        try checkCount(value, path)
                    }
                }
            }
            guard adhkar.history.count <= 7 else { throw invalid("adhkar.history", "more than 7 entries") }
            var newer = today
            for (index, entry) in adhkar.history.enumerated() {
                try checkDate(entry.date, "adhkar.history[\(index)].date")
                guard entry.date < newer else {
                    throw invalid("adhkar.history[\(index)].date",
                                  "\(entry.date) is not before \(index == 0 ? "today.date" : "the previous entry")")
                }
                newer = entry.date
            }
        }

        if let ruqyah {
            let today = ruqyah.today.date
            try checkDate(today, "ruqyah.today.date")
            for (segmentId, count) in ruqyah.today.counts {
                try checkID(segmentId, "ruqyah.today.counts.\(segmentId)")
                try checkCount(Double(count), "ruqyah.today.counts.\(segmentId)")
            }
            guard ruqyah.history.count <= 365 else { throw invalid("ruqyah.history", "more than 365 entries") }
            for date in ruqyah.history.keys.sorted() {
                try checkDate(date, "ruqyah.history.\(date)")
                guard date <= today else { throw invalid("ruqyah.history.\(date)", "after today.date") }
            }
        }

        if let reminders {
            guard reminders.calculationMethod.isPWAMethod else {
                throw invalid("reminders.calculationMethod", "\(reminders.calculationMethod.rawValue) is not a PWA method")
            }
            for period in Period.allCases {
                if let date = reminders.lastShown[period] {
                    try checkDate(date, "reminders.lastShown.\(period.rawValue)")
                }
            }
            if let location = reminders.location {
                guard (-90...90).contains(location.latitude) else {
                    throw invalid("reminders.location.latitude", "\(location.latitude) is out of range")
                }
                guard (-180...180).contains(location.longitude) else {
                    throw invalid("reminders.location.longitude", "\(location.longitude) is out of range")
                }
            }
        }
    }

    /// `Number.MAX_SAFE_INTEGER`.
    static let maxSafeInteger: Double = 9_007_199_254_740_991
}

/// The object keys envelope-v1.schema.json allows, and where it allows `null`, for rejecting unknown keys at any
/// depth and `null` in place of an optional section or key. Types and required keys are checked by `Codable`,
/// which reads `null` for an `Optional` as absent; this looks only at key names and `null`.
indirect enum KeyShape: Sendable {
    /// A scalar, not `null`.
    case value
    /// A scalar or `null`.
    case nullable
    /// An object with exactly these optional keys.
    case object([String: KeyShape])
    /// An object with arbitrary keys (item IDs, dates) whose values have one shape.
    case map(KeyShape)
    case list(KeyShape)

    static let envelope: KeyShape = {
        let perPeriod = KeyShape.object(["morning": .value, "evening": .value])
        let nullablePerPeriod = KeyShape.object(["morning": .nullable, "evening": .nullable])
        let countsPerPeriod = KeyShape.object(["morning": .map(.value), "evening": .map(.value)])
        let toggle = KeyShape.object(["enabled": .value])
        return .object([
            "meta": .object(["format": .value, "app": .value, "exportedAt": .value, "timeZone": .value]),
            "adhkar": .object([
                "today": .object([
                    "date": .value, "progress": countsPerPeriod, "targets": countsPerPeriod,
                    "completedAt": nullablePerPeriod, "manualCompletion": perPeriod,
                ]),
                "history": .list(.object([
                    "date": .value, "morning": .value, "evening": .value, "morningAt": .nullable,
                    "eveningAt": .nullable,
                ])),
            ]),
            "ruqyah": .object([
                "today": .object(["date": .value, "counts": .map(.value)]),
                "history": .map(.object(["completedAt": .value])),
            ]),
            "reminders": .object([
                "morning": toggle, "evening": toggle, "calculationMethod": .value, "asrSchool": .value,
                "lastShown": nullablePerPeriod,
                "location": .object(["latitude": .value, "longitude": .value, "updatedAt": .nullable]),
            ]),
            "preferences": .object([
                "theme": .value, "textSize": .value, "lineSpacing": .value, "haptics": .value,
                "longOrder": .value, "longOrderPromptAnswered": .value, "advanceUnfinished": .value, "colourTheme": .value,
            ]),
        ])
    }()

    /// Throws `.invalid` for the first key `json` has that the shape does not allow, or the first `null` where
    /// the shape does not allow one. `json` has already decoded as a `BackupEnvelope`, so non-null container
    /// types match the shape.
    func check(_ json: SessionState.StoredValue, path: String) throws {
        func child(_ key: String) -> String { path.isEmpty ? key : "\(path).\(key)" }
        if json == .null {
            guard case .nullable = self else { throw BackupError.invalid(path: path, reason: "null is not allowed") }
            return
        }
        switch self {
        case .value, .nullable:
            return
        case let .object(keys):
            guard case let .object(object) = json else { return }
            for key in object.keys.sorted() {
                guard let shape = keys[key] else {
                    throw BackupError.invalid(path: child(key), reason: "unknown key")
                }
                try shape.check(object[key]!, path: child(key))
            }
        case let .map(shape):
            guard case let .object(object) = json else { return }
            for key in object.keys.sorted() { try shape.check(object[key]!, path: child(key)) }
        case let .list(shape):
            guard case let .array(list) = json else { return }
            for (index, element) in list.enumerated() { try shape.check(element, path: "\(path)[\(index)]") }
        }
    }
}
