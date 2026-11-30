import Foundation
import GRDB

/// A saved city (`location_profiles`, spec/schema.md). The user may keep several; exactly one of them is active
/// whenever any is saved, and the prayer times, the reminders and the lock-screen widget follow it. Coordinates are
/// stored rounded to two decimals (≈1 km, NATIVE_APP_PLAN.md §7.4).
public struct LocationProfile: Equatable, Sendable, StoredRecord {
    public static let databaseTableName = "location_profiles"

    /// Where the coordinates came from: the one-shot device location («الموقع الحالي», at most one such city), typed
    /// coordinates, the bundled city list, or a backup.
    public enum Source: String, Codable, Sendable, DatabaseValueConvertible {
        case device, manual, list
        case imported = "import"
    }

    /// The row's ID, in the order the cities were added; `nil` until the city is stored.
    public internal(set) var id: Int64?
    /// The name the user sees, if any (a city picked from the list carries its name); `nil` shows the nearest city.
    public var label: String?
    public private(set) var latitude: Double
    public private(set) var longitude: Double
    /// IANA zone; `nil` means the device's current zone (the only 1.0 behaviour).
    public var zoneId: String?
    public var source: Source
    /// Whether this is the city the times, the reminders and the widget follow.
    public internal(set) var active: Bool
    /// When the coordinates were obtained; `nil` if unknown (a PWA location without `updatedAt`).
    public var updatedAt: Date?

    public init(label: String? = nil, latitude: Double, longitude: Double, zoneId: String? = nil, source: Source,
                updatedAt: Date?) {
        id = nil
        self.label = label
        self.latitude = Self.rounded(latitude)
        self.longitude = Self.rounded(longitude)
        self.zoneId = zoneId
        self.source = source
        active = false
        self.updatedAt = updatedAt
    }

    /// Two decimals as JavaScript/Kotlin `Math.round(x * 100) / 100` computes it: `floor(x * 100 + 0.5) / 100`,
    /// so exact halves go toward +∞ (`-33.865` → `-33.86`, `33.865` → `33.87`). The app's location adapter rounds
    /// fixes with this too, so coordinates are never held more precisely than they are stored.
    public static func rounded(_ coordinate: Double) -> Double {
        (coordinate * 100 + 0.5).rounded(.down) / 100
    }
}

/// The saved cities. Every write keeps exactly one city active while any is saved (a partial unique index allows at
/// most one).
public struct LocationRepository: Sendable {
    let writer: any DatabaseWriter

    private static let id = Column("id")
    private static let active = Column("active")

    /// The active city; `nil` when no city is saved.
    public func profile() throws -> LocationProfile? {
        try writer.read { try Self.activeCity(in: $0) }
    }

    /// Every saved city, in the order they were added.
    public func cities() throws -> [LocationProfile] {
        try writer.read { try LocationProfile.order(Self.id).fetchAll($0) }
    }

    /// Saves `profile` and makes it the active city. A device fix replaces the coordinates of the «الموقع الحالي»
    /// city rather than adding another; any other city whose coordinates a saved city (other than that one) already
    /// has activates the saved city instead of adding a copy. Returns the stored city.
    @discardableResult
    public func save(_ profile: LocationProfile) throws -> LocationProfile {
        try writer.write { try Self.save(profile, activate: true, in: $0) }
    }

    /// Makes the city with `id` the active one. Returns it, or `nil` if there is no such city (nothing changes).
    @discardableResult
    public func activate(_ id: Int64) throws -> LocationProfile? {
        try writer.write { db in
            guard try LocationProfile.exists(db, key: id) else { return nil }
            try Self.activate(id, in: db)
            return try LocationProfile.fetchOne(db, key: id)
        }
    }

    /// Renames the city with `id`; an empty or blank name clears the label, so the nearest city shows instead.
    public func rename(_ id: Int64, to label: String?) throws {
        let trimmed = label?.trimmingCharacters(in: .whitespacesAndNewlines)
        try writer.write { db in
            try db.execute(sql: "UPDATE location_profiles SET label = ? WHERE id = ?",
                           arguments: [trimmed?.isEmpty == false ? trimmed : nil, id])
        }
    }

    /// Deletes the city with `id`. Deleting the active city activates the first remaining one, if any. Returns the
    /// active city afterwards.
    @discardableResult
    public func delete(_ id: Int64) throws -> LocationProfile? {
        try writer.write { db in
            let wasActive = try LocationProfile.fetchOne(db, key: id)?.active ?? false
            try LocationProfile.deleteOne(db, key: id)
            if wasActive, let next = try LocationProfile.order(Self.id).fetchOne(db), let nextID = next.id {
                try Self.activate(nextID, in: db)
            }
            return try Self.activeCity(in: db)
        }
    }

    static func activeCity(in db: Database) throws -> LocationProfile? {
        try LocationProfile.filter(active == true).fetchOne(db)
    }

    /// ``save(_:)`` inside a write; the importers add the other cities of a backup with `activate: false`.
    @discardableResult
    static func save(_ profile: LocationProfile, activate: Bool, in db: Database) throws -> LocationProfile {
        let deviceSource = LocationProfile.Source.device.rawValue
        var stored = profile
        if profile.source == .device {
            if let current = try LocationProfile.filter(Column("source") == deviceSource).fetchOne(db) {
                stored.id = current.id
                stored.active = current.active
                // A name the user gave stays while the fix is the same place.
                if stored.label == nil, current.latitude == stored.latitude, current.longitude == stored.longitude {
                    stored.label = current.label
                }
            }
        } else if let twin = try LocationProfile
            .filter(Column("source") != deviceSource && Column("latitude") == profile.latitude
                    && Column("longitude") == profile.longitude)
            .order(id).fetchOne(db) {
            stored = twin
        }
        if activate {
            try db.execute(sql: "UPDATE location_profiles SET active = 0 WHERE active = 1")
            stored.active = true
        }
        if stored.id == nil {
            try stored.insert(db)
            stored.id = db.lastInsertedRowID
        } else {
            try stored.update(db)
        }
        return stored
    }

    private static func activate(_ id: Int64, in db: Database) throws {
        try db.execute(sql: "UPDATE location_profiles SET active = 0 WHERE active = 1 AND id <> ?", arguments: [id])
        try db.execute(sql: "UPDATE location_profiles SET active = 1 WHERE id = ?", arguments: [id])
    }
}
