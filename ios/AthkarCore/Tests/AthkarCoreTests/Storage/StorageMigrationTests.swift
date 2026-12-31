@testable import AthkarCore
import Foundation
import GRDB
import Testing

/// Each migration keeps the data of the version before it (spec/schema.md, "Migrations"): a database seeded at the
/// earlier version with a row in every table opens with those rows unchanged and the new tables empty.
struct StorageMigrationTests {
    /// One row per `v1` table.
    static let v1Rows = [
        """
        INSERT INTO settings VALUES ('theme', '"dark"', 'native', '2026-09-23T05:00:00.000Z')
        """,
        """
        INSERT INTO content_installs VALUES ('ruqyah', '1.0.1', 'abc', '2026-09-23T05:00:00.000Z')
        """,
        """
        INSERT INTO adhkar_days VALUES ('2026-09-23', 'morning', '2026-09-23T05:00:00.000Z', 'counters')
        """,
        """
        INSERT INTO adhkar_item_progress VALUES ('2026-09-23', 'morning', 'morning-02', 3, 3,
            '2026-09-23T05:00:00.000Z')
        """,
        """
        INSERT INTO ruqyah_days VALUES ('2026-09-22', '2026-09-22T04:55:00.000Z', 'import')
        """,
        """
        INSERT INTO ruqyah_segment_progress VALUES ('2026-09-23', 'qaf-23-29', 7, '2026-09-23T05:00:00.000Z')
        """,
        """
        INSERT INTO reminder_rules VALUES ('adhkar_morning', 'adhkar_morning', 'fajr', 60, NULL, 127, 1,
            '2026-09-23T05:00:00.000Z')
        """,
        """
        INSERT INTO reminder_state VALUES ('adhkar_morning', '2026-09-22')
        """,
        """
        INSERT INTO location_profiles VALUES (1, NULL, 21.42, 39.83, NULL, 'manual', NULL)
        """,
    ]

    @Test func v2KeepsEveryV1RowAndAddsAnEmptySuraTable() throws {
        var configuration = Configuration()
        configuration.foreignKeysEnabled = true
        let queue = try DatabaseQueue(configuration: configuration)
        try AppDatabase.migrator.migrate(queue, upTo: "v1")
        let v1Tables = try queue.read { db in
            try String.fetchAll(db, sql: """
                SELECT name FROM sqlite_master
                WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'grdb_%' ORDER BY name
                """)
        }
        #expect(v1Tables.count == Self.v1Rows.count)
        #expect(!v1Tables.contains("ruqyah_sura_days"))
        try queue.write { db in
            for sql in Self.v1Rows { try db.execute(sql: sql) }
        }
        let before = try Self.rows(of: v1Tables, in: queue)
        #expect(before.values.allSatisfy { $0.count == 1 })

        let database = try AppDatabase(queue)
        #expect(try Self.rows(of: v1Tables, in: queue) == before)
        #expect(try database.ruqyah.suraDays(on: "2026-09-23") == [:])
        #expect(try database.ruqyah.recordedDayCount(.all, before: "2026-09-23") == 1)
        let migrations = try queue.read { db in
            try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations ORDER BY identifier")
        }
        #expect(migrations == ["v1", "v2", "v3", "v4", "v5", "v6", "v7", "v8"])
    }

    @Test func v3KeepsEveryV2RowAndAddsEmptySuwarTables() throws {
        var configuration = Configuration()
        configuration.foreignKeysEnabled = true
        let queue = try DatabaseQueue(configuration: configuration)
        try AppDatabase.migrator.migrate(queue, upTo: "v2")
        let v2Tables = try queue.read { db in
            try String.fetchAll(db, sql: """
                SELECT name FROM sqlite_master
                WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'grdb_%' ORDER BY name
                """)
        }
        #expect(v2Tables.count == Self.v1Rows.count + 1)
        #expect(!v2Tables.contains("suwar_page_reads"))
        #expect(!v2Tables.contains("suwar_sura_days"))
        try queue.write { db in
            for sql in Self.v1Rows { try db.execute(sql: sql) }
            try db.execute(sql: "INSERT INTO ruqyah_sura_days VALUES ('2026-09-21', 'qaf', '2026-09-21T05:00:00.000Z')")
        }
        let before = try Self.rows(of: v2Tables, in: queue)
        #expect(before.values.allSatisfy { $0.count == 1 })

        let database = try AppDatabase(queue)
        #expect(try Self.rows(of: v2Tables, in: queue) == before)
        #expect(try database.ruqyah.recordedDayCount(.all, before: "2026-09-23") == 2)
        #expect(try database.suwar.readPages(on: "2026-09-23").isEmpty)
        #expect(try database.suwar.suraDays(on: "2026-09-23") == [:])
        #expect(try database.suwar.recordedDayCount(.all, before: "2026-09-24") == 0)
        #expect(try database.settings.value(for: .suwarSelectedSura) == "kahf")
        let migrations = try queue.read { db in
            try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations ORDER BY identifier")
        }
        #expect(migrations == ["v1", "v2", "v3", "v4", "v5", "v6", "v7", "v8"])
    }

    @Test func v4KeepsEveryV3RowAndAddsAnEmptyTasbihTable() throws {
        var configuration = Configuration()
        configuration.foreignKeysEnabled = true
        let queue = try DatabaseQueue(configuration: configuration)
        try AppDatabase.migrator.migrate(queue, upTo: "v3")
        let v3Tables = try queue.read { db in
            try String.fetchAll(db, sql: """
                SELECT name FROM sqlite_master
                WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'grdb_%' ORDER BY name
                """)
        }
        #expect(v3Tables.count == Self.v1Rows.count + 3)
        #expect(!v3Tables.contains("tasbih_counts"))
        try queue.write { db in
            for sql in Self.v1Rows { try db.execute(sql: sql) }
            try db.execute(sql: "INSERT INTO ruqyah_sura_days VALUES ('2026-09-21', 'qaf', '2026-09-21T05:00:00.000Z')")
            try db.execute(sql: """
                INSERT INTO suwar_page_reads VALUES ('2026-09-21', 'mulk', 'mulk-1-4', '2026-09-21T05:00:00.000Z')
                """)
            try db.execute(sql: "INSERT INTO suwar_sura_days VALUES ('2026-09-20', 'mulk', '2026-09-20T05:00:00.000Z')")
        }
        let before = try Self.rows(of: v3Tables, in: queue)
        #expect(before.values.allSatisfy { $0.count == 1 })

        let database = try AppDatabase(queue)
        #expect(try Self.rows(of: v3Tables, in: queue) == before)
        #expect(try database.suwar.readPages(on: "2026-09-21") == ["mulk-1-4"])
        #expect(try database.suwar.recordedDayCount(.all, before: "2026-09-24") == 1)
        #expect(try database.tasbih.counts(on: "2026-09-23") == [])
        #expect(try database.tasbih.phraseKeys() == [])
        #expect(try database.tasbih.recordedDayCount(.all, before: "2026-09-24") == 0)
        #expect(try database.settings.value(for: .tasbihSelected) == "subhan")
        #expect(try database.settings.value(for: .tasbihTarget) == 33)
        #expect(try database.settings.value(for: .tasbihCustomPhrases) == [])
        let migrations = try queue.read { db in
            try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations ORDER BY identifier")
        }
        #expect(migrations == ["v1", "v2", "v3", "v4", "v5", "v6", "v7", "v8"])
    }

    @Test func v5KeepsEveryV4RowAndAddsAnEmptyPrayerRecordsTable() throws {
        var configuration = Configuration()
        configuration.foreignKeysEnabled = true
        let queue = try DatabaseQueue(configuration: configuration)
        try AppDatabase.migrator.migrate(queue, upTo: "v4")
        let v4Tables = try queue.read { db in
            try String.fetchAll(db, sql: """
                SELECT name FROM sqlite_master
                WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'grdb_%' ORDER BY name
                """)
        }
        #expect(v4Tables.count == Self.v1Rows.count + 4)
        #expect(!v4Tables.contains("prayer_records"))
        try queue.write { db in
            for sql in Self.v1Rows { try db.execute(sql: sql) }
            try db.execute(sql: "INSERT INTO ruqyah_sura_days VALUES ('2026-09-21', 'qaf', '2026-09-21T05:00:00.000Z')")
            try db.execute(sql: """
                INSERT INTO suwar_page_reads VALUES ('2026-09-21', 'mulk', 'mulk-1-4', '2026-09-21T05:00:00.000Z')
                """)
            try db.execute(sql: "INSERT INTO suwar_sura_days VALUES ('2026-09-20', 'mulk', '2026-09-20T05:00:00.000Z')")
            try db.execute(sql: "INSERT INTO tasbih_counts VALUES ('2026-09-23', 'subhan', 3, 1, '2026-09-23T10:00:00.000Z')")
        }
        let before = try Self.rows(of: v4Tables, in: queue)
        #expect(before.values.allSatisfy { $0.count == 1 })

        let database = try AppDatabase(queue)
        #expect(try Self.rows(of: v4Tables, in: queue) == before)
        #expect(try database.tasbih.counts(on: "2026-09-23").count == 1)
        #expect(try database.prayerRecords.records(from: "0000-01-01", through: "9999-12-31") == [])
        let month = try #require(try database.prayerRecords.month("2026-09", today: "2026-09-23"))
        #expect(month.totals == PrayerMonthTotals(prayed: 0, morning: 1, evening: 0, ruqyah: 1))
        let migrations = try queue.read { db in
            try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations ORDER BY identifier")
        }
        #expect(migrations == ["v1", "v2", "v3", "v4", "v5", "v6", "v7", "v8"])
    }

    @Test func v6KeepsEveryV5RowAndAddsEmptyReadingTables() throws {
        var configuration = Configuration()
        configuration.foreignKeysEnabled = true
        let queue = try DatabaseQueue(configuration: configuration)
        try AppDatabase.migrator.migrate(queue, upTo: "v5")
        let v5Tables = try queue.read { db in
            try String.fetchAll(db, sql: """
                SELECT name FROM sqlite_master
                WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'grdb_%' ORDER BY name
                """)
        }
        #expect(v5Tables.count == Self.v1Rows.count + 5)
        #expect(!v5Tables.contains("reading_item_progress"))
        #expect(!v5Tables.contains("reading_days"))
        try queue.write { db in
            for sql in Self.v1Rows { try db.execute(sql: sql) }
            try db.execute(sql: "INSERT INTO ruqyah_sura_days VALUES ('2026-09-21', 'qaf', '2026-09-21T05:00:00.000Z')")
            try db.execute(sql: """
                INSERT INTO suwar_page_reads VALUES ('2026-09-21', 'mulk', 'mulk-1-4', '2026-09-21T05:00:00.000Z')
                """)
            try db.execute(sql: "INSERT INTO suwar_sura_days VALUES ('2026-09-20', 'mulk', '2026-09-20T05:00:00.000Z')")
            try db.execute(sql: "INSERT INTO tasbih_counts VALUES ('2026-09-23', 'subhan', 3, 1, '2026-09-23T10:00:00.000Z')")
            try db.execute(sql: """
                INSERT INTO prayer_records VALUES ('2026-09-23', 'fajr', 'Asia/Riyadh', NULL, 'p', 'prayed', NULL, NULL,
                    '2026-09-23T03:00:00.000Z', '2026-09-23T03:00:00.000Z')
                """)
        }
        let before = try Self.rows(of: v5Tables, in: queue)
        #expect(before.values.allSatisfy { $0.count == 1 })

        let database = try AppDatabase(queue)
        #expect(try Self.rows(of: v5Tables, in: queue) == before)
        #expect(try database.prayerRecords.records(on: "2026-09-23").count == 1)
        for deck in ReadingDeck.allCases {
            #expect(try database.reading.counts(deck, on: "2026-09-23") == [:])
            #expect(try database.reading.day(deck, on: "2026-09-23") == nil)
            #expect(try database.reading.recordedDayCount(deck, .all, before: "9999-12-31") == 0)
        }
        try database.reading.setCount(1, for: "sleep-01", in: .sleep, on: "2026-09-23",
                                      completingDayAt: Instant.at("2026-09-23T21:00:00.000Z"))
        #expect(try database.reading.day(.sleep, on: "2026-09-23") != nil)
        let migrations = try queue.read { db in
            try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations ORDER BY identifier")
        }
        #expect(migrations == ["v1", "v2", "v3", "v4", "v5", "v6", "v7", "v8"])
    }

    /// The 1.0 location row becomes the active city of v7's several; the other tables are untouched, and the device
    /// city it came from is still the one a new fix replaces.
    @Test func v7KeepsTheLocationAsTheActiveCity() throws {
        var configuration = Configuration()
        configuration.foreignKeysEnabled = true
        let queue = try DatabaseQueue(configuration: configuration)
        try AppDatabase.migrator.migrate(queue, upTo: "v6")
        let v6Tables = try queue.read { db in
            try String.fetchAll(db, sql: """
                SELECT name FROM sqlite_master
                WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'grdb_%' ORDER BY name
                """)
        }
        try queue.write { db in
            for sql in Self.v1Rows where !sql.contains("location_profiles") { try db.execute(sql: sql) }
            try db.execute(sql: """
                INSERT INTO location_profiles VALUES (1, 'مكة', 21.42, 39.83, 'Asia/Riyadh', 'device',
                    '2026-09-23T05:00:00.000Z')
                """)
        }
        let before = try Self.rows(of: v6Tables, in: queue)

        let database = try AppDatabase(queue)
        #expect(try Self.rows(of: v6Tables, in: queue) == before)
        let city = try #require(try database.location.profile())
        #expect(city.id == 1 && city.active && city.label == "مكة" && city.zoneId == "Asia/Riyadh")
        #expect(city.source == .device && city.latitude == 21.42 && city.longitude == 39.83)
        #expect(city.updatedAt == Instant.at("2026-09-23T05:00:00.000Z"))
        #expect(try database.location.cities() == [city])

        let manual = try database.location.save(LocationProfile(latitude: 24.71, longitude: 46.68, source: .manual,
                                                                updatedAt: nil))
        try database.location.save(LocationProfile(latitude: 21.5, longitude: 39.2, source: .device, updatedAt: nil))
        #expect(try database.location.cities().map(\.id) == [1, manual.id])
        #expect(try database.location.profile()?.latitude == 21.5)
        let migrations = try queue.read { db in
            try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations ORDER BY identifier")
        }
        #expect(migrations == ["v1", "v2", "v3", "v4", "v5", "v6", "v7", "v8"])
    }

    @Test func v7MigratesAnEmptyLocationTableToNoCity() throws {
        let queue = try DatabaseQueue()
        try AppDatabase.migrator.migrate(queue, upTo: "v6")
        let database = try AppDatabase(queue)
        #expect(try database.location.profile() == nil)
        #expect(try database.location.cities().isEmpty)
    }

    /// v8 rebuilds both reading tables for the new decks: every row stays, in order, and the new deck IDs are accepted.
    @Test func v8KeepsEveryReadingRowAndAcceptsTheNewDecks() throws {
        let queue = try DatabaseQueue()
        try AppDatabase.migrator.migrate(queue, upTo: "v7")
        try queue.write { db in
            try db.execute(sql: """
                INSERT INTO reading_item_progress VALUES
                    ('sleep', '2026-12-30', 'sleep-04', 2, '2026-12-30T20:00:00.000Z'),
                    ('salawat', '2026-12-29', 'salawat-01', 1, '2026-12-29T20:00:00.000Z')
                """)
            try db.execute(sql: "INSERT INTO reading_days VALUES ('sleep', '2026-12-29', '2026-12-29T20:00:00.000Z')")
        }
        let tables = ["reading_item_progress", "reading_days"]
        let before = try Self.rows(of: tables, in: queue)

        let database = try AppDatabase(queue)
        #expect(try Self.rows(of: tables, in: queue) == before)
        #expect(try database.reading.counts(.sleep, on: "2026-12-30") == ["sleep-04": 2])
        for deck in ReadingDeck.allCases where deck.librarySection != nil {
            try database.reading.setCount(1, for: "x-01", in: deck, on: "2026-12-31",
                                          completingDayAt: Instant.at("2026-12-31T10:00:00.000Z"))
            #expect(try database.reading.day(deck, on: "2026-12-31") != nil)
        }
        // The five prayers reset together, and leave the other decks alone.
        #expect(try database.reading.recordedDayCount(ReadingDeck.afterPrayer, .all, before: "2027-01-01") == 1)
        try database.reading.reset(ReadingDeck.afterPrayer, on: "2026-12-31")
        for deck in ReadingDeck.afterPrayer {
            #expect(try database.reading.counts(deck, on: "2026-12-31").isEmpty)
            #expect(try database.reading.day(deck, on: "2026-12-31") == nil)
        }
        #expect(try database.reading.day(.waking, on: "2026-12-31") != nil)
        #expect(try database.reading.day(.sleep, on: "2026-12-29") != nil)
    }

    /// Every row of each table, in rowid order. `location_profiles` keeps its 1.0 columns (v7 adds `active`).
    static func rows(of tables: [String], in queue: DatabaseQueue) throws -> [String: [Row]] {
        try queue.read { db in
            try Dictionary(uniqueKeysWithValues: tables.map { table in
                let columns = table == "location_profiles"
                    ? "id, label, latitude, longitude, zone_id, source, updated_at" : "*"
                return (table, try Row.fetchAll(db, sql: "SELECT \(columns) FROM \(table) ORDER BY rowid"))
            })
        }
    }
}
