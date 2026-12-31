import AthkarCore
import SwiftUI

/// The أذكار screen's three tabs: الصباح, المساء and أخرى.
enum HomeTab: String, CaseIterable, Identifiable, Sendable {
    case morning, evening, other

    var id: String { rawValue }
}

/// The sections of the أخرى tab, in list order: what is read and counted.
/// أوقات الصلاة, القبلة, «التقويم» and «رمضان» are not here: they have their tabs or are in المزيد.
enum OtherSection: String, CaseIterable, Identifiable, Sendable {
    case ruqyah, suwar, salawat, sleep, tasbih, afterPrayer, waking
    /// The reference groups, named as their decks (``DeckID/references``).
    case prayer, travel, daily, hardship, people, remembrance, quran, duas, healing

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ruqyah: "رقية القرين"
        case .suwar: "سور"
        case .salawat: "الصلاة على النبي ﷺ"
        case .tasbih: "مسبحة"
        case .sleep: "أذكار النوم"
        case .afterPrayer: "أذكار بعد الصلاة"
        case .waking: "أذكار الاستيقاظ"
        case .prayer: "أذكار الصلاة"
        case .travel: "السفر والحج"
        case .daily: "أذكار اليوم"
        case .hardship: "الكرب والمرض والمصيبة"
        case .people: "الأهل والناس"
        case .remembrance: "الاستغفار والتسبيح"
        case .quran: "أدعية القرآن"
        case .duas: "جوامع الدعاء"
        case .healing: "الرقية الشرعية"
        }
    }

    var systemImage: String {
        switch self {
        case .ruqyah: "shield"
        case .suwar: "book"
        case .salawat: "sparkle"
        case .tasbih: "circle.circle"
        case .sleep: "moon"
        case .afterPrayer: "hands.sparkles"
        case .waking: "sunrise"
        case .prayer: "figure.mind.and.body"
        case .travel: "airplane"
        case .daily: "house"
        case .hardship: "heart"
        case .people: "person.2"
        case .remembrance: "sparkles"
        case .quran: "text.book.closed"
        case .duas: "text.quote"
        case .healing: "leaf"
        }
    }

    /// The deck the section opens, if it is a deck.
    var deck: DeckID? {
        switch self {
        case .ruqyah: .ruqyah
        case .suwar: .suwar
        case .sleep: .sleep
        case .salawat: .salawat
        case .afterPrayer: .afterPrayer
        case .waking: .waking
        case .prayer, .travel, .daily, .hardship, .people, .remembrance, .quran, .duas, .healing: DeckID(rawValue: rawValue)
        case .tasbih: nil
        }
    }

    /// Whether its row shows today's progress as a line: the ruqyah's repetitions, the suwar read and the prayers whose
    /// adhkar are complete.
    var showsProgress: Bool { self == .ruqyah || self == .suwar || self == .afterPrayer }
}

/// How the أخرى list lays out its sections: one to a row, or two to a row.
enum OtherLayout: String, CaseIterable, Identifiable, Sendable {
    case list, grid

    var id: String { rawValue }

    var title: String {
        switch self {
        case .list: "قائمة"
        case .grid: "شبكة"
        }
    }

    var systemImage: String {
        switch self {
        case .list: "list.bullet"
        case .grid: "square.grid.2x2"
        }
    }
}

/// The أخرى tab: what is read and counted, each section with its symbol, its title and its progress today or what it
/// shows next, and a progress line where it has a count. The list puts one section on a row; the grid puts two on a
/// row, with «مسبحة» across the last one and today's total in large figures.
struct OtherSectionsView: View {
    let app: AppModel

    @Environment(\.palette) private var palette
    @State private var transfer: TransferImportModel?
    @ScaledMetric(relativeTo: .body) private var symbolSize: CGFloat = 34

    var body: some View {
        // Redrawn every minute, so the salawat row's Friday window follows the clock. Scrolls only when the rows do
        // not fit (large text): a scroll view holds back quick taps on its rows.
        TimelineView(.everyMinute) { _ in
            ViewThatFits(in: .vertical) {
                list
                ScrollView { list }
            }
        }
        .sheet(item: $transfer) { model in
            TransferImportView(model: model)
                .adhanBar(app.adhan)
                .environment(\.palette, palette)
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch app.otherLayout {
            case .list: rows(OtherSection.allCases)
            case .grid: grid(OtherSection.allCases)
            }
            if app.offersWebImport {
                importOffer.padding(.top, 20)
            }
        }
        .padding(.top, 12)
        .padding(.horizontal, 4)
    }

    /// The sections on one card, with a rule between rows.
    private func rows(_ sections: [OtherSection]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(sections.enumerated()), id: \.element) { index, section in
                row(section)
                if index < sections.count - 1 { Rule() }
            }
        }
        .padding(.horizontal, 12)
        .background(Corner.box.fill(palette.surface))
    }

    /// Two sections to a row, in list order from the leading edge, each on its own card; «مسبحة» takes a row of its
    /// own.
    private func grid(_ sections: [OtherSection]) -> some View {
        let paired = sections.filter { $0 != .tasbih }
        let pairs = stride(from: 0, to: paired.count, by: 2).map { Array(paired[$0..<min($0 + 2, paired.count)]) }
        return VStack(spacing: 8) {
            ForEach(Array(pairs.enumerated()), id: \.offset) { _, pair in
                HStack(spacing: 8) {
                    tile(pair[0])
                    // A section left alone on the last row fills it.
                    if pair.count > 1 { tile(pair[1]) }
                }
                // Both tiles take the taller tile's height.
                .fixedSize(horizontal: false, vertical: true)
            }
            if sections.contains(.tasbih) {
                tasbihTile
            }
        }
    }

    /// The first-launch offer (spec/routes.md "First launch"): on a fresh install with no user data, below the
    /// sections, until it is used or closed. Nothing waits on it.
    private var importOffer: some View {
        HStack(alignment: .top, spacing: 8) {
            Button {
                transfer = app.makeTransferImport()
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text("استيراد من تطبيق الويب")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(palette.textPrimary)
                    Text("إن كنت تستخدم «أذكار المسلم» على الويب، انقل تقدّمك إلى هذا الجهاز.")
                        .font(.caption)
                        .foregroundStyle(palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("other.importOffer")
            Button {
                app.closeImportOffer()
            } label: {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(palette.textSecondary)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("إخفاء")
            .accessibilityIdentifier("other.importOffer.close")
        }
        .padding(.top, 12)
        .overlay(alignment: .top) { Rule() }
    }

    private func row(_ section: OtherSection) -> some View {
        let shown = shown(section)
        return sectionButton(section, shown) {
            HStack(spacing: 12) {
                symbol(section, size: symbolSize * 0.85)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        title(section, shown, lines: 1)
                        Spacer(minLength: 8)
                        if section == .tasbih {
                            // «اليوم: N», as spec/sessions/tasbih.md has it, with N in large figures.
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text("اليوم:")
                                    .font(.footnote)
                                    .foregroundStyle(palette.textSecondary)
                                    .lineLimit(1)
                                total
                            }
                        } else {
                            subtitle(shown, lines: 1)
                        }
                    }
                    progress(shown)
                }
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(Rectangle())
        }
    }

    private func tile(_ section: OtherSection) -> some View {
        let shown = shown(section)
        return sectionButton(section, shown) {
            VStack(alignment: .leading, spacing: 10) {
                symbol(section, size: symbolSize)
                VStack(alignment: .leading, spacing: 3) {
                    title(section, shown, lines: 2)
                    subtitle(shown, lines: 2)
                }
                Spacer(minLength: 0)
                progress(shown)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Corner.box.fill(palette.surface))
            .contentShape(Corner.box)
        }
    }

    /// «مسبحة» across the grid: today's total in large figures.
    private var tasbihTile: some View {
        let shown = shown(.tasbih)
        return sectionButton(.tasbih, shown) {
            HStack(spacing: 12) {
                symbol(.tasbih, size: symbolSize)
                VStack(alignment: .leading, spacing: 3) {
                    title(.tasbih, shown, lines: 1)
                    Text("مجموع اليوم")
                        .font(.footnote)
                        .foregroundStyle(palette.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 8)
                total
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Corner.box.fill(palette.surface))
            .contentShape(Corner.box)
        }
    }

    /// The section's symbol in a small rounded `accentSoft` square.
    private func symbol(_ section: OtherSection, size: CGFloat) -> some View {
        Image(systemName: section.systemImage)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(palette.accentStrong)
            .frame(width: size, height: size)
            .background(Corner.inner(gap: 4).fill(palette.accentSoft))
            .accessibilityHidden(true)
    }

    private func title(_ section: OtherSection, _ shown: Shown, lines: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(section.title)
                .font(.body.weight(.semibold))
                .foregroundStyle(palette.textPrimary)
                .lineLimit(lines)
                .minimumScaleFactor(0.75)
            if shown.complete {
                Text("✓").font(.body).foregroundStyle(palette.completed)
            }
        }
    }

    private func subtitle(_ shown: Shown, lines: Int) -> some View {
        Text(shown.subtitle)
            .font(.footnote)
            .foregroundStyle(shown.complete ? palette.completed : palette.textSecondary)
            .lineLimit(lines)
            .minimumScaleFactor(0.8)
    }

    /// Today's «مسبحة» total.
    private var total: some View {
        Text(ArabicFormat.number(app.tasbih.dayTotal))
            .font(.title2.weight(.bold).monospacedDigit())
            .foregroundStyle(palette.textPrimary)
            .lineLimit(1)
    }

    /// The thin progress line of a section with a count, in `accentStrong` until it is complete.
    @ViewBuilder
    private func progress(_ shown: Shown) -> some View {
        if let progress = shown.progress {
            ProgressLine(value: Double(progress.value), total: Double(progress.total),
                         tint: shown.complete ? palette.completed : palette.accentStrong)
                .accessibilityHidden(true)
        }
    }

    /// What a row or tile shows of its section today.
    private struct Shown {
        let complete: Bool
        let subtitle: String
        let progress: (value: Int, total: Int)?
    }

    private func shown(_ section: OtherSection) -> Shown {
        let deck = section.deck.map(app.deck)
        let summary = deck?.listSummary
        return Shown(complete: deck?.isDayComplete == true, subtitle: subtitle(section, summary: summary),
                     progress: section.showsProgress ? summary.map { (value: $0.value, total: $0.total) } : nil)
    }

    /// A row or tile that opens its section, spoken the same in either layout.
    private func sectionButton<Label: View>(_ section: OtherSection, _ shown: Shown,
                                            @ViewBuilder label: () -> Label) -> some View {
        Button {
            app.ensureCurrentDay()
            app.otherSection = section
        } label: {
            label()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(section.title + (shown.complete ? "، مكتملة اليوم" : ""))
        .accessibilityValue(shown.subtitle)
        .accessibilityIdentifier("other.\(section.rawValue)")
    }

    /// «ليلة الجمعة» or «يوم الجمعة» for the salawat deck in the Friday window, otherwise the deck's line (its idle
    /// line until today has a count, then its summary), or today's «مسبحة» total.
    private func subtitle(_ section: OtherSection, summary: DeckSummary?) -> String {
        if section == .salawat, let phase = app.fridayPhase() { return phase.title }
        if let summary { return summary.copy }
        return app.tasbih.totalText
    }
}
