import AthkarCore
import SwiftUI

/// One searchable card: its deck, its place there and its text, normalised once (spec/search/search.md).
struct SearchEntry: Identifiable, Equatable {
    /// A run of the card's text, in the mushaf's spelling (set in the mushaf face) or not.
    struct Block: Equatable {
        var text: String
        var mushaf = false
    }

    let deck: DeckID
    /// The ruqyah sura the segment belongs to, the only prayer the card is said after, or a reference
    /// group's section, selected before it opens.
    let section: String?
    /// «أذكار الصباح», «رقية القرين · ق».
    let title: String
    let cardID: String
    /// 1-based, as the card's own number (within its sura for the ruqyah).
    let number: Int
    let heading: String?
    let blocks: [Block]
    let details: [String]
    let normalized: String

    var id: String { "\(deck.rawValue)/\(cardID)" }

    /// The morning and evening adhkar, «أذكار النوم», «الصلاة على النبي ﷺ», «أذكار الاستيقاظ», «أذكار بعد الصلاة» (each
    /// card once), every ruqyah segment and the reference groups, in that order.
    /// «سور» is left out: it is a mushaf to read, not a list of adhkar.
    @MainActor
    static func index(_ app: AppModel) -> [SearchEntry] {
        let decks = [DeckID.morning, .evening, .sleep, .salawat, .waking].flatMap { id -> [SearchEntry] in
            let deck = app.deck(id)
            return deck.cards.compactMap { entry($0, deck: id, title: deck.definition.title) }
                .sorted { $0.number < $1.number }
        }
        let afterPrayer = app.afterPrayer.everyCard.compactMap {
            entry($0.card, deck: .afterPrayer, section: $0.section, title: app.afterPrayer.definition.title)
        }
        let ruqyahTitle = app.ruqyah.definition.title
        let ruqyah = app.ruqyah.everySegment.map { sura, number, segment in
            make(deck: .ruqyah, section: sura.id, title: "\(ruqyahTitle) · \(sura.shortName)", cardID: segment.id,
                 number: number, heading: "\(segment.surah)، \(segment.range)",
                 blocks: [Block(text: segment.ayahs.map(\.text).joined(separator: " "), mushaf: true)], details: [])
        }
        let occasions = DeckID.references.flatMap { id in
            (app.occasions[id]?.everyCard ?? []).compactMap {
                entry($0.card, deck: id, section: $0.section.id,
                      title: "\(app.deck(id).definition.title) · \($0.section.title)")
            }
        }
        return decks + afterPrayer + ruqyah + occasions
    }

    private static func entry(_ card: DeckCard, deck: DeckID, section: String? = nil, title: String) -> SearchEntry? {
        switch card.content {
        case let .dhikr(item):
            guard !item.isReview else { return nil }
            var blocks = [Block(text: item.text, mushaf: item.isMushafText)]
            if let count = item.countLabel { blocks.append(Block(text: count)) }
            return make(deck: deck, section: section, title: title, cardID: card.id, number: card.number,
                        heading: item.prefix, headingIsMushaf: item.isMushafText, blocks: blocks,
                        details: item.details)
        case let .reading(item):
            let blocks = item.passages.map { Block(text: $0.text, mushaf: true) }
                + [item.text].compactMap { $0 }.map { Block(text: $0) }
                + item.steps.map { Block(text: $0) }
            let heading = [item.title, item.prefix].compactMap { $0 }.joined(separator: " · ")
            return make(deck: deck, section: section, title: title, cardID: card.id, number: card.number,
                        heading: heading.isEmpty ? nil : heading, blocks: blocks,
                        details: item.passages.map(\.citation) + [item.note].compactMap { $0 })
        case .ruqyah, .page:
            return nil
        }
    }

    /// The entry, with its heading, every block and every detail searchable; mushaf text in both readings
    /// (``ArabicSearch/searchable(_:mushaf:)``).
    private static func make(deck: DeckID, section: String?, title: String, cardID: String, number: Int,
                             heading: String?, headingIsMushaf: Bool = false, blocks: [Block],
                             details: [String]) -> SearchEntry {
        let parts = [heading.map { Block(text: $0, mushaf: headingIsMushaf) }].compactMap { $0 } + blocks
            + details.map { Block(text: $0) }
        let normalized = parts.map { ArabicSearch.searchable($0.text, mushaf: $0.mushaf) }.joined(separator: " ")
        return SearchEntry(deck: deck, section: section, title: title, cardID: cardID, number: number,
                           heading: heading, blocks: blocks, details: details, normalized: normalized)
    }
}

/// «بحث في الأذكار»: a field over the bundled adhkar's text, its results in deck order, and a result's whole card.
/// «افتح البطاقة» hands the card to `choose`, which opens it once this sheet has closed.
struct SearchView: View {
    let app: AppModel
    /// Closes the sheet.
    let dismiss: () -> Void
    /// Closes the sheet and opens `entry`'s card after it.
    let choose: (SearchEntry) -> Void

    @Environment(\.palette) private var palette
    @State private var query = ""
    @State private var entries: [SearchEntry] = []
    @State private var shown: SearchEntry?

    private var results: [SearchEntry] {
        let words = ArabicSearch.words(query)
        return entries.filter { ArabicSearch.matches(words, in: $0.normalized) }
    }

    var body: some View {
        NavigationStack {
            List {
                if ArabicSearch.words(query).isEmpty {
                    Text("اكتب كلمة أو أكثر من الذكر، بتشكيل أو بدونه.")
                        .foregroundStyle(palette.textSecondary)
                        .listRowBackground(Color.clear)
                } else if results.isEmpty {
                    Text("لا نتائج.")
                        .foregroundStyle(palette.textSecondary)
                        .listRowBackground(Color.clear)
                        .accessibilityIdentifier("search.empty")
                } else {
                    ForEach(results) { entry in
                        Button {
                            shown = entry
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(entry.title) · \(ArabicFormat.number(entry.number))")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(palette.accentStrong)
                                // The text, not the heading: three suras share the basmala as their prefix.
                                Text(entry.blocks.first?.text ?? entry.heading ?? "")
                                    .font(.body)
                                    .foregroundStyle(palette.textPrimary)
                                    .lineLimit(2)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(palette.surface)
                        .accessibilityIdentifier("search.result.\(entry.id)")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(palette.background)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "بحث في الأذكار")
            .navigationTitle("بحث في الأذكار")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إغلاق", action: dismiss).accessibilityIdentifier("search.close")
                }
            }
            .sheet(item: $shown) { entry in
                SearchResultView(entry: entry, canOpen: canOpen(entry)) { choose(entry) }
                    .adhanBar(app.adhan)
                    .environment(\.palette, palette)
            }
        }
        .tint(palette.accentStrong)
        .task { entries = SearchEntry.index(app) }
    }

    /// Whether «افتح البطاقة» is offered: a card with a section always (it opens its sura, prayer or section, at the card when the
    /// deck can move there); another card when its deck can move there from the current card.
    private func canOpen(_ entry: SearchEntry) -> Bool {
        guard entry.section == nil else { return true }
        let deck = app.deck(entry.deck)
        return deck.cards.firstIndex { $0.id == entry.cardID }.map { deck.canReach($0) } ?? false
    }
}

/// A result's whole card, read-only: the text, mushaf text in the mushaf face, its source lines, and «افتح البطاقة»
/// when it can be opened.
private struct SearchResultView: View {
    let entry: SearchEntry
    let canOpen: Bool
    let open: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var close

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let heading = entry.heading {
                        Text(heading)
                            .font(.headline)
                            .foregroundStyle(palette.textPrimary)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(entry.blocks.enumerated()), id: \.offset) { _, block in
                            Group {
                                if block.mushaf {
                                    Text(DhikrCardBody.quranText(block.text, size: 22)).font(ReadingFont.mushaf(22))
                                } else {
                                    Text(block.text).font(.title3)
                                }
                            }
                            .foregroundStyle(palette.textPrimary)
                            .textSelection(.enabled)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("search.card.text")
                    ForEach(Array(entry.details.enumerated()), id: \.offset) { _, detail in
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(palette.textSecondary)
                    }
                    if canOpen {
                        Button(action: open) {
                            Text("افتح البطاقة").pill(palette, prominent: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("search.open")
                    } else {
                        Text("تُفتح البطاقة في وردها بعد قراءة ما قبلها.")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(palette.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }
            .background(palette.background)
            .navigationTitle("\(entry.title) · \(ArabicFormat.number(entry.number))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إغلاق") { close() }.accessibilityIdentifier("search.card.back")
                }
            }
        }
    }
}
