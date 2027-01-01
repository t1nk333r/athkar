import AthkarCore
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import Foundation

/// An adhkar item as the card shows it (`content/adhkar.v1.json`). The fields the rules read come from
/// `ContentPacks`; these are the text and presentation fields around them.
struct AdhkarItemContent: Decodable, Equatable, Sendable {
    var id: String
    var kind: String
    /// For Quran items: `alquran-cloud:quran-uthmani` (mushaf text, set in KFGQPC HAFS) or `simplified-rasm`.
    var edition: String?
    var text: String
    var prefix: String?
    var details: [String]
    var count: Int?
    var countLabel: String?
    var targetOptions: [Int]?
    var noteIndex: Int?
    /// A review item's card shows these instead of the text and footer (`cardMarkup` for `item.review`).
    var reviewTitle: String?
    var reviewCopy: String?

    var isQuran: Bool { kind == "quran" }
    /// Mushaf (Uthmani) text goes through `MushafEncoding.kfgqpc` into KFGQPC HAFS; a Quran item kept in the simplified
    /// (imla'i) text is set in Uthman Taha as written, since HAFS would draw its final ي undotted.
    var isMushafText: Bool { isQuran && edition != "simplified-rasm" }
    var isReview: Bool { kind == "review" }
    /// `isExplicitlyCounted(item)`: shows `count/target` rather than «اضغط بعد القراءة».
    var isCounted: Bool { (count ?? 0) != 0 || targetOptions != nil }

    /// Details shown on the card: all of them, or those before `noteIndex` when the rest open in a sheet.
    var visibleDetails: ArraySlice<String> {
        guard let noteIndex, noteIndex < details.count else { return details[...] }
        return details[..<noteIndex]
    }

    /// Whether the card has «المصدر والتفاصيل» (`hasExtendedDetails`).
    var hasExtendedDetails: Bool { noteIndex.map { $0 < details.count } ?? false }

    /// The card's source chip (`cardSource` in the PWA): the first visible detail that is only a sura's name
    /// («البقرة») or only a narration («(رواه مسلم)») of at most ``narrationLimit`` characters; a longer one stays in
    /// the well. A sura's name is followed by the ayah numbers the text's ﴿n﴾ markers carry, «البقرة · ٢٥٥» or
    /// «الإخلاص · ١ – ٤»; nothing else supplies them. spec/sessions/fixtures/card-source.json records the PWA's results.
    var cardSource: CardSource? {
        for (index, detail) in visibleDetails.enumerated() {
            if let sura = detail.wholeMatch(of: /«([^«»]+)»/)?.output.1 {
                let ayahs = text.matches(of: /﴿([٠-٩]+)﴾/).map { String($0.output.1) }
                guard let first = ayahs.first, let last = ayahs.last else {
                    return CardSource(index: index, text: String(sura), accessibilityLabel: "سورة \(sura)")
                }
                return first == last
                    ? CardSource(index: index, text: "\(sura) · \(first)", accessibilityLabel: "سورة \(sura)، الآية \(first)")
                    : CardSource(index: index, text: "\(sura) · \(first) – \(last)",
                                 accessibilityLabel: "سورة \(sura)، الآيات من \(first) إلى \(last)")
            }
            if let narration = detail.wholeMatch(of: /\(?\s*(رواه [^()]+?)\s*\)?\.?/)?.output.1,
               narration.unicodeScalars.count <= Self.narrationLimit {
                return CardSource(index: index, text: String(narration), accessibilityLabel: String(narration))
            }
        }
        return nil
    }

    /// The longest narration the chip takes, in Unicode scalars (the PWA's `String.length`, the same for Arabic).
    static let narrationLimit = 40

    /// The visible details without the one the source chip shows: the card's well.
    var wellDetails: [String] {
        var shown = Array(visibleDetails)
        if let source = cardSource { shown.remove(at: source.index) }
        return shown
    }

    struct CardSource: Equatable, Sendable {
        /// Its position in ``visibleDetails``.
        var index: Int
        var text: String
        var accessibilityLabel: String
    }
}

/// A ruqyah segment as its page shows it (`content/ruqyah.v1.json`).
struct RuqyahSegmentContent: Decodable, Equatable, Sendable {
    struct Ayah: Decodable, Equatable, Sendable {
        var number: Int
        var text: String
    }

    var id: String
    var surah: String
    var surahNumber: Int
    var range: String
    var `repeat`: Int
    var basmala: Bool
    var ayahs: [Ayah]

    /// The sura the segment belongs to: its ID up to the first «-» (`qaf-1-8` → `qaf`).
    var suraID: String { String(id.prefix { $0 != "-" }) }
}

/// One sura of the ruqyah, as the ruqyah PWA groups the pack (`RUQYAH_SUWAR`, `ruqyahContentJs` in
/// `tools/content-lib.mjs`): its segments are consecutive in the pack and share their sura's name.
struct RuqyahSura: Equatable, Sendable {
    /// `qaf`, `jinn`, `takwir`, `kafirun`, `nas`: the deep-link and storage key.
    var id: String
    /// «سورة ق».
    var surah: String
    /// The segments' positions in the pack (``BundledContent/ruqyah`` and `packs.ruqyahSegments`).
    var segments: Range<Int>

    /// The chip's name, without «سورة » (`suraShortName`).
    var shortName: String { surah.hasPrefix("سورة ") ? String(surah.dropFirst(5)) : surah }
}

/// A «سور» page (`content/suwar.v1.json`): consecutive ayahs of one sura, read as one card.
struct SuwarPageContent: Decodable, Equatable, Sendable {
    var id: String
    /// «الآيات ١ – ٤».
    var range: String
    var ayahs: [RuqyahSegmentContent.Ayah]
}

/// One sura of «سور» (`suwarContent.suwar`): its pages in reading order.
struct SuwarSura: Decodable, Equatable, Sendable {
    /// `kahf`, `yasin`, `saffat`, `waqiah`, `mulk`: the storage key.
    var id: String
    /// «سورة الكهف».
    var surah: String
    var surahNumber: Int
    var pages: [SuwarPageContent]

    /// The chip's name, without «سورة » (`suraShortName`).
    var shortName: String { surah.hasPrefix("سورة ") ? String(surah.dropFirst(5)) : surah }
}

/// The «سور» pack as the section shows it.
struct SuwarContent: Decodable, Equatable, Sendable {
    /// Printed above each sura's first page (`suraPageMarkup`), in the pack's mushaf text.
    var basmala: String
    var suwar: [SuwarSura]
}

/// The «الصلاة على النبي ﷺ» deck (`content/salawat.v1.json`): al-Ahzab 56 and the Friday virtue on its opening card,
/// then each salawat.
struct SalawatContent: Decodable, Equatable, Sendable {
    /// A line under a salawat or the Friday virtue, with the hadith it quotes (`reference/hadith.salawat.json`).
    struct Note: Decodable, Equatable, Sendable {
        var text: String
        var hadith: String?
    }

    struct Quran: Decodable, Equatable, Sendable {
        /// Uthmani text closed by its ayah markers ﴿n﴾, set in KFGQPC HAFS like the adhkar's Quran items.
        var text: String
        /// «الأحزاب ٥٦».
        var citation: String
    }

    struct Item: Decodable, Equatable, Sendable, Identifiable {
        var id: String
        var title: String
        var text: String
        var note: Note?
    }

    var quran: Quran
    var virtue: Note
    var items: [Item]
}

/// The «أذكار النوم» deck (`content/sleep.v1.json`): what is read and said at bedtime and at night, each with its source.
struct SleepContent: Decodable, Equatable, Sendable {
    /// A line under an item, with the hadith it quotes (`reference/hadith.sleep.json`).
    struct Note: Decodable, Equatable, Sendable {
        var text: String
        var hadith: String?
    }

    struct Passage: Decodable, Equatable, Sendable {
        /// Whether the passage opens with the basmala, as a whole sura does.
        var basmala: Bool
        /// Uthmani text closed by its ayah markers ﴿n﴾, set in KFGQPC HAFS like the adhkar's Quran items.
        var text: String
        /// «البقرة ٢٥٥».
        var citation: String
    }

    struct Item: Decodable, Equatable, Sendable, Identifiable {
        var id: String
        var title: String?
        var prefix: String?
        /// Quran passages read in turn. A `sura` item gets its sura from the suwar pack here (``resolvingSuwar(_:)``).
        var quran: [Passage]?
        /// A whole sura of the suwar pack, by its id.
        var sura: String?
        var text: String?
        var steps: [String]?
        /// How many times the item is said (sleep-04 and sleep-06: 3): its card's target. Absent means once.
        var count: Int?
        var countLabel: String?
        var note: Note?
        /// The prayers an after-prayer item of the library pack is said after; absent means every one.
        var prayers: [ObligatoryPrayer]?
    }

    var items: [Item]
    /// Printed above a passage that opens a sura: the suwar pack's basmala.
    var basmala = ""

    private enum CodingKeys: String, CodingKey { case items }

    /// Each `sura` item as one passage of the suwar pack's sura, its pages' ayat joined with their markers ﴿n﴾.
    func resolvingSuwar(_ suwar: SuwarContent) throws -> SleepContent {
        var resolved = self
        resolved.basmala = suwar.basmala
        for index in resolved.items.indices {
            guard let id = resolved.items[index].sura else { continue }
            guard let sura = suwar.suwar.first(where: { $0.id == id }) else {
                throw BundledContentError.missingContent(id: "sleep sura \(id)")
            }
            let text = sura.pages.flatMap(\.ayahs).map { "\($0.text) ﴿\(ArabicFormat.number($0.number))﴾" }
                .joined(separator: " ")
            resolved.items[index].quran = [Passage(basmala: true, text: text, citation: sura.shortName)]
        }
        return resolved
    }
}

/// Adhkar said on an occasion (`content/library.v1.json`), in sections: «أذكار بعد الصلاة» and «أذكار الاستيقاظ». Its
/// items have the sleep pack's shape.
struct LibraryContent: Decodable, Equatable, Sendable {
    struct Section: Decodable, Equatable, Sendable, Identifiable {
        var id: String
        var title: String
        var items: [SleepContent.Item]
    }

    var sections: [Section]

    /// The cards of one of the library's decks, in pack order; an after-prayer deck leaves out the items said after
    /// other prayers only.
    func items(of deck: ReadingDeck) -> [SleepContent.Item] {
        (sections.first { $0.id == deck.librarySection }?.items ?? []).filter { deck.includes(prayers: $0.prayers) }
    }
}

/// The reference groups of أخرى (`content/occasions.v1.json`): adhkar said when their occasion comes, in sections. Its
/// items have the sleep pack's shape.
struct OccasionsContent: Decodable, Equatable, Sendable {
    struct Group: Decodable, Equatable, Sendable, Identifiable {
        var id: String
        var title: String
        /// What a card without a `countLabel` says in place of a counter; «عند مناسبته» if absent.
        var footer: String?
        var sections: [LibraryContent.Section]
    }

    var groups: [Group]
}

/// The packs bundled with the app (NATIVE_APP_PLAN.md §5.4), read from the repository's `content/` at build time.
struct BundledContent: Sendable {
    /// What the session rules read.
    var packs: ContentPacks
    var adhkar: SessionPeriods<[AdhkarItemContent]>
    var ruqyah: [RuqyahSegmentContent]
    var suwar: SuwarContent
    var salawat: SalawatContent
    var sleep: SleepContent
    var library: LibraryContent
    var occasions: OccasionsContent
    var manifest: ContentManifest

    /// The ruqyah's suras in pack order.
    var ruqyahSuwar: [RuqyahSura] {
        var suwar: [RuqyahSura] = []
        for (index, segment) in ruqyah.enumerated() {
            if let last = suwar.last, last.id == segment.suraID {
                suwar[suwar.count - 1].segments = last.segments.lowerBound..<(index + 1)
            } else {
                suwar.append(RuqyahSura(id: segment.suraID, surah: segment.surah, segments: index..<(index + 1)))
            }
        }
        return suwar
    }

    static func load(from bundle: Bundle = .main) throws -> BundledContent {
        let manifest = try JSONDecoder().decode(ContentManifest.self, from: try resource("manifest.json", in: bundle))
        return try verified(manifest, in: bundle)
    }

    /// Checks every pack `manifest` lists against its SHA-256, then decodes and validates the packs the app reads.
    /// Each check throws, so a Release build refuses an inconsistent bundle as a Debug build does, before any pack is
    /// used or recorded.
    private static func verified(_ manifest: ContentManifest, in bundle: Bundle) throws -> BundledContent {
        var files: [String: Data] = [:]
        for (packId, pack) in manifest.packs.sorted(by: { $0.key < $1.key }) {
            let data = try resource(pack.file, in: bundle)
            let checksum = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            guard checksum == pack.sha256 else {
                throw BundledContentError.checksumMismatch(file: pack.file, expected: pack.sha256, actual: checksum)
            }
            files[packId] = data
        }
        guard let adhkarData = files["adhkar"] else { throw BundledContentError.missingPack(id: "adhkar") }
        guard let ruqyahData = files["ruqyah"] else { throw BundledContentError.missingPack(id: "ruqyah") }
        guard let suwarData = files["suwar"] else { throw BundledContentError.missingPack(id: "suwar") }
        guard let salawatData = files["salawat"] else { throw BundledContentError.missingPack(id: "salawat") }
        guard let sleepData = files["sleep"] else { throw BundledContentError.missingPack(id: "sleep") }
        guard let libraryData = files["library"] else { throw BundledContentError.missingPack(id: "library") }
        guard let occasionsData = files["occasions"] else { throw BundledContentError.missingPack(id: "occasions") }
        let adhkar = try JSONDecoder().decode(AdhkarPack.self, from: adhkarData)
        let ruqyah = try JSONDecoder().decode(RuqyahPack.self, from: ruqyahData)
        let suwar = try JSONDecoder().decode(SuwarContent.self, from: suwarData)
        let content = BundledContent(
            packs: try ContentPacks(adhkarPack: adhkarData, ruqyahPack: ruqyahData, sleepPack: sleepData,
                                    salawatPack: salawatData, libraryPack: libraryData),
            adhkar: SessionPeriods(morning: adhkar.periods.morning, evening: adhkar.periods.evening),
            ruqyah: ruqyah.segments,
            suwar: suwar,
            salawat: try JSONDecoder().decode(SalawatContent.self, from: salawatData),
            sleep: try JSONDecoder().decode(SleepContent.self, from: sleepData).resolvingSuwar(suwar),
            library: try JSONDecoder().decode(LibraryContent.self, from: libraryData),
            occasions: try JSONDecoder().decode(OccasionsContent.self, from: occasionsData),
            manifest: manifest)
        try content.validate()
        return content
    }

    /// Every item and segment the rules deal in has its card content, in the same order, so a card can always be
    /// drawn. IDs are unique across both packs and every `noteIndex` is the index of one of its item's details, as
    /// `tools/content-validate.mjs` requires. Fails at launch, naming the item, rather than at first render.
    func validate() throws {
        var ids = Set<String>()
        for id in (adhkar.morning + adhkar.evening).map(\.id) + ruqyah.map(\.id) {
            guard ids.insert(id).inserted else { throw BundledContentError.duplicateID(id: id) }
        }
        for item in adhkar.morning + adhkar.evening {
            if let noteIndex = item.noteIndex, !item.details.indices.contains(noteIndex) {
                throw BundledContentError.invalidNoteIndex(id: item.id, noteIndex: noteIndex)
            }
        }
        for period in Period.allCases {
            let texts = Dictionary(adhkar[period].map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            if let missing = packs.adhkar[period].first(where: { texts[$0.id] == nil }) {
                throw BundledContentError.missingContent(id: missing.id)
            }
        }
        for (index, segment) in packs.ruqyahSegments.enumerated() where ruqyah[safe: index]?.id != segment.id {
            throw BundledContentError.missingContent(id: segment.id)
        }
        // As `ruqyahContentJs`: every segment ID names its sura, whose segments are consecutive and share one name
        // and number, so the per-sura decks cover the pack exactly once.
        var suraIDs = Set<String>()
        for sura in ruqyahSuwar {
            let segments = ruqyah[sura.segments]
            guard !sura.id.isEmpty, sura.id.count < segments.first!.id.count, suraIDs.insert(sura.id).inserted,
                  segments.allSatisfy({ $0.surah == sura.surah && $0.surahNumber == segments.first!.surahNumber })
            else { throw BundledContentError.invalidSura(id: segments.first!.id) }
        }
        // «سور» keys reads by page and completions by sura, so both are unique, and every sura has a page to show and
        // every page an ayah, as `tools/content-validate.mjs` requires.
        var suwarIDs = Set<String>()
        var pageIDs = Set<String>()
        for sura in suwar.suwar {
            guard !sura.id.isEmpty, suwarIDs.insert(sura.id).inserted, !sura.pages.isEmpty else {
                throw BundledContentError.invalidSuwarSura(id: sura.id)
            }
            for page in sura.pages {
                guard pageIDs.insert(page.id).inserted else { throw BundledContentError.duplicateID(id: page.id) }
                guard !page.ayahs.isEmpty else { throw BundledContentError.missingContent(id: page.id) }
            }
        }
        guard !suwar.suwar.isEmpty else { throw BundledContentError.invalidSuwarSura(id: "") }
        guard !salawat.items.isEmpty else { throw BundledContentError.missingContent(id: "salawat") }
        guard !sleep.items.isEmpty else { throw BundledContentError.missingContent(id: "sleep") }
        for deck in ReadingDeck.allCases {
            guard let section = deck.librarySection else { continue }
            guard !library.items(of: deck).isEmpty else { throw BundledContentError.missingContent(id: section) }
        }
        // Each reference deck has its group, and every section a card to show.
        for deck in DeckID.references {
            guard let group = occasions.groups.first(where: { $0.id == deck.rawValue }), !group.sections.isEmpty,
                  group.sections.allSatisfy({ !$0.items.isEmpty })
            else { throw BundledContentError.missingContent(id: deck.rawValue) }
        }
        // The reading decks key counts by item ID, and the salawat opening card's ID is the deck's own.
        var readingIDs: Set<String> = [ReadingDeckModel.salawatOpeningID]
        for id in salawat.items.map(\.id) + sleep.items.map(\.id) + library.sections.flatMap(\.items).map(\.id)
            + occasions.groups.flatMap(\.sections).flatMap(\.items).map(\.id) {
            guard readingIDs.insert(id).inserted else { throw BundledContentError.duplicateID(id: id) }
        }
    }

    /// Records each bundled pack's version in `content_installs` when it differs from the installed one. Every pack
    /// is first verified as `load(from:)` verifies it, and the changed rows are written in one transaction, so a
    /// refused bundle or row leaves every row as it was. A recorded checksum is the manifest's SHA-256, which the
    /// bundled file was just found to have.
    static func recordInstalls(from bundle: Bundle = .main, manifest: ContentManifest, in database: AppDatabase,
                               now: Date = Date()) throws {
        _ = try verified(manifest, in: bundle)
        let installed = Dictionary(uniqueKeysWithValues: try database.contentInstalls.installs().map { ($0.packId, $0) })
        var changed: [ContentInstall] = []
        for (packId, pack) in manifest.packs.sorted(by: { $0.key < $1.key }) {
            if let current = installed[packId], current.version == pack.version, current.checksum == pack.sha256 {
                continue
            }
            changed.append(ContentInstall(packId: packId, version: pack.version, checksum: pack.sha256,
                                          installedAt: now))
        }
        guard !changed.isEmpty else { return }
        try database.contentInstalls.record(changed)
    }

    private static func resource(_ name: String, in bundle: Bundle) throws -> Data {
        if let directory = TestHooks.contentDirectory {
            return try Data(contentsOf: directory.appendingPathComponent(name))
        }
        guard let url = bundle.url(forResource: name, withExtension: nil) else {
            throw BundledContentError.missingResource(name: name)
        }
        return try Data(contentsOf: url)
    }

    private struct AdhkarPack: Decodable {
        struct Periods: Decodable {
            var morning: [AdhkarItemContent]
            var evening: [AdhkarItemContent]
        }

        var periods: Periods
    }

    private struct RuqyahPack: Decodable {
        var segments: [RuqyahSegmentContent]
    }
}

/// `content/manifest.json`.
struct ContentManifest: Decodable, Sendable {
    struct Pack: Decodable, Sendable {
        var file: String
        var version: String
        var sha256: String
    }

    var packs: [String: Pack]
}

/// The launch failure view shows `localizedDescription`, which is `description`: it names the pack, file or item.
enum BundledContentError: Error, Equatable, CustomStringConvertible, LocalizedError {
    /// A pack lists an item or segment with no card content.
    case missingContent(id: String)
    /// The bundle has no file of this name.
    case missingResource(name: String)
    /// `manifest.json` does not list a pack the app reads.
    case missingPack(id: String)
    /// A pack's bytes do not have the SHA-256 that `manifest.json` gives for them.
    case checksumMismatch(file: String, expected: String, actual: String)
    /// Two items or segments share an ID, which progress and counts are keyed by.
    case duplicateID(id: String)
    /// An item's `noteIndex` is not the index of one of its details.
    case invalidNoteIndex(id: String, noteIndex: Int)
    /// A ruqyah segment's ID names no sura, or its sura's segments are not consecutive or disagree on its name.
    case invalidSura(id: String)
    /// A «سور» sura has no ID, shares one with another sura, or has no pages; or the pack has no sura.
    case invalidSuwarSura(id: String)

    var description: String {
        switch self {
        case let .missingContent(id): "Bundled content has no card for \(id)"
        case let .missingResource(name): "Bundled content has no \(name)"
        case let .missingPack(id): "content/manifest.json lists no \(id) pack"
        case let .checksumMismatch(file, expected, actual):
            "\(file) has SHA-256 \(actual), not \(expected) as content/manifest.json gives"
        case let .duplicateID(id): "Bundled content has more than one item or segment with the ID \(id)"
        case let .invalidNoteIndex(id, noteIndex): "\(id) has noteIndex \(noteIndex), outside its details"
        case let .invalidSura(id): "Ruqyah segment \(id) does not continue one sura of the pack"
        case let .invalidSuwarSura(id): "Suwar pack sura «\(id)» is not a sura with pages and a unique ID"
        }
    }

    var errorDescription: String? { description }
}
