import AthkarCore
import Foundation
import GRDB
import Testing

private let nativeFile = "spec/backup/examples/native.athkarbackup"
private let athkarFile = "spec/backup/examples/athkar-pwa.athkarbackup"
private let ruqyahFile = "spec/backup/examples/ruqyah-pwa.athkarbackup"

private func importer(_ database: AppDatabase) throws -> BackupImporter {
    BackupImporter(database: database, content: try RepoFile.content)
}

/// A fresh database with each file imported in order, read by `BackupFile` as the app reads them.
private func imported(_ paths: String...) throws -> AppDatabase {
    let database = try AppDatabase.inMemory()
    for path in paths {
        try importer(database).importFile(try BackupFile.decode(RepoFile.data(path)))
    }
    return database
}

private func exportNative(_ database: AppDatabase, like file: NativeBackup,
                          includeLocation: Bool = false) throws -> NativeBackup {
    try BackupExporter(database: database).exportNative(
        timeZone: file.meta.timeZone, exportedAt: file.meta.exportedAt, includeLocation: includeLocation)
}

/// spec/backup/envelope-v2.md.
struct NativeBackupRoundTripTests {
    @Test func exportAfterImportReproducesTheFile() throws {
        let data = try RepoFile.data(nativeFile)
        let file = try NativeBackup.decode(data)
        let database = try imported(nativeFile)
        let exported = try exportNative(database, like: file)
        #expect(exported == file)
        #expect(try JSONValue(data: exported.encoded()) == JSONValue(data: data))
    }

    /// Format 1 files imported on a fresh install come out in format 2 with their rows, and that file restores the
    /// same database on another fresh install (NATIVE_APP_PLAN.md §8.3).
    @Test func bothPWAFilesCarryOverIntoAFormat2Backup() throws {
        let original = try imported(athkarFile, ruqyahFile)
        let backup = try BackupExporter(database: original).exportNative(
            timeZone: "Asia/Riyadh", exportedAt: Instant.at("2026-09-24T08:00:00.000Z"), includeLocation: true)
        let restored = try AppDatabase.inMemory()
        try importer(restored).importFile(try BackupFile.decode(backup.encoded()))

        // Rows come back stamped with the export instant, and settings come back as native ones.
        let ignored: Set<String> = ["updated_at", "origin"]
        #expect(try columns(dump(restored), without: ignored) == columns(dump(original), without: ignored))
        #expect(try restored.settings.value(for: .theme) == .dark)
        #expect(try restored.ruqyah.counts(on: "2026-09-23")["qaf-23-29"] == 7)
        #expect(try restored.location.profile()?.latitude == 21.42)
    }

    @Test func encodedFileDecodesToItself() throws {
        let file = try NativeBackup.decode(RepoFile.data(nativeFile))
        #expect(try NativeBackup.decode(file.encoded()) == file)
        // Nullable keys are written, as null.
        let text = String(decoding: try file.encoded(), as: UTF8.self)
        #expect(text.contains(#""noonPrayer" : null"#))
        #expect(!text.contains(#""location""#))
    }

    @Test func locationIsExportedOnlyWhenIncludedRoundedAsStored() throws {
        let database = try imported(nativeFile)
        try database.location.save(LocationProfile(label: "مكة المكرمة", latitude: 21.42251, longitude: 39.82617,
                                                   zoneId: "Asia/Riyadh", source: .device, updatedAt: nil))
        let file = try NativeBackup.decode(RepoFile.data(nativeFile))
        #expect(try exportNative(database, like: file).reminders.location == nil)
        let location = try #require(try exportNative(database, like: file, includeLocation: true).reminders.location)
        #expect(location == .init(latitude: 21.42, longitude: 39.83, label: "مكة المكرمة", zoneId: "Asia/Riyadh",
                                  updatedAt: nil))
    }

    /// The active city is `location`, the others `otherCities` in the order they were added, each coordinate pair once;
    /// a fresh install restores them with the same city active, and exports the same file again.
    @Test func savedCitiesRoundTripWithTheActiveOne() throws {
        let file = try NativeBackup.decode(RepoFile.data(nativeFile))
        let database = try imported(nativeFile)
        let stamp = Instant.at("2026-10-31T06:00:00.000Z")
        try database.location.save(LocationProfile(latitude: 26.08, longitude: 43.99, source: .device, updatedAt: stamp))
        try database.location.save(LocationProfile(latitude: 26.08, longitude: 43.99, source: .manual, updatedAt: nil))
        try database.location.save(LocationProfile(label: "جدة، السعودية", latitude: 21.54, longitude: 39.17,
                                                   zoneId: "Asia/Riyadh", source: .list, updatedAt: stamp))
        let madinah = try database.location.save(LocationProfile(label: "المدينة المنورة، السعودية", latitude: 24.47,
                                                                 longitude: 39.61, source: .list, updatedAt: stamp))
        try database.location.activate(try #require(database.location.cities().first?.id))
        try database.location.save(LocationProfile(label: "المدينة المنورة، السعودية", latitude: 24.47,
                                                   longitude: 39.61, source: .list, updatedAt: stamp))
        #expect(try database.location.profile()?.id == madinah.id)

        let exported = try exportNative(database, like: file, includeLocation: true)
        #expect(exported.reminders.location == .init(latitude: 24.47, longitude: 39.61,
                                                     label: "المدينة المنورة، السعودية", zoneId: nil, updatedAt: stamp))
        #expect(exported.reminders.otherCities == [
            .init(latitude: 26.08, longitude: 43.99, label: nil, zoneId: nil, updatedAt: stamp),
            .init(latitude: 21.54, longitude: 39.17, label: "جدة، السعودية", zoneId: "Asia/Riyadh", updatedAt: stamp),
        ])
        #expect(try exportNative(database, like: file).reminders.otherCities == nil, "only with «تضمين الموقع»")

        let restored = try AppDatabase.inMemory()
        let summary = try importer(restored).importFile(try BackupFile.decode(exported.encoded()))
        #expect(summary.cities == 3)
        let cities = try restored.location.cities()
        #expect(cities.map(\.latitude) == [24.47, 26.08, 21.54])
        #expect(cities.map(\.active) == [true, false, false])
        #expect(cities.allSatisfy { $0.source == .imported })
        #expect(try exportNative(restored, like: file, includeLocation: true) == exported)
    }

    /// A file from before several cities, or with one city, has no `otherCities`: it imports as one active city.
    @Test func aFileWithOneCityImportsAsTheActiveCity() throws {
        var file = try NativeBackup.decode(RepoFile.data(nativeFile))
        file.reminders.location = .init(latitude: 21.42, longitude: 39.83, label: "مكة", zoneId: nil, updatedAt: nil)
        let text = String(decoding: try file.encoded(), as: UTF8.self)
        #expect(!text.contains("otherCities"))
        let database = try AppDatabase.inMemory()
        #expect(try importer(database).importFile(try BackupFile.decode(Data(text.utf8))).cities == 1)
        let city = try #require(try database.location.profile())
        #expect(city.label == "مكة" && city.active && city.source == .imported)
        #expect(try database.location.cities().count == 1)
        #expect(try exportNative(database, like: file, includeLocation: true) == file)
    }

    /// «التنقل دون إكمال العدد» goes out with the preferences once set, and comes back on restore.
    @Test func advanceUnfinishedRoundTrips() throws {
        let file = try NativeBackup.decode(RepoFile.data(nativeFile))
        let database = try imported(nativeFile)
        try database.settings.set(true, for: .advanceUnfinished)
        let exported = try exportNative(database, like: file)
        #expect(exported.preferences.advanceUnfinished == true)
        #expect(try JSONValue(data: exported.encoded())["preferences"]?["advanceUnfinished"] == .bool(true))
        let restored = try AppDatabase.inMemory()
        try importer(restored).importFile(try BackupFile.decode(exported.encoded()))
        #expect(try restored.settings.value(for: .advanceUnfinished))
        #expect(try exportNative(restored, like: file) == exported)

        // Turned off again, it is left out, so the file stays readable by an app that predates the setting.
        try database.settings.set(false, for: .advanceUnfinished)
        #expect(try exportNative(database, like: file).preferences.advanceUnfinished == nil)
    }

    /// «صوت الأذان» is left out for «الافتراضي», goes out once set to the takbeer or the whole adhan and comes back on
    /// restore; the example, from before the setting, restores the default.
    @Test func adhanSoundRoundTripsAndAnOlderFileRestoresTheDefault() throws {
        let file = try NativeBackup.decode(RepoFile.data(nativeFile))
        #expect(file.preferences.adhanSound == nil)
        let database = try imported(nativeFile)
        #expect(try database.settings.value(for: .adhanSound) == .system)
        #expect(try exportNative(database, like: file).preferences.adhanSound == nil)

        for sound in [AdhanSound.takbeer, .full] {
            try database.settings.set(sound, for: .adhanSound)
            let exported = try exportNative(database, like: file)
            #expect(exported.preferences.adhanSound == sound)
            #expect(try JSONValue(data: exported.encoded())["preferences"]?["adhanSound"] == .string(sound.rawValue))
            let restored = try AppDatabase.inMemory()
            try importer(restored).importFile(try BackupFile.decode(exported.encoded()))
            #expect(try restored.settings.value(for: .adhanSound) == sound)
            #expect(try exportNative(restored, like: file) == exported)
        }

        // Set back to the default, it is left out, so the file stays readable by an app that predates the setting.
        try database.settings.set(.system, for: .adhanSound)
        let text = String(decoding: try exportNative(database, like: file).encoded(), as: UTF8.self)
        #expect(!text.contains(#""adhanSound""#))
    }

    /// «منبّه» for the prayer reminders is left out while off, goes out once on and comes back on restore; the example,
    /// from before the setting, restores it off.
    @Test func prayerAlarmRoundTripsAndAnOlderFileRestoresItOff() throws {
        let file = try NativeBackup.decode(RepoFile.data(nativeFile))
        #expect(file.preferences.prayerAlarm == nil)
        let database = try imported(nativeFile)
        #expect(try database.settings.value(for: .prayerAlarm) == false)

        try database.settings.set(true, for: .prayerAlarm)
        let exported = try exportNative(database, like: file)
        #expect(exported.preferences.prayerAlarm == true)
        #expect(try JSONValue(data: exported.encoded())["preferences"]?["prayerAlarm"] == .bool(true))
        let restored = try AppDatabase.inMemory()
        try importer(restored).importFile(try BackupFile.decode(exported.encoded()))
        #expect(try restored.settings.value(for: .prayerAlarm) == true)

        // Turned off again, it is left out, so the file stays readable by an app that predates the setting.
        try database.settings.set(false, for: .prayerAlarm)
        let text = String(decoding: try exportNative(database, like: file).encoded(), as: UTF8.self)
        #expect(!text.contains(#""prayerAlarm""#))
    }

    /// «عدّاد الصلاة» is left out while off, goes out with its minutes once on and comes back on restore; minutes out of
    /// range are refused.
    @Test func prayerActivityRoundTripsAndAnOlderFileRestoresItOff() throws {
        let file = try NativeBackup.decode(RepoFile.data(nativeFile))
        #expect(file.preferences.prayerActivity == nil)
        let database = try imported(nativeFile)
        #expect(try database.settings.value(for: .prayerActivity) == 0)

        try database.settings.set(30, for: .prayerActivity)
        let exported = try exportNative(database, like: file)
        #expect(exported.preferences.prayerActivity == 30)
        let restored = try AppDatabase.inMemory()
        try importer(restored).importFile(try BackupFile.decode(exported.encoded()))
        #expect(try restored.settings.value(for: .prayerActivity) == 30)

        let text30 = String(decoding: try exported.encoded(), as: UTF8.self)
        let text121 = text30.replacing(#/"prayerActivity"(\s*:\s*)30/#) { #""prayerActivity"\#($0.output.1)121"# }
        #expect(text121 != text30)
        #expect(throws: (any Error).self) { try NativeBackup.decode(Data(text121.utf8)) }

        try database.settings.set(0, for: .prayerActivity)
        let text = String(decoding: try exportNative(database, like: file).encoded(), as: UTF8.self)
        #expect(!text.contains(#""prayerActivity""#))
    }

    @Test func emptyDatabaseExportsEmptySections() throws {
        let backup = try BackupExporter(database: AppDatabase.inMemory()).exportNative(
            timeZone: "UTC", exportedAt: Instant.at("2026-10-31T00:00:00.000Z"))
        #expect(backup == NativeBackup(meta: .init(exportedAt: Instant.at("2026-10-31T00:00:00.000Z"),
                                                   timeZone: "UTC")))
        #expect(try JSONValue(data: backup.encoded())["preferences"] == .object([:]))
        #expect(try JSONValue(data: backup.encoded())["readings"] == nil, "no reading row, no section")
    }

    /// Without a reading-deck row the export leaves `readings` out, so an app that predates the section still reads
    /// the file; a file without it imports and exports as it is.
    @Test func readingsAreWrittenOnlyWhenADeckHasARow() throws {
        var file = try NativeBackup.decode(RepoFile.data(nativeFile))
        let readings = try #require(file.readings)
        #expect(readings.days.map(\.deck) == [.salawat, .sleep])
        file.readings = nil
        let text = String(decoding: try file.encoded(), as: UTF8.self)
        #expect(!text.contains("readings"))
        let database = try AppDatabase.inMemory()
        try importer(database).importFile(try BackupFile.decode(Data(text.utf8)))
        #expect(try exportNative(database, like: file) == file)

        try database.reading.setCount(1, for: "salawat-01", in: .salawat, on: "2026-11-01",
                                      at: Instant.at("2026-11-01T09:00:00.000Z"))
        #expect(try exportNative(database, like: file).readings == NativeBackup.Readings(
            items: [.init(deck: .salawat, date: "2026-11-01", itemId: "salawat-01", count: 1)]))
    }

    /// The Ramadan settings come back from the example, and `ramadan` is left out until one of them is set.
    @Test func ramadanIsWrittenOnlyWhenSet() throws {
        var file = try NativeBackup.decode(RepoFile.data(nativeFile))
        #expect(file.prayerSettings.ramadanIsha == .maghribPlus120)
        #expect(file.ramadan == NativeBackup.Ramadan(reminders: RamadanReminders(iftar: true, eid: true), qadaOwed: 3))
        let database = try imported(nativeFile)
        #expect(try database.settings.value(for: .qadaOwed) == 3)
        #expect(try database.settings.calculationSettings().ramadanIsha == .maghribPlus120)

        file.ramadan = nil
        let text = String(decoding: try file.encoded(), as: UTF8.self)
        #expect(!text.contains(#""ramadan""#))
        let fresh = try AppDatabase.inMemory()
        try importer(fresh).importFile(try BackupFile.decode(Data(text.utf8)))
        #expect(try exportNative(fresh, like: file).ramadan == nil)

        try fresh.settings.set(0, for: .qadaOwed)
        #expect(try exportNative(fresh, like: file).ramadan == NativeBackup.Ramadan(qadaOwed: 0))
    }

    /// The colours come back from the example; a file from before them leaves `colourTheme` out and restores as
    /// «الكلاسيكي», and the export leaves it out unless it is navy or AMOLED.
    @Test func colourThemeRoundTripsAndAnOlderFileRestoresClassic() throws {
        var file = try NativeBackup.decode(RepoFile.data(nativeFile))
        #expect(file.preferences.colourTheme == .navy)
        let database = try imported(nativeFile)
        #expect(try database.settings.value(for: .colourTheme) == .navy)
        #expect(try exportNative(database, like: file).preferences.colourTheme == .navy)

        file.preferences.colourTheme = nil
        let text = String(decoding: try file.encoded(), as: UTF8.self)
        #expect(!text.contains(#""colourTheme""#))
        let fresh = try AppDatabase.inMemory()
        try importer(fresh).importFile(try BackupFile.decode(Data(text.utf8)))
        #expect(try fresh.settings.value(for: .colourTheme) == .classic)
        #expect(try exportNative(fresh, like: file).preferences.colourTheme == nil)

        try fresh.settings.set(.amoled, for: .colourTheme)
        #expect(try exportNative(fresh, like: file).preferences.colourTheme == .amoled)

        try fresh.settings.set(.classic, for: .colourTheme)
        #expect(try exportNative(fresh, like: file).preferences.colourTheme == nil)
    }

    /// The exit reminders come back from the example, and `reminders.exits` is left out until they are set.
    @Test func exitRemindersAreWrittenOnlyWhenSet() throws {
        var file = try NativeBackup.decode(RepoFile.data(nativeFile))
        #expect(file.reminders.exits == ExitReminders(midnight: 30))
        #expect(try imported(nativeFile).settings.value(for: .exitReminders) == ExitReminders(midnight: 30))

        file.reminders.exits = nil
        let text = String(decoding: try file.encoded(), as: UTF8.self)
        #expect(!text.contains(#""exits""#))
        let fresh = try AppDatabase.inMemory()
        try importer(fresh).importFile(try BackupFile.decode(Data(text.utf8)))
        #expect(try exportNative(fresh, like: file).reminders.exits == nil)

        try fresh.settings.set(ExitReminders(asr: 10), for: .exitReminders)
        #expect(try exportNative(fresh, like: file).reminders.exits == ExitReminders(asr: 10))
        try fresh.settings.set(ExitReminders(), for: .exitReminders)
        #expect(try exportNative(fresh, like: file).reminders.exits == nil)
    }
}

/// Each table's rows as column → value, without the `ignored` columns.
private func columns(_ dump: [String: [Row]], without ignored: Set<String>) -> [String: [[String: DatabaseValue]]] {
    dump.mapValues { rows in
        rows.map { row in
            Dictionary(row.filter { !ignored.contains($0.0) }.map { ($0.0, $0.1) }, uniquingKeysWith: { first, _ in first })
        }
    }
}

struct NativeBackupImportTests {
    @Test func reimportIsANoOp() throws {
        let database = try imported(nativeFile)
        let once = try dump(database)
        let summary = try importer(database).importFile(try BackupFile.decode(RepoFile.data(nativeFile)))
        #expect(summary.isEmpty)
        #expect(try dump(database) == once)
    }

    @Test func dryRunWritesNothingAndCountsWhatConfirmingWrites() throws {
        let database = try AppDatabase.inMemory()
        let file = try BackupFile.decode(RepoFile.data(nativeFile))
        let planned = try importer(database).importFile(file, dryRun: true)
        #expect(try dump(database) == dump(try AppDatabase.inMemory()))
        var expected = BackupImportSummary()
        expected.adhkar = 5
        expected.ruqyah = 2
        expected.suwar = 2
        expected.tasbih = 2
        expected.sleep = 2
        expected.salawat = 1
        expected.prayers = 6
        expected.reminders = 2
        expected.settings = 19
        #expect(planned == expected)
        #expect(try importer(database).importFile(file) == planned)
    }

    /// A reading `(deck, date)` comes in only when the device has neither a count nor a completion of that deck on that
    /// date; counts are clamped to the installed pack's target, and items the pack does not count are dropped.
    @Test func readingUnitsMergeWhenTheDeviceHasNone() throws {
        let database = try AppDatabase.inMemory()
        let native = Instant.at("2026-10-31T19:00:00.000Z")
        try database.reading.setCount(1, for: "sleep-05", in: .sleep, on: "2026-10-31", at: native)
        let stamp = Instant.at("2026-10-31T18:20:05.512Z")
        let file = NativeBackup(meta: .init(exportedAt: stamp, timeZone: "Asia/Riyadh"), readings: .init(
            days: [.init(deck: .salawat, date: "2026-10-30", completedAt: Instant.at("2026-10-30T09:00:00.000Z"))],
            items: [
                .init(deck: .salawat, date: "2026-10-30", itemId: "salawat-01", count: 4),
                .init(deck: .salawat, date: "2026-10-30", itemId: "salawat-02", count: 1),
                .init(deck: .salawat, date: "2026-10-30", itemId: "salawat-99", count: 1),
                .init(deck: .sleep, date: "2026-10-30", itemId: "sleep-04", count: 7),
                .init(deck: .sleep, date: "2026-10-30", itemId: "sleep-14", count: 1),
                .init(deck: .sleep, date: "2026-10-31", itemId: "sleep-01", count: 1),
            ]))
        let summary = try importer(database).importNative(file)
        #expect(summary.salawat == 1)
        #expect(summary.sleep == 1, "the device's 10-31 wins")
        #expect(try database.reading.counts(.salawat, on: "2026-10-30") == ["salawat-01": 1, "salawat-02": 1])
        #expect(try database.reading.day(.salawat, on: "2026-10-30")?.completedAt
                == Instant.at("2026-10-30T09:00:00.000Z"))
        #expect(try database.reading.counts(.sleep, on: "2026-10-30") == ["sleep-04": 3],
                "clamped to its target; a situational item is not counted")
        #expect(try database.reading.counts(.sleep, on: "2026-10-31") == ["sleep-05": 1])
        let stamped = try database.reader.read { db in
            try ReadingItemProgress.filter(GRDB.Column("item_id") == "sleep-04").fetchOne(db)?.updatedAt
        }
        #expect(stamped == stamp)

        #expect(try importer(database).importNative(file).isEmpty, "importing again writes nothing")
    }

    /// A card reset leaves a count-0 row, which is no count: the backup's unit for that date still comes in.
    @Test func aResetCardDoesNotKeepAReadingUnitOut() throws {
        let database = try AppDatabase.inMemory()
        let native = Instant.at("2026-10-30T19:00:00.000Z")
        try database.reading.setCount(1, for: "salawat-01", in: .salawat, on: "2026-10-30", at: native)
        try database.reading.resetItem("salawat-01", in: .salawat, on: "2026-10-30")
        let stamp = Instant.at("2026-10-31T18:20:05.512Z")
        let file = NativeBackup(meta: .init(exportedAt: stamp, timeZone: "Asia/Riyadh"), readings: .init(
            days: [.init(deck: .salawat, date: "2026-10-30", completedAt: Instant.at("2026-10-30T09:00:00.000Z"))],
            items: [
                .init(deck: .salawat, date: "2026-10-30", itemId: "salawat-01", count: 1),
                .init(deck: .salawat, date: "2026-10-30", itemId: "salawat-02", count: 1),
            ]))
        #expect(try importer(database).importNative(file).salawat == 1)
        #expect(try database.reading.counts(.salawat, on: "2026-10-30") == ["salawat-01": 1, "salawat-02": 1])
        #expect(try database.reading.day(.salawat, on: "2026-10-30") != nil)
    }

    @Test func formatOneFilesStillImport() throws {
        for path in [athkarFile, ruqyahFile] {
            guard case let .pwa(envelope) = try BackupFile.decode(RepoFile.data(path)) else {
                Issue.record("\(path) did not read as format 1")
                continue
            }
            let viaFile = try AppDatabase.inMemory()
            let summary = try importer(viaFile).importFile(.pwa(envelope))
            #expect(!summary.isEmpty)
            let viaBackup = try AppDatabase.inMemory()
            try importer(viaBackup).importBackup(RepoFile.data(path))
            #expect(try dump(viaFile) == dump(viaBackup))
        }
    }

    @Test func deviceDataWins() throws {
        let database = try AppDatabase.inMemory()
        let native = Instant.at("2026-10-31T05:00:00.000Z")
        try database.adhkar.setCount(9, for: "morning-01", on: "2026-10-31", period: .morning, at: native)
        try database.suwar.markRead("kahf-9-12", of: "kahf", on: "2026-10-31", at: native)
        try database.tasbih.setCount(5, for: "hamd", on: "2026-10-31", at: native)
        try database.reading.setCount(1, for: "sleep-02", in: .sleep, on: "2026-10-31", at: native)
        try database.settings.set(.light, for: .theme, at: native)
        try database.reminders.save(ReminderRule.adhkar(.morning, enabled: false, updatedAt: native))
        let context = PrayerCommandContext(now: native, zone: TimeZone(identifier: "Asia/Riyadh")!,
                                           scheduledAt: nil, profileVersion: "mwl/standard/twilight-angle/0,0,0,0,0,0")
        // The device recorded Isha on 10-30, which the file leaves unrecorded; Fajr on 10-31 is the device's too.
        for occurrence in [PrayerOccurrence(date: "2026-10-30", prayer: .isha),
                           PrayerOccurrence(date: "2026-10-31", prayer: .fajr)] {
            try database.prayerRecords.apply(.record(), to: occurrence, context: context)
            try database.prayerRecords.apply(.setTiming(.onTime), to: occurrence, context: context)
        }

        try importer(database).importFile(try BackupFile.decode(RepoFile.data(nativeFile)))

        #expect(try database.adhkar.session(on: "2026-10-31", period: .morning).progress == ["morning-01": 9])
        #expect(try database.adhkar.session(on: "2026-10-31", period: .evening).progress.count == 2)
        #expect(try database.suwar.readPages(on: "2026-10-31") == ["kahf-9-12"])
        #expect(try database.suwar.readPages(on: "2026-10-30") == ["mulk-1-4", "mulk-5-8"])
        #expect(try database.tasbih.counts(on: "2026-10-31").map(\.phraseKey) == ["hamd"])
        #expect(try database.tasbih.counts(on: "2026-10-30").count == 3)
        #expect(try database.reading.counts(.sleep, on: "2026-10-31") == ["sleep-02": 1])
        #expect(try database.reading.day(.sleep, on: "2026-10-29") != nil)
        #expect(try database.reading.counts(.salawat, on: "2026-10-30") == ["salawat-01": 1, "salawat-02": 1])
        #expect(try database.settings.value(for: .theme) == .light)
        #expect(try database.settings.value(for: .textSize) == .large)
        #expect(try database.reminders.rule(id: "adhkar_morning")?.enabled == false)
        #expect(try database.reminders.rule(id: "adhkar_evening")?.enabled == true)
        let records = try database.prayerRecords.records(from: "2026-10-30", through: "2026-10-31")
        #expect(records.first { $0.prayerKey == .isha }?.profileVersion == "mwl/standard/twilight-angle/0,0,0,0,0,0")
        #expect(records.first { $0.calculationDate == "2026-10-31" }?.timing == .onTime)
        #expect(records.first { $0.prayerKey == .dhuhr }?.noonPrayer == .jumuah)
    }

    /// The device keeps its active city; the file's cities it does not have (by coordinates) join the list inactive,
    /// and importing again adds nothing.
    @Test func fileCitiesJoinTheDeviceCitiesInactive() throws {
        let database = try AppDatabase.inMemory()
        let home = try database.location.save(LocationProfile(latitude: 24.69, longitude: 46.72, source: .device,
                                                              updatedAt: nil))
        var file = try NativeBackup.decode(RepoFile.data(nativeFile))
        file.reminders.location = .init(latitude: 21.42, longitude: 39.83, label: "مكة", zoneId: nil, updatedAt: nil)
        file.reminders.otherCities = [
            .init(latitude: 24.69, longitude: 46.72, label: "الرياض", zoneId: nil, updatedAt: nil),
            .init(latitude: 26.33, longitude: 43.97, label: "بريدة", zoneId: nil, updatedAt: nil),
        ]
        let data = try file.encoded()
        #expect(try importer(database).importFile(try BackupFile.decode(data), dryRun: true).cities == 2)
        #expect(try importer(database).importFile(try BackupFile.decode(data)).cities == 2)
        #expect(try database.location.profile() == home)
        #expect(try database.location.cities().map(\.label) == [nil, "مكة", "بريدة"])
        #expect(try importer(database).importFile(try BackupFile.decode(data)).isEmpty)
    }

    /// A recorded prayer in the file fills a record the device holds as unrecorded.
    @Test func recordedPrayerReplacesAnUnrecordedOne() throws {
        let database = try AppDatabase.inMemory()
        let native = Instant.at("2026-10-30T02:00:00.000Z")
        let context = PrayerCommandContext(now: native, zone: TimeZone(identifier: "Asia/Riyadh")!,
                                           scheduledAt: nil, profileVersion: "mwl/standard/twilight-angle/0,0,0,0,0,0")
        let fajr = PrayerOccurrence(date: "2026-10-30", prayer: .fajr)
        try database.prayerRecords.apply(.record(), to: fajr, context: context)
        try database.prayerRecords.apply(.unrecord, to: fajr, context: context)
        #expect(try database.prayerRecords.records(on: "2026-10-30").first?.state == .unrecorded)

        try importer(database).importFile(try BackupFile.decode(RepoFile.data(nativeFile)))
        let record = try #require(try database.prayerRecords.records(on: "2026-10-30").first { $0.prayerKey == .fajr })
        #expect(record.state == .prayed)
        #expect(record.profileVersion == "umm-al-qura/standard/twilight-angle/0,0,0,0,0,0")
    }

    @Test func laterFormatIsReportedAsSuch() throws {
        let text = String(decoding: try RepoFile.data(nativeFile), as: UTF8.self)
            .replacingOccurrences(of: #""format": 2"#, with: #""format": 3"#)
        #expect(throws: BackupError.unsupportedFormat(3)) { try BackupFile.decode(Data(text.utf8)) }
    }

    /// Each case edits the example so that tools/backup-validate.mjs rejects it.
    static let rejections: [(name: String, edits: [(String, String)], path: String?)] = [
        ("unknown top-level key", [(#""meta": {"#, #""extra": 1, "meta": {"#)], "extra"),
        ("unknown row key", [(#""firstUse": 1"#, #""firstUse": 1, "note": "x""#)], "tasbih.counts[0].note"),
        ("null where not allowed", [(#""selected": "kahf""#, #""selected": null"#)], "suwar.selected"),
        ("missing section", [(#""prayers": {"#, #""prayerz": {"#)], nil),
        ("missing nullable key", [(#""timing": null,\#n        "noonPrayer": null,"#, #""timing": null,"#)], nil),
        ("wrong app", [(#""app": "athkar-native""#, #""app": "athkar-pwa""#)], "meta.app"),
        ("not a calendar date", [(#""date": "2026-10-29""#, #""date": "2026-02-30""#)], "adhkar.days[0].date"),
        ("repeated key", [(#""firstUse": 2"#, #""firstUse": 1"#)], "tasbih.counts[1]"),
        ("timing on an unrecorded record", [(#""state": "unrecorded",\#n        "timing": null"#,
                                             #""state": "unrecorded",\#n        "timing": "late""#)],
         "prayers.records[4].timing"),
        ("noon prayer on a Thursday", [(#""date": "2026-10-30",\#n        "prayer": "dhuhr""#,
                                        #""date": "2026-10-29",\#n        "prayer": "dhuhr""#)],
         "prayers.records[1].noonPrayer"),
        ("adjustment out of range", [(#""maghrib": 3"#, #""maghrib": 31"#)], "prayerSettings.adjustments.maghrib"),
        ("iqama delay out of range", [(#""maghrib": 5"#, #""maghrib": 61"#)], "prayerSettings.iqamaDelays.maghrib"),
        ("lastShown without a rule", [(#""adhkar_morning": "2026-10-31""#, #""adhkar_noon": "2026-10-31""#)],
         "reminders.lastShown.adhkar_noon"),
        ("U+0000 in an ID", [(#""pageId": "kahf-1-4""#, #""pageId": "kahf\u0000""#)], "suwar.pages[2].pageId"),
        ("count above the cap", [(#""count": 57"#, #""count": 100000"#)], "tasbih.counts[3].count"),
        ("repeated reading day", [(#""deck": "sleep",\#n        "date": "2026-10-29""#,
                                   #""deck": "salawat",\#n        "date": "2026-10-30""#)], "readings.days[1]"),
        ("unknown reading deck", [(#""deck": "salawat""#, #""deck": "night""#)], nil),
        ("unknown reading key", [(#""itemId": "sleep-01""#, #""itemId": "sleep-01", "target": 1"#)],
         "readings.items[2].target"),
        ("fasts owed out of range", [(#""qadaOwed": 3"#, #""qadaOwed": 1000"#)], "ramadan.qadaOwed"),
        ("unknown Ramadan reminder", [(#""eid": true"#, #""eid": true, "tarawih": true"#)],
         "ramadan.reminders.tarawih"),
        ("exit reminder out of range", [(#""midnight": 30"#, #""midnight": 121"#)], "reminders.exits.midnight"),
        ("unknown exit reminder", [(#""midnight": 30"#, #""midnight": 30, "fajr": 10"#)], "reminders.exits.fajr"),
        ("unknown adhan sound", [(#""colourTheme": "navy""#, #""colourTheme": "navy", "adhanSound": "iqama""#)], nil),
        ("unknown Ramadan Isha", [(#""ramadanIsha": "maghrib-120""#, #""ramadanIsha": "maghrib-150""#)], nil),
        ("other cities without the active one", [(#""lastShown": {"#, #""otherCities": [\#(city(24.69))], "lastShown": {"#)],
         "reminders.otherCities"),
        ("no other cities written as an empty list",
         [(#""lastShown": {"#, #""location": \#(city(21.42)), "otherCities": [], "lastShown": {"#)],
         "reminders.otherCities"),
        ("a city saved twice", [(#""lastShown": {"#, #""location": \#(city(21.42)), "otherCities": [\#(city(24.69)), "#
                                 + #"\#(city(21.42))], "lastShown": {"#)], "reminders.otherCities[1]"),
        ("other city out of range", [(#""lastShown": {"#, #""location": \#(city(21.42)), "otherCities": [\#(city(91))], "#
                                      + #""lastShown": {"#)], "reminders.otherCities[0].latitude"),
    ]

    private static func city(_ latitude: Double) -> String {
        #"{"latitude": \#(latitude), "longitude": 39.83, "label": null, "zoneId": null, "updatedAt": null}"#
    }

    @Test(arguments: rejections.indices)
    func rejectedFileChangesNothing(index: Int) throws {
        let (name, edits, path) = Self.rejections[index]
        let original = String(decoding: try RepoFile.data(nativeFile), as: UTF8.self)
        let file = edits.reduce(original) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
        #expect(file != original, "\(name): edit did not apply")
        let database = try imported(athkarFile)
        let before = try dump(database)
        let error = #expect(throws: BackupError.self, "\(name)") {
            try importer(database).importFile(try BackupFile.decode(Data(file.utf8)))
        }
        switch error {
        case let .invalid(actualPath, _)? where path != nil:
            #expect(actualPath == path, "\(name)")
        case .malformed? where path == nil:
            break
        default:
            Issue.record("\(name): got \(String(describing: error))")
        }
        #expect(try dump(database) == before, "\(name)")
    }
}
