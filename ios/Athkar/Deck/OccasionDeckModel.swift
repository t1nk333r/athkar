import AthkarCore
import Foundation
import Observation

/// A reference group of أخرى (`content/occasions.v1.json`; spec/sessions/deck-definition.md §14): adhkar said when
/// their occasion comes, one section at a time, picked by the chips. It is for reading only: no card is counted, locks
/// or is stored, so the group has no progress, completion, reset or day. The shown section and each section's card are
/// kept until the app closes.
@MainActor
@Observable
final class OccasionDeckModel: DeckModel {
    let definition: DeckDefinition
    private(set) var selectedSection: String
    var advancesUnfinished = false
    /// Section ID → the card it shows.
    private var indices: [String: Int] = [:]

    @ObservationIgnored private let group: OccasionsContent.Group
    /// Section ID → its cards.
    @ObservationIgnored private let sectionCards: [String: [DeckCard]]

    init(_ id: DeckID, group: OccasionsContent.Group, basmala: String) {
        self.group = group
        definition = .occasion(id, title: group.title)
        selectedSection = group.sections.first?.id ?? ""
        sectionCards = Dictionary(group.sections.map { ($0.id, Self.cards($0, footer: group.footer ?? "عند مناسبته", basmala: basmala)) },
                                  uniquingKeysWith: { first, _ in first })
    }

    // MARK: Sections

    var sections: [DeckSection] {
        group.sections.map {
            DeckSection(id: $0.id, title: $0.title, isComplete: false, accessibilityLabel: $0.title)
        }
    }

    var selectedSectionID: String? { selectedSection }

    func selectSection(_ id: String) {
        guard sectionCards[id] != nil else { return }
        selectedSection = id
    }

    private var sectionTitle: String { group.sections.first { $0.id == selectedSection }?.title ?? definition.title }

    var cardsLabel: String { "بطاقات \(sectionTitle)" }

    // MARK: Cards

    var cards: [DeckCard] { sectionCards[selectedSection] ?? [] }
    var currentIndex: Int { indices[selectedSection] ?? 0 }

    func show(_ index: Int) {
        indices[selectedSection] = max(0, min(index, cards.count - 1))
    }

    func canMoveForward(from index: Int) -> Bool { index < cards.count - 1 }
    func tap(cardAt index: Int) -> DeckChange? { nil }
    func setTarget(_ target: Int, forCardAt index: Int) -> DeckChange? { nil }
    func resetConfirmation(forCardAt index: Int) -> DeckConfirmation? { nil }
    func resetCard(at index: Int) {}

    /// Every card with its section, for the search.
    var everyCard: [(card: DeckCard, section: LibraryContent.Section)] {
        group.sections.flatMap { section in (sectionCards[section.id] ?? []).map { (card: $0, section: section) } }
    }

    // MARK: Summary

    var isComplete: Bool { false }
    var summary: DeckSummary { Self.summary(of: cards.count, title: sectionTitle) }
    /// The أخرى row: how many adhkar the group has.
    var listSummary: DeckSummary {
        Self.summary(of: group.sections.reduce(0) { $0 + $1.items.count }, title: definition.title)
    }

    /// Never shown: nothing completes.
    var completion: DeckCompletion {
        DeckCompletion(title: definition.title, message: "", time: nil, dismissTitle: "تم", primary: nil)
    }

    private static func summary(of count: Int, title: String) -> DeckSummary {
        let copy = "\(ArabicFormat.number(count)) \((3...10).contains(count % 100) ? "أذكار" : "ذكرًا")"
        return DeckSummary(copy: copy, value: 0, total: max(1, count), isComplete: false,
                           accessibilityLabel: "\(title): \(copy)")
    }

    // MARK: Reset

    var canReset: Bool { false }
    func confirmation(for scope: ResetScope) -> DeckConfirmation? { nil }
    @discardableResult
    func reset(_ scope: ResetScope) -> Bool { false }

    // MARK: Private

    /// Uncounted cards, whose footer says how many times the dhikr is said, or the group's `footer`.
    private static func cards(_ section: LibraryContent.Section, footer: String, basmala: String) -> [DeckCard] {
        section.items.enumerated().map { index, item in
            let n = ArabicFormat.number(index + 1)
            let footer = item.countLabel ?? footer
            let label = "البطاقة \(n)، \(footer)"
            return DeckCard(
                id: item.id, number: index + 1, content: .reading(ReadingCardContent(item, basmala: basmala)),
                count: 0, target: 1, requirement: "", targetOptions: nil, status: .text(footer), isReview: false,
                progressLabel: label, tapLabel: label, resetLabel: "", targetLabel: "", isUncounted: true)
        }
    }
}
