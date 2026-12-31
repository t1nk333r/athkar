import Foundation
import GRDB

/// The app's SQLite database: GRDB, forward-only numbered migrations, schema in `spec/schema.md`.
public struct AppDatabase: Sendable {
    public let writer: any DatabaseWriter

    /// Opens `writer` and applies every pending migration.
    public init(_ writer: any DatabaseWriter) throws {
        self.writer = writer
        try Self.migrator.migrate(writer)
    }

    /// On-disk database in WAL mode (`DatabasePool` always uses WAL).
    public static func onDisk(at url: URL) throws -> AppDatabase {
        try AppDatabase(DatabasePool(path: url.path, configuration: configuration))
    }

    /// Private in-memory database, for tests and previews.
    public static func inMemory() throws -> AppDatabase {
        try AppDatabase(DatabaseQueue(configuration: configuration))
    }

    public var reader: any DatabaseReader { writer }

    public var adhkar: AdhkarRepository { AdhkarRepository(writer: writer) }
    public var ruqyah: RuqyahRepository { RuqyahRepository(writer: writer) }
    public var suwar: SuwarRepository { SuwarRepository(writer: writer) }
    public var tasbih: TasbihRepository { TasbihRepository(writer: writer) }
    public var reading: ReadingRepository { ReadingRepository(writer: writer) }
    public var prayerRecords: PrayerRecordRepository { PrayerRecordRepository(writer: writer) }
    public var reminders: ReminderRepository { ReminderRepository(writer: writer) }
    public var settings: SettingsRepository { SettingsRepository(writer: writer) }
    public var location: LocationRepository { LocationRepository(writer: writer) }
    public var contentInstalls: ContentInstallRepository { ContentInstallRepository(writer: writer) }

    private static var configuration: Configuration {
        var configuration = Configuration()
        configuration.foreignKeysEnabled = true
        return configuration
    }

    /// Migration identifiers are `v<N>`, applied in order, never edited once shipped (spec/schema.md).
    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in try db.execute(sql: Schema.v1) }
        migrator.registerMigration("v2") { db in try db.execute(sql: Schema.v2) }
        migrator.registerMigration("v3") { db in try db.execute(sql: Schema.v3) }
        migrator.registerMigration("v4") { db in try db.execute(sql: Schema.v4) }
        migrator.registerMigration("v5") { db in try db.execute(sql: Schema.v5) }
        migrator.registerMigration("v6") { db in try db.execute(sql: Schema.v6) }
        migrator.registerMigration("v7") { db in try db.execute(sql: Schema.v7) }
        migrator.registerMigration("v8") { db in try db.execute(sql: Schema.v8) }
        return migrator
    }
}

private enum Schema {
    static let localDate = "GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'"
    static let instant = "GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9].[0-9][0-9][0-9]Z'"
    static let period = "IN ('morning', 'evening')"
    static let readingDeck = "IN ('sleep', 'salawat')"
    static let readingDeckV8 = """
        IN ('sleep', 'salawat', 'waking', 'after-fajr', 'after-dhuhr', 'after-asr', 'after-maghrib', 'after-isha')
        """

    static let v1 = """
        CREATE TABLE settings (
            key TEXT NOT NULL PRIMARY KEY,
            value_json TEXT NOT NULL,
            origin TEXT NOT NULL CHECK (origin IN ('native', 'athkar-pwa', 'ruqyah-pwa')),
            updated_at TEXT NOT NULL CHECK (updated_at \(instant))
        );

        CREATE TABLE content_installs (
            pack_id TEXT NOT NULL PRIMARY KEY,
            version TEXT NOT NULL,
            checksum TEXT NOT NULL,
            installed_at TEXT NOT NULL CHECK (installed_at \(instant))
        );

        CREATE TABLE adhkar_days (
            local_date TEXT NOT NULL CHECK (local_date \(localDate)),
            period TEXT NOT NULL CHECK (period \(period)),
            completed_at TEXT CHECK (completed_at \(instant)),
            completion_origin TEXT NOT NULL CHECK (completion_origin IN ('counters', 'manual', 'import')),
            PRIMARY KEY (local_date, period)
        );

        CREATE TABLE adhkar_item_progress (
            local_date TEXT NOT NULL CHECK (local_date \(localDate)),
            period TEXT NOT NULL CHECK (period \(period)),
            item_id TEXT NOT NULL,
            count INTEGER CHECK (count >= 0),
            target INTEGER CHECK (target >= 0),
            updated_at TEXT NOT NULL CHECK (updated_at \(instant)),
            PRIMARY KEY (local_date, period, item_id),
            CHECK (count IS NOT NULL OR target IS NOT NULL)
        );

        CREATE TABLE ruqyah_days (
            local_date TEXT NOT NULL PRIMARY KEY CHECK (local_date \(localDate)),
            completed_at TEXT NOT NULL CHECK (completed_at \(instant)),
            completion_origin TEXT NOT NULL CHECK (completion_origin IN ('counters', 'import'))
        );

        CREATE TABLE ruqyah_segment_progress (
            local_date TEXT NOT NULL CHECK (local_date \(localDate)),
            segment_id TEXT NOT NULL,
            count INTEGER NOT NULL CHECK (count >= 0),
            updated_at TEXT NOT NULL CHECK (updated_at \(instant)),
            PRIMARY KEY (local_date, segment_id)
        );

        CREATE TABLE reminder_rules (
            id TEXT NOT NULL PRIMARY KEY,
            kind TEXT NOT NULL CHECK (kind IN ('adhkar_morning', 'adhkar_evening', 'prayer', 'personal')),
            prayer_key TEXT CHECK (prayer_key IN ('fajr', 'dhuhr', 'asr', 'maghrib', 'isha')),
            offset_minutes INTEGER,
            local_time TEXT CHECK (local_time GLOB '[01][0-9]:[0-5][0-9]' OR local_time GLOB '2[0-3]:[0-5][0-9]'),
            weekday_mask INTEGER NOT NULL CHECK (weekday_mask BETWEEN 0 AND 127),
            enabled INTEGER NOT NULL CHECK (enabled IN (0, 1)),
            updated_at TEXT NOT NULL CHECK (updated_at \(instant)),
            CHECK (kind NOT IN ('adhkar_morning', 'adhkar_evening') OR id = kind),
            CHECK ((prayer_key IS NULL) = (offset_minutes IS NULL)),
            CHECK ((prayer_key IS NULL) <> (local_time IS NULL))
        );

        CREATE TABLE reminder_state (
            rule_id TEXT NOT NULL PRIMARY KEY REFERENCES reminder_rules(id) ON DELETE CASCADE,
            last_shown_local_date TEXT NOT NULL CHECK (last_shown_local_date \(localDate))
        );

        CREATE TABLE location_profiles (
            id INTEGER NOT NULL PRIMARY KEY CHECK (id = 1),
            label TEXT,
            latitude REAL NOT NULL CHECK (latitude BETWEEN -90 AND 90),
            longitude REAL NOT NULL CHECK (longitude BETWEEN -180 AND 180),
            zone_id TEXT,
            source TEXT NOT NULL CHECK (source IN ('device', 'manual', 'import')),
            updated_at TEXT CHECK (updated_at \(instant))
        );
        """

    /// The ruqyah PWA's per-sura completions (`ruqyah-suwar-v1`).
    static let v2 = """
        CREATE TABLE ruqyah_sura_days (
            local_date TEXT NOT NULL CHECK (local_date \(localDate)),
            sura_id TEXT NOT NULL,
            completed_at TEXT NOT NULL CHECK (completed_at \(instant)),
            PRIMARY KEY (local_date, sura_id)
        );
        """

    /// The athkar PWA's «سور» (`athkar-suwar-v1`): the pages read today and the suras completed on each day.
    static let v3 = """
        CREATE TABLE suwar_page_reads (
            local_date TEXT NOT NULL CHECK (local_date \(localDate)),
            sura_id TEXT NOT NULL,
            page_id TEXT NOT NULL,
            read_at TEXT NOT NULL CHECK (read_at \(instant)),
            PRIMARY KEY (local_date, page_id)
        );

        CREATE TABLE suwar_sura_days (
            local_date TEXT NOT NULL CHECK (local_date \(localDate)),
            sura_id TEXT NOT NULL,
            completed_at TEXT NOT NULL CHECK (completed_at \(instant)),
            PRIMARY KEY (local_date, sura_id)
        );
        """

    /// The athkar PWA's «مسبحة» (`athkar-tasbih-v1`): each phrase's count on each day, in the order the phrases were
    /// first used that day. A key is a preset ID or `c:` and a saved phrase of at most 60 UTF-16 code units.
    static let v4 = """
        CREATE TABLE tasbih_counts (
            local_date TEXT NOT NULL CHECK (local_date \(localDate)),
            phrase_key TEXT NOT NULL CHECK (length(phrase_key) BETWEEN 1 AND 62),
            count INTEGER NOT NULL CHECK (count BETWEEN 1 AND 99999),
            first_use INTEGER NOT NULL CHECK (first_use >= 1),
            updated_at TEXT NOT NULL CHECK (updated_at \(instant)),
            PRIMARY KEY (local_date, phrase_key),
            UNIQUE (local_date, first_use)
        );
        """

    /// The prayer tracker (spec/tracker/tracker.md): one record per calculation date and prayer. The metadata (zone,
    /// calculated time, profile) is captured when the record is created and never rewritten.
    static let v5 = """
        CREATE TABLE prayer_records (
            calculation_date TEXT NOT NULL CHECK (calculation_date \(localDate)),
            prayer_key TEXT NOT NULL CHECK (prayer_key IN ('fajr', 'dhuhr', 'asr', 'maghrib', 'isha')),
            zone_id TEXT NOT NULL CHECK (length(zone_id) >= 1),
            scheduled_at TEXT CHECK (scheduled_at \(instant)),
            profile_version TEXT NOT NULL CHECK (length(profile_version) >= 1),
            state TEXT NOT NULL CHECK (state IN ('unrecorded', 'prayed', 'not_applicable')),
            timing TEXT CHECK (timing IN ('on_time', 'late', 'made_up')),
            noon_prayer TEXT CHECK (noon_prayer IN ('dhuhr', 'jumuah')),
            logged_at TEXT CHECK (logged_at \(instant)),
            updated_at TEXT NOT NULL CHECK (updated_at \(instant)),
            PRIMARY KEY (calculation_date, prayer_key),
            CHECK (timing IS NULL OR state = 'prayed'),
            CHECK (noon_prayer IS NULL
                   OR (state = 'prayed' AND prayer_key = 'dhuhr' AND strftime('%w', calculation_date) = '5')),
            CHECK ((logged_at IS NULL) = (state = 'unrecorded'))
        );
        """

    /// The reading decks «أذكار النوم» and «الصلاة على النبي ﷺ» (`athkar-sleep-v1`, `athkar-salawat-v1`): each counted
    /// item's count on each day, and the days each deck was recorded complete (spec/sessions/deck-definition.md §12).
    static let v6 = """
        CREATE TABLE reading_item_progress (
            deck TEXT NOT NULL CHECK (deck \(readingDeck)),
            local_date TEXT NOT NULL CHECK (local_date \(localDate)),
            item_id TEXT NOT NULL,
            count INTEGER NOT NULL CHECK (count >= 0),
            updated_at TEXT NOT NULL CHECK (updated_at \(instant)),
            PRIMARY KEY (deck, local_date, item_id)
        );

        CREATE TABLE reading_days (
            deck TEXT NOT NULL CHECK (deck \(readingDeck)),
            local_date TEXT NOT NULL CHECK (local_date \(localDate)),
            completed_at TEXT NOT NULL CHECK (completed_at \(instant)),
            PRIMARY KEY (deck, local_date)
        );
        """

    /// Several saved cities (`location_profiles`): the table is rebuilt without `CHECK (id = 1)`, with an `active` flag
    /// and the `list` source. The 1.0 row, if any, becomes the active city. At most one city is active and at most one
    /// comes from the device.
    static let v7 = """
        CREATE TABLE location_profiles_v7 (
            id INTEGER NOT NULL PRIMARY KEY,
            label TEXT,
            latitude REAL NOT NULL CHECK (latitude BETWEEN -90 AND 90),
            longitude REAL NOT NULL CHECK (longitude BETWEEN -180 AND 180),
            zone_id TEXT,
            source TEXT NOT NULL CHECK (source IN ('device', 'manual', 'list', 'import')),
            active INTEGER NOT NULL CHECK (active IN (0, 1)),
            updated_at TEXT CHECK (updated_at \(instant))
        );

        INSERT INTO location_profiles_v7 (id, label, latitude, longitude, zone_id, source, active, updated_at)
            SELECT id, label, latitude, longitude, zone_id, source, 1, updated_at FROM location_profiles;

        DROP TABLE location_profiles;

        ALTER TABLE location_profiles_v7 RENAME TO location_profiles;

        CREATE UNIQUE INDEX location_profiles_active ON location_profiles (active) WHERE active = 1;

        CREATE UNIQUE INDEX location_profiles_device ON location_profiles (source) WHERE source = 'device';
        """

    /// The decks «أذكار الاستيقاظ» and «أذكار بعد الصلاة» (one for each prayer): both reading tables are rebuilt with
    /// the new deck IDs in their check, every row kept.
    static let v8 = """
        CREATE TABLE reading_item_progress_v8 (
            deck TEXT NOT NULL CHECK (deck \(readingDeckV8)),
            local_date TEXT NOT NULL CHECK (local_date \(localDate)),
            item_id TEXT NOT NULL,
            count INTEGER NOT NULL CHECK (count >= 0),
            updated_at TEXT NOT NULL CHECK (updated_at \(instant)),
            PRIMARY KEY (deck, local_date, item_id)
        );

        INSERT INTO reading_item_progress_v8 (deck, local_date, item_id, count, updated_at)
            SELECT deck, local_date, item_id, count, updated_at FROM reading_item_progress ORDER BY rowid;

        DROP TABLE reading_item_progress;

        ALTER TABLE reading_item_progress_v8 RENAME TO reading_item_progress;

        CREATE TABLE reading_days_v8 (
            deck TEXT NOT NULL CHECK (deck \(readingDeckV8)),
            local_date TEXT NOT NULL CHECK (local_date \(localDate)),
            completed_at TEXT NOT NULL CHECK (completed_at \(instant)),
            PRIMARY KEY (deck, local_date)
        );

        INSERT INTO reading_days_v8 (deck, local_date, completed_at)
            SELECT deck, local_date, completed_at FROM reading_days ORDER BY rowid;

        DROP TABLE reading_days;

        ALTER TABLE reading_days_v8 RENAME TO reading_days;
        """
}
