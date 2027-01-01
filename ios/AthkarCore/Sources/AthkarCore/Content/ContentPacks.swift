import Foundation

/// A ruqyah segment as the rules need it: its ID and how many times it is read (`repeat`).
public struct RuqyahSegment: Sendable, Hashable {
    public var id: String
    public var repeatCount: Int

    public init(id: String, repeatCount: Int) {
        self.id = id
        self.repeatCount = repeatCount
    }
}

/// The parts of the bundled content packs (`content/adhkar.v1.json`, `content/ruqyah.v1.json`, and the reading decks'
/// `content/sleep.v1.json`, `content/salawat.v1.json` and `content/library.v1.json`) that the domain rules read. Text, sources and review
/// metadata are the UI's business.
public struct ContentPacks: Sendable {
    /// Adhkar items per period, in content order.
    public var adhkar: SessionCollections
    /// Ruqyah segments in reading order.
    public var ruqyahSegments: [RuqyahSegment]
    /// Each reading deck's counted items: item ID → target (spec/sessions/deck-definition.md §12 "Counters"). An item
    /// that is not here is not counted: the pack does not have it, or it is a situational item.
    public var readingTargets: [ReadingDeck: [String: Int]]

    public init(adhkar: SessionCollections, ruqyahSegments: [RuqyahSegment],
                readingTargets: [ReadingDeck: [String: Int]] = [:]) {
        self.adhkar = adhkar
        self.ruqyahSegments = ruqyahSegments
        self.readingTargets = readingTargets
    }

    /// Decodes the packs from their JSON files; without the reading packs, no reading item is counted.
    public init(adhkarPack: Data, ruqyahPack: Data, sleepPack: Data? = nil, salawatPack: Data? = nil,
                libraryPack: Data? = nil) throws {
        var readingTargets: [ReadingDeck: [String: Int]] = [:]
        if let sleepPack { readingTargets[.sleep] = try Self.readingTargets(of: .sleep, from: sleepPack) }
        if let salawatPack { readingTargets[.salawat] = try Self.readingTargets(of: .salawat, from: salawatPack) }
        if let libraryPack {
            for deck in ReadingDeck.allCases where deck.librarySection != nil {
                readingTargets[deck] = try Self.libraryTargets(of: deck, from: libraryPack)
            }
        }
        self.init(adhkar: try Self.adhkar(from: adhkarPack), ruqyahSegments: try Self.ruqyahSegments(from: ruqyahPack),
                  readingTargets: readingTargets)
    }

    /// `content/sleep.v1.json` or `content/salawat.v1.json` → each counted item's target: its `count`, otherwise 1
    /// (§12 "Counters"). The deck's uncounted items are left out.
    public static func readingTargets(of deck: ReadingDeck, from data: Data) throws -> [String: Int] {
        try checkPack(data, is: deck.rawValue)
        let pack = try JSONDecoder().decode(ReadingPack.self, from: data)
        var targets: [String: Int] = [:]
        for item in pack.items where !deck.uncountedItemIDs.contains(item.id) {
            targets[item.id] = max(1, item.count ?? 1)
        }
        return targets
    }

    /// `content/library.v1.json` → the targets of one of its decks: the items of the deck's section, without those said
    /// after other prayers only.
    public static func libraryTargets(of deck: ReadingDeck, from data: Data) throws -> [String: Int] {
        try checkPack(data, is: "library")
        let pack = try JSONDecoder().decode(LibraryPack.self, from: data)
        var targets: [String: Int] = [:]
        for section in pack.sections where section.id == deck.librarySection {
            for item in section.items where deck.includes(prayers: item.prayers) {
                targets[item.id] = max(1, item.count ?? 1)
            }
        }
        return targets
    }

    /// `content/adhkar.v1.json` → items with `id`, `count`, `targetOptions`, `defaultTarget`, and
    /// `review = (kind == "review")`.
    public static func adhkar(from data: Data) throws -> SessionCollections {
        try checkPack(data, is: "adhkar")
        let pack = try JSONDecoder().decode(AdhkarPack.self, from: data)
        return SessionCollections(morning: pack.periods.morning.map(\.sessionItem),
                                  evening: pack.periods.evening.map(\.sessionItem))
    }

    /// `content/ruqyah.v1.json` → segments with `id` and `repeat`, in pack order.
    public static func ruqyahSegments(from data: Data) throws -> [RuqyahSegment] {
        try checkPack(data, is: "ruqyah")
        let pack = try JSONDecoder().decode(RuqyahPack.self, from: data)
        return pack.segments.map { RuqyahSegment(id: $0.id, repeatCount: $0.repeat) }
    }

    /// Reads the `pack` field first, so passing the wrong file reports as such rather than as a shape error.
    private static func checkPack(_ data: Data, is expected: String) throws {
        struct Probe: Decodable { var pack: String }
        let found = try JSONDecoder().decode(Probe.self, from: data).pack
        guard found == expected else { throw ContentPackError.wrongPack(expected: expected, found: found) }
    }

    private struct AdhkarPack: Decodable {
        struct Item: Decodable {
            var id: String
            var kind: String
            var count: Int?
            var targetOptions: [Int]?
            var defaultTarget: Int?

            var sessionItem: SessionItem {
                SessionItem(id: id, count: count, targetOptions: targetOptions, defaultTarget: defaultTarget,
                            review: kind == "review")
            }
        }

        struct Periods: Decodable {
            var morning: [Item]
            var evening: [Item]
        }

        var periods: Periods
    }

    private struct ReadingPack: Decodable {
        struct Item: Decodable {
            var id: String
            var count: Int?
        }

        var items: [Item]
    }

    private struct LibraryPack: Decodable {
        struct Section: Decodable {
            var id: String
            var items: [Item]
        }

        struct Item: Decodable {
            var id: String
            var count: Int?
            var prayers: [ObligatoryPrayer]?
        }

        var sections: [Section]
    }

    private struct RuqyahPack: Decodable {
        struct Segment: Decodable {
            var id: String
            var `repeat`: Int
        }

        var segments: [Segment]
    }
}

extension ReadingDeck {
    /// The section of `content/library.v1.json` the deck reads, or `nil` for a deck with a pack of its own.
    public var librarySection: String? {
        switch self {
        case .sleep, .salawat: nil
        case .waking: "waking"
        case .afterFajr, .afterDhuhr, .afterAsr, .afterMaghrib, .afterIsha: "after-prayer"
        }
    }

    /// Whether the deck has an item said after `prayers`; `nil` is every prayer.
    public func includes(prayers: [ObligatoryPrayer]?) -> Bool {
        guard let prayers, let prayer else { return true }
        return prayers.contains(prayer)
    }
}

public enum ContentPackError: Error, Equatable, Sendable {
    /// The file's `pack` field names a different pack.
    case wrongPack(expected: String, found: String)
}
