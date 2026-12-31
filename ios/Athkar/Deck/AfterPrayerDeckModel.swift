import AthkarCore
import Foundation
import Observation

/// «أذكار بعد الصلاة» (spec/sessions/deck-definition.md §13): one reading deck for each of the five prayers, picked by
/// the chips, each with its own counts, completion and history. Its day turns at Fajr (``AfterPrayer/day(at:in:shown:schedule:)``),
/// and it opens on the current prayer. Resets cover the five prayers together.
@MainActor
@Observable
final class AfterPrayerDeckModel: DeckModel {
    let definition = DeckDefinition.afterPrayer
    /// The prayer on screen. Not stored: the section opens on the current prayer.
    private(set) var selected: ObligatoryPrayer = .fajr

    /// In prayer order.
    @ObservationIgnored private let decks: [ReadingDeckModel]
    @ObservationIgnored private let repository: ReadingRepository
    @ObservationIgnored private let report: (any Error) -> Void
    /// The day and prayer the deck last followed (``follow(_:)``).
    @ObservationIgnored private var followed: Turn?

    private struct Turn: Equatable {
        var date: String
        var prayer: ObligatoryPrayer
    }

    init(database: AppDatabase, content: BundledContent, today: String,
         report: @escaping (any Error) -> Void) throws {
        decks = try ReadingDeck.afterPrayer.map {
            try ReadingDeckModel($0, database: database, content: content, today: today, report: report)
        }
        repository = database.reading
        self.report = report
    }

    /// One prayer's deck.
    func deck(after prayer: ObligatoryPrayer) -> ReadingDeckModel {
        decks.first { $0.deck.prayer == prayer } ?? decks[0]
    }

    private var shown: ReadingDeckModel { deck(after: selected) }

    /// The local date the decks show: the earliest, if a rollover could not read one of them.
    var date: String { decks.map(\.date).min() ?? "" }

    /// `ensureCurrentDay`, on the after-prayer day. A day that one prayer cannot read stops there, reported once; the
    /// next `ensureCurrentDay` tries again.
    func roll(to today: String) {
        for deck in decks {
            deck.roll(to: today)
            guard deck.date == today else { return }
        }
    }

    func reload() {
        for deck in decks { deck.reload() }
    }

    /// Turns to the current prayer when the prayer or the day has changed since it last did; until then a chip the
    /// reader picked stays.
    func follow(_ prayer: ObligatoryPrayer) {
        let turn = Turn(date: date, prayer: prayer)
        guard turn != followed else { return }
        followed = turn
        selected = prayer
    }

    // MARK: Sections

    var sections: [DeckSection] {
        decks.compactMap { deck in
            guard let prayer = deck.deck.prayer else { return nil }
            let name = "بعد صلاة \(prayer.arabicName)"
            return DeckSection(id: prayer.rawValue, title: prayer.arabicName, isComplete: deck.isComplete,
                               accessibilityLabel: deck.isComplete ? "\(name)، مكتملة اليوم" : name)
        }
    }

    var selectedSectionID: String? { selected.rawValue }

    func selectSection(_ id: String) {
        guard let prayer = ObligatoryPrayer(rawValue: id) else { return }
        selected = prayer
    }

    var cardsLabel: String { shown.cardsLabel }

    // MARK: The shown prayer's deck

    var cards: [DeckCard] { shown.cards }
    var currentIndex: Int { shown.currentIndex }
    var summary: DeckSummary { shown.summary }
    var isComplete: Bool { shown.isComplete }
    var completion: DeckCompletion { shown.completion }

    var advancesUnfinished: Bool {
        get { shown.advancesUnfinished }
        set { for deck in decks { deck.advancesUnfinished = newValue } }
    }

    func show(_ index: Int) { shown.show(index) }
    func canMoveForward(from index: Int) -> Bool { shown.canMoveForward(from: index) }
    func tap(cardAt index: Int) -> DeckChange? { shown.tap(cardAt: index) }
    func setTarget(_ target: Int, forCardAt index: Int) -> DeckChange? { nil }
    func resetConfirmation(forCardAt index: Int) -> DeckConfirmation? { nil }
    func resetCard(at index: Int) { shown.resetCard(at: index) }

    // MARK: The whole day

    /// The أخرى row: the idle line until a prayer has a count, then the prayers complete, «N من ٥ صلوات».
    var listSummary: DeckSummary {
        let done = decks.filter(\.isComplete).count
        let progress = "\(ArabicFormat.number(done)) من \(ArabicFormat.number(decks.count)) صلوات"
        let isIdle = done == 0 && !decks.contains { $0.hasCountToday }
        return DeckSummary(copy: isIdle ? definition.listIdle ?? progress : progress, value: done, total: decks.count,
                           isComplete: isDayComplete, accessibilityLabel: "\(definition.title): \(progress)")
    }

    var isDayComplete: Bool { decks.allSatisfy(\.isComplete) }

    /// Every card once, for the search: a card of all five prayers without a section, and one said after a single
    /// prayer under it.
    var everyCard: [(card: DeckCard, section: String?)] {
        var seen: Set<String> = []
        return decks.flatMap { deck in
            deck.cards.filter { seen.insert($0.id).inserted }.map { card in
                let isEverywhere = decks.allSatisfy { other in other.cards.contains { $0.id == card.id } }
                return (card: card, section: isEverywhere ? nil : deck.deck.prayer?.rawValue)
            }
        }
    }

    // MARK: Scoped reset

    var canReset: Bool { decks.contains { $0.canReset } }

    /// The confirmation counts each earlier day once, however many prayers it recorded.
    func confirmation(for scope: ResetScope) -> DeckConfirmation? {
        guard let removal = Self.removal(scope) else { return nil }
        return scope.confirmation(
            recordedDays: (try? repository.recordedDayCount(ReadingDeck.afterPrayer, removal, before: date)) ?? 0)
    }

    /// The five prayers in one transaction, then each is read again. A reset that is not stored changes nothing and
    /// returns `false`.
    @discardableResult
    func reset(_ scope: ResetScope) -> Bool {
        do {
            try repository.reset(ReadingDeck.afterPrayer, on: date, removing: Self.removal(scope))
        } catch {
            report(error)
            return false
        }
        reload()
        return true
    }

    private static func removal(_ scope: ResetScope) -> HistoryRemoval? {
        switch scope {
        case .day: nil
        case .week: .week(endingAt: Date(), in: .current)
        case .everything: .all
        }
    }
}

extension ObligatoryPrayer {
    /// «الفجر» … «العشاء».
    var arabicName: String {
        switch self {
        case .fajr: "الفجر"
        case .dhuhr: "الظهر"
        case .asr: "العصر"
        case .maghrib: "المغرب"
        case .isha: "العشاء"
        }
    }
}
