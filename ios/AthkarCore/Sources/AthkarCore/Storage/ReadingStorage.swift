import Foundation
import GRDB

/// A reading deck (spec/sessions/deck-definition.md §12): «أذكار النوم» (the PWA's `athkar-sleep-v1`), «الصلاة على
/// النبي ﷺ» (`athkar-salawat-v1`), «أذكار الاستيقاظ» (`athkar-waking-v1`), and «أذكار بعد الصلاة» as one deck for each
/// prayer (`athkar-after-fajr-v1` …, §13). The raw value keys its rows in `reading_item_progress` and `reading_days`.
public enum ReadingDeck: String, CaseIterable, Codable, Sendable, DatabaseValueConvertible {
    case sleep, salawat, waking
    case afterFajr = "after-fajr"
    case afterDhuhr = "after-dhuhr"
    case afterAsr = "after-asr"
    case afterMaghrib = "after-maghrib"
    case afterIsha = "after-isha"

    /// The prayer whose adhkar the deck holds, or `nil` for another deck.
    public var prayer: ObligatoryPrayer? {
        switch self {
        case .sleep, .salawat, .waking: nil
        case .afterFajr: .fajr
        case .afterDhuhr: .dhuhr
        case .afterAsr: .asr
        case .afterMaghrib: .maghrib
        case .afterIsha: .isha
        }
    }

    /// The five after-prayer decks, in prayer order.
    public static let afterPrayer = allCases.filter { $0.prayer != nil }

    /// The pack's items that are not counted: the four situational sleep items, said when their occasion comes during
    /// the night rather than at bedtime (§12 "Situational sleep items"). The pack has no field for them yet, so both
    /// platforms list them in code. Salawat's opening card is not a pack item, so the list for it is empty.
    public var uncountedItemIDs: Set<String> {
        switch self {
        case .sleep: ["sleep-14", "sleep-15", "sleep-16", "sleep-17"]
        case .salawat, .waking, .afterFajr, .afterDhuhr, .afterAsr, .afterMaghrib, .afterIsha: []
        }
    }
}

/// One counted item of a reading deck on one local date (`athkar-sleep-v1.counts`, `athkar-salawat-v1.counts`). The
/// stored count is raw; readers clamp it to the item's target in the installed pack and ignore an item the pack does
/// not count.
public struct ReadingItemProgress: Equatable, Sendable, StoredRecord {
    public static let databaseTableName = "reading_item_progress"

    public var deck: ReadingDeck
    public var localDate: String
    /// The pack's item ID: `sleep-01`, `salawat-02`.
    public var itemId: String
    public var count: Int
    public var updatedAt: Date

    public init(deck: ReadingDeck, localDate: String, itemId: String, count: Int, updatedAt: Date) {
        self.deck = deck
        self.localDate = localDate
        self.itemId = itemId
        self.count = count
        self.updatedAt = updatedAt
    }
}

/// A reading deck recorded complete on one local date (`completedAt` for today, `history` for earlier days). The row
/// alone records the day complete: it is written with the count that completes the deck and deleted with any card
/// reset of that date, so completion follows the counters.
public struct ReadingDay: Equatable, Sendable, StoredRecord {
    public static let databaseTableName = "reading_days"

    public var deck: ReadingDeck
    public var localDate: String
    /// When every counted card first reached its target that day.
    public var completedAt: Date

    public init(deck: ReadingDeck, localDate: String, completedAt: Date) {
        self.deck = deck
        self.localDate = localDate
        self.completedAt = completedAt
    }
}

/// The reading decks' rows (spec/schema.md "Reading decks"), each deck apart from the other.
public struct ReadingRepository: Sendable {
    let writer: any DatabaseWriter

    /// Item ID → stored count of `deck` on `localDate` (`counts` for today).
    public func counts(_ deck: ReadingDeck, on localDate: String) throws -> [String: Int] {
        try writer.read { db in
            let rows = try ReadingItemProgress
                .filter(Column("deck") == deck && Column("local_date") == localDate)
                .fetchAll(db)
            return Dictionary(uniqueKeysWithValues: rows.map { ($0.itemId, $0.count) })
        }
    }

    /// The day record of `deck` on `localDate`, or `nil` when the day is not complete (`completedAt`).
    public func day(_ deck: ReadingDeck, on localDate: String) throws -> ReadingDay? {
        try writer.read { try ReadingDay.filter(Self.day(deck, localDate)).fetchOne($0) }
    }

    /// Stores one item's count, in one transaction with the day it completes: with
    /// `completingDayAt`, records `localDate` complete unless it already is, so the first completion time is kept.
    public func setCount(_ count: Int, for itemId: String, in deck: ReadingDeck, on localDate: String,
                         completingDayAt completedAt: Date? = nil, at now: Date = Date()) throws {
        try writer.write { db in
            try ReadingItemProgress(deck: deck, localDate: localDate, itemId: itemId, count: count, updatedAt: now)
                .upsert(db)
            if let completedAt, try ReadingDay.filter(Self.day(deck, localDate)).fetchCount(db) == 0 {
                try ReadingDay(deck: deck, localDate: localDate, completedAt: completedAt).insert(db)
            }
        }
    }

    /// The card reset: the item's count back to 0 and the date no longer complete, in one
    /// transaction.
    public func resetItem(_ itemId: String, in deck: ReadingDeck, on localDate: String, at now: Date = Date()) throws {
        try writer.write { db in
            try ReadingItemProgress(deck: deck, localDate: localDate, itemId: itemId, count: 0, updatedAt: now)
                .upsert(db)
            try ReadingDay.filter(Self.day(deck, localDate)).deleteAll(db)
        }
    }

    /// The scoped reset in one transaction: the counts and the day record of `localDate` are deleted (تقدم اليوم),
    /// and with a removal also every row of the deck it covers (هذا الأسبوع, كل شيء). Without a removal, earlier days
    /// keep their rows. The other decks are never touched.
    public func reset(_ deck: ReadingDeck, on localDate: String, removing removal: HistoryRemoval? = nil) throws {
        try reset([deck], on: localDate, removing: removal)
    }

    /// The same reset of several decks in one transaction: the five prayers of «أذكار بعد الصلاة».
    public func reset(_ decks: [ReadingDeck], on localDate: String, removing removal: HistoryRemoval? = nil) throws {
        try writer.write { db in
            let rows = decks.contains(Column("deck"))
            try ReadingItemProgress.filter(rows && Column("local_date") == localDate).deleteAll(db)
            try ReadingDay.filter(rows && Column("local_date") == localDate).deleteAll(db)
            if let removal {
                try ReadingItemProgress.filter(rows && removal.covers()).deleteAll(db)
                try ReadingDay.filter(rows && removal.covers()).deleteAll(db)
            }
        }
    }

    /// The row of `deck` on `localDate`. A filter rather than a key lookup, so a table that cannot be read fails with
    /// SQLite's error instead of GRDB's unique-key check.
    private static func day(_ deck: ReadingDeck, _ localDate: String) -> SQLExpression {
        Column("deck") == deck && Column("local_date") == localDate
    }

    /// How many recorded days `removal` covers, as the reset confirmations count them: the dates before `today` with
    /// a day record of `deck`. Today's record is today's progress.
    public func recordedDayCount(_ deck: ReadingDeck, _ removal: HistoryRemoval, before today: String) throws -> Int {
        try recordedDayCount([deck], removal, before: today)
    }

    /// The same count over several decks: a date counts once, however many of them it completed.
    public func recordedDayCount(_ decks: [ReadingDeck], _ removal: HistoryRemoval, before today: String) throws -> Int {
        try writer.read { db in
            let dates = try ReadingDay
                .filter(decks.contains(Column("deck")) && removal.covers() && Column("local_date") < today)
                .fetchAll(db)
                .map(\.localDate)
            return Set(dates).count
        }
    }
}
