import AthkarCore
import Foundation
import GRDB
import Testing

struct StorageSchemaTests {
    struct Column: Equatable, CustomStringConvertible {
        var name: String
        var type: String
        var notNull: Bool
        var primaryKeyIndex: Int

        var description: String { "\(name) \(type)\(notNull ? " NOT NULL" : "") pk=\(primaryKeyIndex)" }
    }

    /// The column tables under each "## Tables (migration vN)" in spec/schema.md, with the migration that creates
    /// them.
    static func documentedTables() throws -> [String: (migration: String, columns: [Column])] {
        let text = String(decoding: try RepoFile.data("spec/schema.md"), as: UTF8.self)
        var tables: [String: (migration: String, columns: [Column])] = [:]
        var migration: String?
        var table: String?
        var inColumnTable = false
        for line in text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            if line.hasPrefix("## ") {
                let prefix = "## Tables (migration "
                migration = line.hasPrefix(prefix) && line.hasSuffix(")")
                    ? String(line.dropFirst(prefix.count).dropLast()) : nil
                table = nil
            } else if let migration, line.hasPrefix("### `"), line.hasSuffix("`") {
                table = String(line.dropFirst(5).dropLast())
                #expect(tables[table!] == nil, "\(table!) is documented twice")
                tables[table!] = (migration, [])
            } else if line == "| Column | Type | Null | Key | Notes |" {
                inColumnTable = table != nil
            } else if line.isEmpty {
                inColumnTable = false
            } else if inColumnTable, let table, line.hasPrefix("| `") {
                let cells = line.split(separator: "|", omittingEmptySubsequences: false)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                let key = cells[4]
                tables[table]!.columns.append(Column(
                    name: cells[1].trimmingCharacters(in: CharacterSet(charactersIn: "`")),
                    type: cells[2],
                    notNull: cells[3] == "no",
                    primaryKeyIndex: key.isEmpty ? 0 : key == "PK" ? 1 : Int(key.dropFirst(3))!))
            }
        }
        return tables
    }

    /// The identifiers in the "## Migrations" table of spec/schema.md, in order.
    static func documentedMigrations() throws -> [String] {
        let text = String(decoding: try RepoFile.data("spec/schema.md"), as: UTF8.self)
        var migrations: [String] = []
        var inMigrations = false
        for line in text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            if line.hasPrefix("## ") {
                inMigrations = line == "## Migrations"
            } else if inMigrations, line.hasPrefix("| `") {
                let cell = line.split(separator: "|")[0].trimmingCharacters(in: .whitespaces)
                migrations.append(cell.trimmingCharacters(in: CharacterSet(charactersIn: "`")))
            }
        }
        return migrations
    }

    @Test func migrationsCreateExactlyTheDocumentedSchema() throws {
        let documented = try Self.documentedTables()
        #expect(documented.count == 16)
        #expect(try Self.documentedMigrations() == ["v1", "v2", "v3", "v4", "v5", "v6", "v7", "v8"])
        // v8 rebuilt both of v6's tables, which are documented under it.
        #expect(Set(documented.values.map(\.migration)).union(["v6"]) == Set(try Self.documentedMigrations()))
        #expect(documented["ruqyah_sura_days"]?.migration == "v2")
        #expect(documented["suwar_page_reads"]?.migration == "v3")
        #expect(documented["suwar_sura_days"]?.migration == "v3")
        #expect(documented["tasbih_counts"]?.migration == "v4")
        #expect(documented["prayer_records"]?.migration == "v5")
        #expect(documented["reading_item_progress"]?.migration == "v8")
        #expect(documented["reading_days"]?.migration == "v8")
        #expect(documented["location_profiles"]?.migration == "v7")

        let database = try AppDatabase.inMemory()
        let actual = try database.reader.read { db in
            let names = try String.fetchAll(db, sql: """
                SELECT name FROM sqlite_master
                WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'grdb_%'
                """)
            return try Dictionary(uniqueKeysWithValues: names.map { name in
                (name, try db.columns(in: name).map {
                    Column(name: $0.name, type: $0.type, notNull: $0.isNotNull, primaryKeyIndex: $0.primaryKeyIndex)
                })
            })
        }
        #expect(Set(actual.keys) == Set(documented.keys))
        for (table, documentedTable) in documented {
            #expect(actual[table] == documentedTable.columns, "\(table)")
        }
    }

    @Test func onDiskDatabaseUsesWALAndMigratesOnce() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("athkar.sqlite")

        let first = try AppDatabase.onDisk(at: url)
        try first.settings.set(.dark, for: .theme, at: Instant.at("2026-09-23T10:00:00.000Z"))
        let reopened = try AppDatabase.onDisk(at: url)

        let (journalMode, migrations) = try reopened.reader.read { db in
            (try String.fetchOne(db, sql: "PRAGMA journal_mode"),
             try String.fetchAll(db, sql: "SELECT identifier FROM grdb_migrations"))
        }
        #expect(journalMode == "wal")
        #expect(migrations == ["v1", "v2", "v3", "v4", "v5", "v6", "v7", "v8"])
        #expect(migrations == (try Self.documentedMigrations()))
        #expect(try reopened.settings.value(for: .theme) == .dark)
    }

    @Test func checksRejectMalformedDatesAndInstants() throws {
        let database = try AppDatabase.inMemory()
        let rows: [(String, StatementArguments)] = [
            ("INSERT INTO adhkar_days VALUES (?, 'morning', NULL, 'manual')", ["23-09-2026"]),
            ("INSERT INTO adhkar_days VALUES ('2026-09-23', 'morning', ?, 'manual')", ["2026-09-23 10:00:00.000"]),
            ("INSERT INTO adhkar_days VALUES ('2026-09-23', 'noon', NULL, 'manual')", []),
            ("INSERT INTO adhkar_item_progress VALUES ('2026-09-23', 'morning', 'morning-01', NULL, NULL, ?)",
             ["2026-09-23T10:00:00.000Z"]),
            ("INSERT INTO ruqyah_days VALUES ('2026-09-23', ?, 'manual')", ["2026-09-23T10:00:00.000Z"]),
            ("INSERT INTO ruqyah_sura_days VALUES (?, 'qaf', '2026-09-23T10:00:00.000Z')", ["2026-9-23"]),
            ("INSERT INTO ruqyah_sura_days VALUES ('2026-09-23', 'qaf', ?)", ["2026-09-23T10:00:00Z"]),
            ("INSERT INTO ruqyah_sura_days VALUES ('2026-09-23', 'qaf', NULL)", []),
            ("INSERT INTO ruqyah_sura_days VALUES ('2026-09-23', NULL, '2026-09-23T10:00:00.000Z')", []),
            ("INSERT INTO suwar_page_reads VALUES (?, 'kahf', 'kahf-1-4', '2026-09-23T10:00:00.000Z')",
             ["2026/09/23"]),
            ("INSERT INTO suwar_page_reads VALUES ('2026-09-23', 'kahf', 'kahf-1-4', ?)", ["2026-09-23T10:00Z"]),
            ("INSERT INTO suwar_page_reads VALUES ('2026-09-23', NULL, 'kahf-1-4', '2026-09-23T10:00:00.000Z')", []),
            ("INSERT INTO suwar_page_reads VALUES ('2026-09-23', 'kahf', NULL, '2026-09-23T10:00:00.000Z')", []),
            ("INSERT INTO suwar_page_reads VALUES ('2026-09-23', 'kahf', 'kahf-1-4', NULL)", []),
            ("INSERT INTO suwar_sura_days VALUES (?, 'kahf', '2026-09-23T10:00:00.000Z')", ["2026-09-3"]),
            ("INSERT INTO suwar_sura_days VALUES ('2026-09-23', 'kahf', ?)", ["2026-09-23"]),
            ("INSERT INTO suwar_sura_days VALUES ('2026-09-23', NULL, '2026-09-23T10:00:00.000Z')", []),
            ("INSERT INTO tasbih_counts VALUES (?, 'subhan', 1, 1, '2026-09-23T10:00:00.000Z')", ["2026-09-23T10"]),
            ("INSERT INTO tasbih_counts VALUES ('2026-09-23', 'subhan', 1, 1, ?)", ["2026-09-23"]),
            ("INSERT INTO tasbih_counts VALUES ('2026-09-23', NULL, 1, 1, '2026-09-23T10:00:00.000Z')", []),
            ("INSERT INTO tasbih_counts VALUES ('2026-09-23', '', 1, 1, '2026-09-23T10:00:00.000Z')", []),
            ("INSERT INTO tasbih_counts VALUES ('2026-09-23', ?, 1, 1, '2026-09-23T10:00:00.000Z')",
             ["c:" + String(repeating: "ذ", count: 61)]),
            ("INSERT INTO tasbih_counts VALUES ('2026-09-23', 'subhan', 0, 1, '2026-09-23T10:00:00.000Z')", []),
            ("INSERT INTO tasbih_counts VALUES ('2026-09-23', 'subhan', 100000, 1, '2026-09-23T10:00:00.000Z')", []),
            ("INSERT INTO tasbih_counts VALUES ('2026-09-23', 'subhan', NULL, 1, '2026-09-23T10:00:00.000Z')", []),
            ("INSERT INTO tasbih_counts VALUES ('2026-09-23', 'subhan', 1, 0, '2026-09-23T10:00:00.000Z')", []),
            ("INSERT INTO tasbih_counts VALUES ('2026-09-23', 'subhan', 1, NULL, '2026-09-23T10:00:00.000Z')", []),
            ("INSERT INTO reading_item_progress VALUES ('night', '2026-09-23', 'sleep-01', 1, ?)",
             ["2026-09-23T10:00:00.000Z"]),
            ("INSERT INTO reading_item_progress VALUES ('sleep', ?, 'sleep-01', 1, '2026-09-23T10:00:00.000Z')",
             ["2026-09-23T10"]),
            ("INSERT INTO reading_item_progress VALUES ('sleep', '2026-09-23', 'sleep-01', -1, ?)",
             ["2026-09-23T10:00:00.000Z"]),
            ("INSERT INTO reading_item_progress VALUES ('sleep', '2026-09-23', 'sleep-01', NULL, ?)",
             ["2026-09-23T10:00:00.000Z"]),
            ("INSERT INTO reading_item_progress VALUES ('sleep', '2026-09-23', NULL, 1, ?)",
             ["2026-09-23T10:00:00.000Z"]),
            ("INSERT INTO reading_item_progress VALUES ('sleep', '2026-09-23', 'sleep-01', 1, ?)", ["2026-09-23"]),
            ("INSERT INTO reading_days VALUES (NULL, '2026-09-23', '2026-09-23T10:00:00.000Z')", []),
            ("INSERT INTO reading_days VALUES ('salawat', ?, '2026-09-23T10:00:00.000Z')", ["2026-09-3"]),
            ("INSERT INTO reading_days VALUES ('salawat', '2026-09-23', ?)", ["2026-09-23T10:00Z"]),
            ("INSERT INTO reading_days VALUES ('salawat', '2026-09-23', NULL)", []),
            ("INSERT INTO location_profiles VALUES (1, NULL, 21.42, 39.83, NULL, 'gps', 0, NULL)", []),
            ("INSERT INTO location_profiles VALUES (1, NULL, 21.42, 39.83, NULL, 'manual', 2, NULL)", []),
            ("INSERT INTO location_profiles VALUES (1, NULL, 91, 39.83, NULL, 'manual', 0, NULL)", []),
            ("INSERT INTO location_profiles VALUES (1, NULL, 21.42, 39.83, NULL, 'manual', 0, ?)", ["2026-09-23"]),
        ] + Self.prayerRecordRows.map { (Self.prayerRecordInsert, $0) }
        for (sql, arguments) in rows {
            #expect(throws: DatabaseError.self, "\(sql)") {
                try database.writer.write { try $0.execute(sql: sql, arguments: arguments) }
            }
        }
    }

    /// A day's phrases have distinct first uses, so the day's order is total; other days use their own.
    /// At most one city is active, and at most one comes from the device; any number of others may be saved.
    @Test func locationProfilesKeepOneActiveAndOneDeviceCity() throws {
        let database = try AppDatabase.inMemory()
        func insert(_ id: Int, _ source: String, active: Int) throws {
            try database.writer.write {
                try $0.execute(sql: "INSERT INTO location_profiles VALUES (?, NULL, 21.42, 39.83, NULL, ?, ?, NULL)",
                               arguments: [id, source, active])
            }
        }
        try insert(1, "device", active: 1)
        try insert(2, "manual", active: 0)
        try insert(3, "list", active: 0)
        try insert(4, "import", active: 0)
        #expect(throws: DatabaseError.self) { try insert(5, "manual", active: 1) }
        #expect(throws: DatabaseError.self) { try insert(6, "device", active: 0) }
    }

    @Test func tasbihFirstUseIsUniqueWithinADay() throws {
        let database = try AppDatabase.inMemory()
        func insert(_ date: String, _ key: String, firstUse: Int) throws {
            try database.writer.write {
                try $0.execute(sql: "INSERT INTO tasbih_counts VALUES (?, ?, 1, ?, '2026-09-23T10:00:00.000Z')",
                               arguments: [date, key, firstUse])
            }
        }
        try insert("2026-09-23", "subhan", firstUse: 1)
        try insert("2026-09-22", "hamd", firstUse: 1)
        try insert("2026-09-23", "c:" + String(repeating: "ذ", count: 60), firstUse: 2)
        #expect(throws: DatabaseError.self) { try insert("2026-09-23", "hamd", firstUse: 1) }
        #expect(throws: DatabaseError.self) { try insert("2026-09-23", "subhan", firstUse: 3) }
    }

    @Test func localTimeMustBeAWallClockTime() throws {
        let database = try AppDatabase.inMemory()
        func insert(_ time: String) throws {
            try database.writer.write {
                try $0.execute(sql: """
                    INSERT INTO reminder_rules VALUES (?, 'personal', NULL, NULL, ?, 127, 1, '2026-09-23T10:00:00.000Z')
                    """, arguments: [time, time])
            }
        }
        for time in ["00:00", "09:30", "19:59", "23:59"] {
            #expect(throws: Never.self, "\(time)") { try insert(time) }
        }
        for time in ["24:00", "29:59", "23:60", "30:00", "9:30", "09:30:00"] {
            #expect(throws: DatabaseError.self, "\(time)") { try insert(time) }
        }
    }

    static let prayerRecordInsert = "INSERT INTO prayer_records VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)"
    static let stamp = "2026-10-30T12:00:00.000Z"

    /// Rows `prayer_records` rejects: bad dates, keys, zones and instants, and entries that break the tracker rules.
    static let prayerRecordRows: [StatementArguments] = [
        ["2026-10-3", "fajr", "Asia/Riyadh", nil, "p", "prayed", nil, nil, stamp, stamp],
        ["2026-10-30", "sunrise", "Asia/Riyadh", nil, "p", "prayed", nil, nil, stamp, stamp],
        ["2026-10-30", "fajr", "", nil, "p", "prayed", nil, nil, stamp, stamp],
        ["2026-10-30", "fajr", "Asia/Riyadh", "2026-10-30", "p", "prayed", nil, nil, stamp, stamp],
        ["2026-10-30", "fajr", "Asia/Riyadh", nil, "", "prayed", nil, nil, stamp, stamp],
        ["2026-10-30", "fajr", "Asia/Riyadh", nil, "p", "missed", nil, nil, stamp, stamp],
        ["2026-10-30", "fajr", "Asia/Riyadh", nil, "p", "prayed", "early", nil, stamp, stamp],
        ["2026-10-30", "fajr", "Asia/Riyadh", nil, "p", "not_applicable", "late", nil, stamp, stamp],
        ["2026-10-30", "fajr", "Asia/Riyadh", nil, "p", "prayed", nil, "jumuah", stamp, stamp],
        ["2026-10-29", "dhuhr", "Asia/Riyadh", nil, "p", "prayed", nil, "jumuah", stamp, stamp],
        ["2026-10-30", "dhuhr", "Asia/Riyadh", nil, "p", "unrecorded", nil, "dhuhr", nil, stamp],
        ["2026-10-30", "dhuhr", "Asia/Riyadh", nil, "p", "prayed", nil, "asr", stamp, stamp],
        ["2026-10-30", "fajr", "Asia/Riyadh", nil, "p", "prayed", nil, nil, nil, stamp],
        ["2026-10-30", "fajr", "Asia/Riyadh", nil, "p", "unrecorded", nil, nil, stamp, stamp],
        ["2026-10-30", "fajr", "Asia/Riyadh", nil, "p", "prayed", nil, nil, stamp, nil],
    ]

    /// A Friday Dhuhr may record Jumu'ah, and an occurrence holds one row.
    @Test func prayerRecordsKeepOneRowPerOccurrence() throws {
        let database = try AppDatabase.inMemory()
        func insert(_ arguments: StatementArguments) throws {
            try database.writer.write { try $0.execute(sql: Self.prayerRecordInsert, arguments: arguments) }
        }
        try insert(["2026-10-30", "dhuhr", "Asia/Riyadh", Self.stamp, "p", "prayed", "on_time", "jumuah", Self.stamp,
                    Self.stamp])
        try insert(["2026-10-30", "fajr", "Asia/Riyadh", nil, "p", "unrecorded", nil, nil, nil, Self.stamp])
        try insert(["2026-10-30", "asr", "Asia/Riyadh", nil, "p", "not_applicable", nil, nil, Self.stamp, Self.stamp])
        #expect(throws: DatabaseError.self) {
            try insert(["2026-10-30", "dhuhr", "Europe/London", nil, "q", "prayed", nil, nil, Self.stamp, Self.stamp])
        }
    }
}
