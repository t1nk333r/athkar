import AthkarCore
import SwiftUI

/// One searchable card: its deck, its place there and its text, normalised once (spec/search/search.md).
struct SearchEntry: Identifiable, Equatable {
    let deck: DeckID
    let deckTitle: String
    let cardID: String
    /// 1-based, as the card's own number.
    let number: Int
    /// What the result and its sheet show: the card's title or prefix, then its text.
    let heading: String?
    let text: String
    let details: [String]
    let normalized: String

    var id: String { "\(deck.rawValue)/\(cardID)" }

    /// The searchable cards of the morning and evening adhkar, «أذكار النوم», «الصلاة على النبي ﷺ» and the ruqyah, in
    /// that order. «سور» is left out: it is a mushaf to read, not a list of adhkar.
    @MainActor
    static func index(_ app: AppModel) -> [SearchEntry] {
        [DeckID.morning, .evening, .sleep, .salawat, .ruqyah].flatMap { id -> [SearchEntry] in
            let deck = app.deck(id)
            return deck.cards.compactMap { card in entry(card, deck: id, title: deck.definition.title) }
                .sorted { $0.number < $1.number }
        }
    }

    private static func entry(_ card: DeckCard, deck: DeckID, title: String) -> SearchEntry? {
        let heading: String?
        let text: String
        let details: [String]
        switch card.content {
        case let .dhikr(item):
            guard !item.isReview else { return nil }
            heading = item.prefix
            text = item.text
            details = Array(item.visibleDetails)
        case let .reading(item):
            heading = item.title ?? item.prefix
            text = ([item.text].compactMap { $0 } + item.passages.map { "\($0.text) (\($0.citation))" } + item.steps)
                .joined(separator: "\n")
            details = item.note.map { [$0] } ?? []
        case let .ruqyah(segment):
            heading = "\(segment.surah) \(segment.range)"
            text = segment.ayahs.map(\.text).joined(separator: " ")
            details = []
        case .page:
            return nil
        }
        let all = [heading, text].compactMap { $0 }.joined(separator: " ")
        return SearchEntry(deck: deck, deckTitle: title, cardID: card.id, number: card.number, heading: heading,
                           text: text, details: details, normalized: ArabicSearch.normalize(all))
    }
}

/// «بحث في الأذكار»: a field over the bundled adhkar's text, its results in deck order, and a result's whole card,
/// which opens in its deck when the deck lets the reader move there.
struct SearchView: View {
    let app: AppModel
    /// Closes the sheet; the card it opened, if any, then shows.
    let dismiss: () -> Void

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
                                Text("\(entry.deckTitle) · \(ArabicFormat.number(entry.number))")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(palette.accentStrong)
                                Text(entry.heading.map { "\($0) \(entry.text)" } ?? entry.text)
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
                SearchResultView(entry: entry, canOpen: canOpen(entry)) {
                    open(entry)
                }
                .environment(\.palette, palette)
            }
        }
        .task { entries = SearchEntry.index(app) }
    }

    private func canOpen(_ entry: SearchEntry) -> Bool {
        let deck = app.deck(entry.deck)
        return deck.cards.firstIndex { $0.id == entry.cardID }.map { deck.canReach($0) } ?? false
    }

    private func open(_ entry: SearchEntry) {
        let deck = app.deck(entry.deck)
        guard let index = deck.cards.firstIndex(where: { $0.id == entry.cardID }), deck.canReach(index) else { return }
        shown = nil
        app.ensureCurrentDay()
        app.selection = entry.deck
        deck.show(index)
        dismiss()
    }
}

/// A result's whole card, read-only: the text, its source lines, and «افتح البطاقة» when the deck can move there.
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
                    Text(entry.text)
                        .font(.title3)
                        .foregroundStyle(palette.textPrimary)
                        .textSelection(.enabled)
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
            .navigationTitle("\(entry.deckTitle) · \(ArabicFormat.number(entry.number))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("رجوع") { close() }.accessibilityIdentifier("search.card.back")
                }
            }
        }
    }
}
