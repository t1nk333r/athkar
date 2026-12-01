import AthkarCore
import SwiftUI

/// One card: the PWAs' `.dhikr-card` (an adhkar item, a «سور» `.sura-page` or a reading deck's card) / `.surah-card`.
/// A filled `surface` card: a head row (the number as a round badge, the source as a chip), the text, and a footer
/// whose main button carries the count, with a round reset button beside it. The whole card is the tap target (a
/// button under the content, as `.card-tap-target` is); the reset button, the target picker and «المصدر والتفاصيل»
/// sit above it.
/// Text steps down through the PWA's fit steps until it fits the card, and scrolls only if none fits.
struct DeckCardView: View {
    let card: DeckCard
    let onTap: () -> Void
    let onReset: () -> Void
    let onTarget: @MainActor (Int) -> Void
    let onSource: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.readingMetrics) private var metrics
    @State private var isPressed = false

    /// A «سور» page: its range is the head's chip, so the main button carries no requirement.
    private var isPage: Bool {
        if case .page = card.content { return true }
        return false
    }

    private var shape: RoundedRectangle { Corner.box }

    /// VoiceOver reads the text and its details, then the source chip (``chipPriority``), then the footer, and the
    /// card's tap target last.
    private let footerPriority: Double = -0.75

    var body: some View {
        ZStack {
            // A review card has no tap target and no footer (`cardMarkup` for `item.review`); an uncounted reading card
            // has no tap target, and a footer with its phrase in place of a counter.
            if !card.isReview, !card.isUncounted {
                Button(action: onTap) {
                    Color.clear.contentShape(Rectangle())
                }
                .buttonStyle(PressTrackingStyle(isPressed: $isPressed))
                .disabled(card.isComplete)
                .accessibilityLabel(card.tapLabel)
                .accessibilityIdentifier("deck.card.tap")
                // Read after the text and the counter, as the PWAs' `.card-tap-target` comes last in the card.
                .accessibilitySortPriority(-1)
            }

            VStack(spacing: 0) {
                head
                    .padding(.bottom, 10)
                switch card.content {
                case let .dhikr(item) where card.isReview:
                    ReviewCardBody(item: item)
                case let .dhikr(item):
                    DhikrCardBody(item: item, onTap: onTap, onSource: onSource)
                case let .ruqyah(segment):
                    RuqyahCardBody(segment: segment, onTap: onTap)
                case let .page(page, _, basmala):
                    SuwarPageBody(page: page, basmala: basmala, onTap: onTap)
                case let .reading(content):
                    ReadingCardBody(content: content, onTap: onTap)
                }
                if !card.isReview {
                    footer
                }
            }
            .padding(EdgeInsets(top: 14, leading: 16, bottom: 16, trailing: 16))
            .environment(\.cardFill, fill)
        }
        .background(background)
        .overlay {
            shape.fill(palette.accent).opacity(isPressed ? 0.07 : 0).allowsHitTesting(false)
        }
        .clipShape(shape)
        .scaleEffect(isPressed ? 0.993 : 1)
        .animation(.easeOut(duration: 0.11), value: isPressed)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("deck.card.\(card.id)")
    }

    /// `surface`, or for `.dhikr-card.needs-review` a warning tint inside a dashed warning border.
    private var fill: Color {
        card.isReview ? palette.warningSoft.mixed(0.55, with: palette.surface) : palette.surface
    }

    private var background: some View {
        shape
            .fill(fill)
            .overlay {
                if card.isReview {
                    shape.strokeBorder(palette.warning.mixed(0.6, with: palette.border),
                                       style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                }
            }
    }

    // MARK: Head (`.card-top`)

    /// The number's badge and the source chip; a ruqyah segment's sura and range; a review item's badge.
    @ViewBuilder
    private var head: some View {
        switch card.content {
        case .dhikr where card.isReview:
            HStack(spacing: 8) {
                CardBadge(number: card.number)
                Text("بحاجة إلى مراجعة")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(palette.warning)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 28)
                    .background(palette.warningSoft, in: Capsule())
                    .accessibilityIdentifier("deck.card.review.badge")
                Spacer(minLength: 0)
            }
            .allowsHitTesting(false)
        case let .dhikr(item):
            CardHead(number: card.number, chip: item.cardSource.map { ($0.text, $0.accessibilityLabel) })
        case let .ruqyah(segment):
            RuqyahCardHead(segment: segment)
        case let .page(page, _, _):
            CardHead(number: card.number, chip: (page.range, page.range))
        case .reading:
            CardHead(number: card.number, chip: nil)
        }
    }

    // MARK: Footer (`.requirement-row`, `.card-foot`)

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let options = card.targetOptions {
                targetPicker(options)
            }
            HStack(spacing: 10) {
                if card.isUncounted {
                    uncountedStatus
                } else {
                    counterStatus
                    resetButton
                }
            }
        }
        .padding(.top, 14)
    }

    /// The status's phrase; empty for a numeric status.
    private var statusPhrase: String {
        if case let .text(copy) = card.status { return copy }
        return ""
    }

    /// An uncounted reading card's footer: «عند الحاجة» or «اقرأ ثم اسحب» in place of the counter, with no reset.
    private var uncountedStatus: some View {
        Text(statusPhrase)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(palette.textSecondary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(palette.surfaceRaised, in: Capsule())
            .accessibilityLabel(card.progressLabel)
            .accessibilityIdentifier("deck.card.counter")
            .accessibilitySortPriority(footerPriority)
            .allowsHitTesting(false)
    }

    /// «· مرة واحدة», «· ٣ مرات»: the count the main button carries after its status. A «سور» page's range is in the
    /// head instead.
    private var requirement: String? {
        isPage || card.requirement.isEmpty ? nil : card.requirement
    }

    /// The main button: the status in the accent (or, once complete, the completed colour), then the requirement; on
    /// a second line when one does not fit, and wrapping inside the button at the largest text sizes. Taps fall
    /// through to the card's tap target. VoiceOver hears the progress, then the requirement as its value.
    private var counterStatus: some View {
        let complete = card.isComplete
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                status(wraps: false)
                if let requirement {
                    // The right-to-left mark keeps the dot between the two phrases: without a strong character before
                    // it, the dot takes the text's base direction, left to right under an English system language,
                    // and lands after «مرة واحدة».
                    Text("\u{200F}· \(requirement)").font(.subheadline.weight(.medium)).lineLimit(1).fixedSize()
                }
            }
            VStack(spacing: 1) {
                status(wraps: true)
                if let requirement {
                    Text(requirement).font(.footnote.weight(.medium)).multilineTextAlignment(.center)
                }
            }
        }
        .foregroundStyle(complete ? palette.onCompleted : palette.onAccent)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 50)
        .background(Capsule().fill(complete ? palette.completed : palette.accent))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.progressLabel)
        .accessibilityValue(requirement ?? "")
        .accessibilityIdentifier("deck.card.counter")
        .accessibilitySortPriority(footerPriority)
        .allowsHitTesting(false)
    }

    /// The count («٠/٣») or the phrase («اضغط بعد القراءة»), with ✓ once complete: on one line beside the requirement,
    /// or, on its own line, wrapping when even that line is too narrow (from about AX2 up).
    private func status(wraps: Bool) -> some View {
        HStack(spacing: 5) {
            switch card.status {
            case .numeric:
                Text("\(ArabicFormat.number(card.count))/\(ArabicFormat.number(card.target))")
                    .environment(\.layoutDirection, .leftToRight)
            case let .text(copy):
                Text(copy)
            }
            if card.isComplete {
                Text("✓")
            }
        }
        .font(.body.weight(.bold))
        .multilineTextAlignment(.center)
        .lineLimit(wraps ? nil : 1)
        .fixedSize(horizontal: !wraps, vertical: true)
    }

    private var resetButton: some View {
        Button(action: onReset) {
            Image(systemName: "arrow.counterclockwise")
                .font(.body.weight(.semibold))
                .foregroundStyle(palette.textSecondary)
                .frame(width: 50, height: 50)
                .background(palette.surfaceRaised, in: Circle())
                .contrastEdge(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(card.count == 0)
        .opacity(card.count == 0 ? 0.36 : 1)
        .accessibilityLabel(card.resetLabel)
        .accessibilityIdentifier("deck.card.reset")
        .accessibilitySortPriority(footerPriority)
    }

    private func targetPicker(_ options: [Int]) -> some View {
        HStack(spacing: 7) {
            Text("الهدف")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.textSecondary)
                .accessibilityHidden(true)
            Menu {
                // A closure, not onTarget itself: converting a function value to Binding's @isolated(any)
                // setter crashes Xcode 26's Swift 6.3 compiler in IRGen.
                Picker(selection: Binding(get: { card.target }, set: { onTarget($0) })) {
                    ForEach(options, id: \.self) { option in
                        Text(ArabicFormat.number(option)).tag(option)
                    }
                } label: {
                    EmptyView()
                }
            } label: {
                HStack(spacing: 6) {
                    Text(ArabicFormat.number(card.target))
                    Image(systemName: "chevron.down").imageScale(.small)
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(palette.textPrimary)
                .padding(.horizontal, 12)
                .frame(minWidth: 72, minHeight: 44)
                .background(palette.surfaceRaised, in: Capsule())
                .contentShape(Capsule())
            }
            .accessibilityLabel(card.targetLabel)
            .accessibilityValue(ArabicFormat.number(card.target))
            .accessibilityIdentifier("deck.card.target")
            .accessibilitySortPriority(footerPriority)
        }
    }
}

/// Reports the tap target's pressed state to the card, which scales and tints as a whole (`:active`).
private struct PressTrackingStyle: ButtonStyle {
    @Binding var isPressed: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .onChange(of: configuration.isPressed) { _, pressed in isPressed = pressed }
    }
}

/// Tries each fit step in turn and shows the first whose height fits; the last resort scrolls (the PWAs'
/// `overflow-y: auto`). The fallback is the only scroll view on a card, so `deck.card.overflow` marks a card that
/// did not fit.
private struct FittedBody<Candidate: View>: View {
    let steps: Int
    let alignment: Alignment
    let onTap: () -> Void
    @ViewBuilder let candidate: (Int) -> Candidate

    var body: some View {
        ViewThatFits(in: .vertical) {
            ForEach(0..<steps, id: \.self) { step in
                candidate(step)
            }
            OverflowScroll(onTap: onTap) {
                candidate(steps - 1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
    }
}

/// The scrolling fallback. While part of the content is still below the visible area it shows a fade over the
/// bottom edge and «المزيد» (which scrolls to the end); both go once the end is in view. The scroll indicator
/// flashes when the card appears, so a scrollable card never looks complete when it is not.
private struct OverflowScroll<Content: View>: View {
    let onTap: () -> Void
    @ViewBuilder let content: Content

    @Environment(\.palette) private var palette
    @Environment(\.cardFill) private var fill
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var viewportHeight: CGFloat = 0
    @State private var contentBottom: CGFloat = 0

    /// More than a point of content lies below the visible area.
    private var hasMoreBelow: Bool { viewportHeight > 0 && contentBottom - viewportHeight > 1 }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    content
                    Color.clear.frame(height: 0).id(overflowSpace)
                }
                .contentShape(Rectangle())
                .onTapGesture(perform: onTap)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(overflowSpace)).maxY } action: {
                    contentBottom = $0
                }
            }
            .coordinateSpace(.named(overflowSpace))
            .accessibilityIdentifier("deck.card.overflow")
            .scrollIndicatorsFlash(onAppear: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewportHeight = $0 }
            .overlay(alignment: .bottom) {
                if hasMoreBelow {
                    more(proxy)
                        .transition(.opacity)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: hasMoreBelow)
        }
    }

    private func more(_ proxy: ScrollViewProxy) -> some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [fill.opacity(0), fill], startPoint: .top, endPoint: .bottom)
                .frame(height: 36)
                .allowsHitTesting(false)
            Button {
                if reduceMotion {
                    proxy.scrollTo(overflowSpace, anchor: .bottom)
                } else {
                    withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo(overflowSpace, anchor: .bottom) }
                }
            } label: {
                HStack(spacing: 4) {
                    Text("المزيد")
                    Image(systemName: "chevron.down").imageScale(.small)
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(palette.textSecondary)
                .padding(.horizontal, 12)
                .frame(minHeight: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 4)
            .background(fill)
            .accessibilityHint("يعرض بقية البطاقة")
            .accessibilityIdentifier("deck.card.more")
        }
    }
}

/// Coordinate space and scroll anchor of the overflow scroll view.
private let overflowSpace = "deck.card.overflow"

private extension EnvironmentValues {
    /// The card's background colour, which the overflow fade blends into.
    @Entry var cardFill: Color = .clear
}

private struct FridayPhaseKey: EnvironmentKey {
    static let defaultValue: @MainActor @Sendable (Date) -> FridayPhase? = { _ in nil }
}

extension EnvironmentValues {
    /// «ليلة الجمعة» or «يوم الجمعة» at an instant, on the prayer times (``AppModel/fridayPhase(at:)``): the salawat
    /// opening card's pill. None unless the home screen supplies it.
    var fridayPhase: @MainActor @Sendable (Date) -> FridayPhase? {
        get { self[FridayPhaseKey.self] }
        set { self[FridayPhaseKey.self] = newValue }
    }
}

// MARK: - Adhkar card body (`.card-content`)

extension DhikrCardBody {
    /// A Quran item's text (`quranTextMarkup`): the ayat, stored in the Uthmani references' encoding, converted for
    /// KFGQPC HAFS; each ﴿n﴾ number stays in Uthman Taha.
    static func quranText(_ text: String, size: CGFloat, markerColor: Color? = nil) -> AttributedString {
        var result = AttributedString()
        var rest = Substring(text)
        while let marker = rest.firstMatch(of: /﴿[٠-٩]+﴾/) {
            result += AttributedString(MushafEncoding.kfgqpc(String(rest[..<marker.range.lowerBound])))
            var number = AttributedString(String(marker.output))
            number.font = ReadingFont.quran(size)
            if let markerColor { number.foregroundColor = markerColor }
            result += number
            rest = rest[marker.range.upperBound...]
        }
        result += AttributedString(MushafEncoding.kfgqpc(String(rest)))
        return result
    }
}

struct DhikrCardBody: View {
    let item: AdhkarItemContent
    let onTap: () -> Void
    let onSource: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.readingMetrics) private var metrics

    var body: some View {
        let bodies = metrics.adhkarBodies(quran: item.isQuran)
        FittedBody(steps: bodies.count, alignment: .top, onTap: onTap) { step in
            content(bodies[step], step: step)
        }
    }

    private func content(_ size: ReadingMetrics.AdhkarBody, step: Int) -> some View {
        let well = item.wellDetails
        return VStack(alignment: .leading, spacing: 0) {
            if let prefix = item.prefix {
                Text(item.isMushafText ? MushafEncoding.kfgqpc(prefix) : prefix)
                    .font(item.isMushafText ? ReadingFont.mushaf(metrics.quranPrefix)
                          : item.isQuran ? ReadingFont.quran(metrics.quranPrefix)
                          : .system(size: metrics.quranPrefix, weight: .bold))
                    .cssLineHeight(1.7, size: metrics.quranPrefix,
                                   face: item.isMushafText ? .mushaf : item.isQuran ? .quran : .system)
                    .foregroundStyle(palette.textPrimary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 13.6)
                    .allowsHitTesting(false)
            }
            Group {
                if item.isMushafText { Text(Self.quranText(item.text, size: size.text)) } else { Text(item.text) }
            }
                .font(item.isMushafText ? ReadingFont.mushaf(size.text)
                      : item.isQuran ? ReadingFont.quran(size.text) : ReadingFont.dhikr(size.text))
                .cssLineHeight(size.textLineHeight, size: size.text,
                               face: item.isMushafText ? .mushaf : item.isQuran ? .quran : .system)
                .foregroundStyle(palette.textPrimary)
                // Ayat are centred under their basmala, as in a mushaf; other adhkar start at the leading edge.
                .multilineTextAlignment(item.isQuran ? .center : .leading)
                .frame(maxWidth: .infinity, alignment: item.isQuran ? .center : .leading)
                .fixedSize(horizontal: false, vertical: true)
                .allowsHitTesting(false)
                .accessibilityIdentifier("deck.card.text.fit-\(step)")
            if !well.isEmpty || item.hasExtendedDetails {
                VStack(alignment: .leading, spacing: size.detailsGap) {
                    if !well.isEmpty {
                        virtueWell(well, size: size)
                    }
                    if item.hasExtendedDetails {
                        Button(action: onSource) {
                            Text("المصدر والتفاصيل")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(palette.textSecondary)
                                .underline()
                                .padding(.vertical, 5)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("deck.card.source")
                    }
                }
                .padding(.top, size.detailsTop)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The remaining visible details (a virtue, a hadith, an instruction) in an unlabelled `surfaceRaised` well, which
    /// claims nothing about them; it tightens with the fit steps.
    private func virtueWell(_ details: [String], size: ReadingMetrics.AdhkarBody) -> some View {
        VStack(alignment: .leading, spacing: size.detailsGap * 0.5) {
            ForEach(Array(details.enumerated()), id: \.offset) { _, detail in
                Text(detail)
                    .font(ReadingFont.detail(size.detail))
                    .cssLineHeight(size.detailLineHeight, size: size.detail, face: .system)
                    .foregroundStyle(palette.reference)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("deck.card.detail")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, min(10, 4 + size.detailsGap * 0.55))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surfaceRaised, in: Corner.inner(gap: 4))
        .allowsHitTesting(false)
    }
}

/// A review item (`.dhikr-card.needs-review`) under its head (the number and «بحاجة إلى مراجعة»): `reviewTitle` set as
/// the text and `reviewCopy` in the warning colour. It is never fitted, so it scrolls when it must.
private struct ReviewCardBody: View {
    let item: AdhkarItemContent

    @Environment(\.palette) private var palette
    @Environment(\.readingMetrics) private var metrics

    var body: some View {
        FittedBody(steps: 1, alignment: .top, onTap: {}) { _ in
            content
        }
    }

    private var content: some View {
        let copySize = 16 * metrics.typeScale
        return VStack(alignment: .leading, spacing: 0) {
            Text(item.reviewTitle ?? item.text)
                .font(ReadingFont.dhikr(metrics.dhikrText))
                .cssLineHeight(metrics.dhikrLineHeight, size: metrics.dhikrText, face: .system)
                .foregroundStyle(palette.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("deck.card.review.title")
            if let copy = item.reviewCopy {
                Text(copy)
                    .font(.system(size: copySize, weight: .bold))
                    .cssLineHeight(1.8, size: copySize, face: .system)
                    .foregroundStyle(palette.warning)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("deck.card.review.copy")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .allowsHitTesting(false)
    }
}

/// `.card-index`: the item's number, as the quick index lists it; hidden from VoiceOver, which hears it in the labels.
struct CardNumber: View {
    let number: Int
    @Environment(\.palette) private var palette

    var body: some View {
        Text(ArabicFormat.number(number))
            .font(.footnote)
            .foregroundStyle(palette.textSecondary)
            .padding(.bottom, 10)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

/// The card's number in a round `surfaceRaised` badge (a capsule once it needs more width); hidden from VoiceOver,
/// which hears it in the labels.
private struct CardBadge: View {
    let number: Int
    @Environment(\.palette) private var palette

    var body: some View {
        Text(ArabicFormat.number(number))
            .font(.footnote.weight(.bold))
            .foregroundStyle(palette.textPrimary)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 6)
            .frame(minWidth: 28, minHeight: 28)
            .background(palette.surfaceRaised, in: Capsule())
            .accessibilityHidden(true)
    }
}

/// Where VoiceOver reads a card's source chip: after the text (priority 0), before the footer and the tap target.
private let chipPriority: Double = -0.5

/// `.card-top`: the number's badge at the start and the source chip («البقرة · ٢٥٥», a page's range) at the end.
private struct CardHead: View {
    let number: Int
    /// The chip's text and spoken label.
    let chip: (text: String, label: String)?
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 8) {
            CardBadge(number: number)
            Spacer(minLength: 0)
            if let chip {
                CardChip(text: chip.text)
                    .accessibilityLabel(chip.label)
                    .accessibilityIdentifier("deck.card.chip")
                    // «رواه مسلم» belongs to the text it follows: read after the text and its details, before the
                    // footer (``DeckCardView``'s `footerPriority`).
                    .accessibilitySortPriority(chipPriority)
            }
        }
        .allowsHitTesting(false)
    }
}

/// A small `surfaceRaised` capsule in the secondary text colour: the card's source, or a segment's range.
private struct CardChip: View {
    let text: String
    @Environment(\.palette) private var palette

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(palette.textSecondary)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .frame(minHeight: 28)
            .background(palette.surfaceRaised, in: Capsule())
            .contrastEdge(Capsule())
    }
}

// MARK: - Ruqyah card (`.card-head`, `.card-body`)

/// A segment's head: its sura as the heading at the start, its range as the chip at the end.
private struct RuqyahCardHead: View {
    let segment: RuqyahSegmentContent
    @Environment(\.palette) private var palette
    @Environment(\.readingMetrics) private var metrics

    var body: some View {
        HStack(spacing: 10) {
            Text(segment.surah)
                .font(.system(size: metrics.ruqyahSurah, weight: .bold))
                .foregroundStyle(palette.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            CardChip(text: segment.range)
        }
        .allowsHitTesting(false)
    }
}

private struct RuqyahCardBody: View {
    let segment: RuqyahSegmentContent
    let onTap: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.readingMetrics) private var metrics

    /// Printed as in the ruqyah PWA (`segmentMarkup`), which does not take it from the pack.
    private static let basmala = "بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ"

    var body: some View {
        let steps = ReadingMetrics.ruqyahSteps
        FittedBody(steps: steps.count, alignment: .center, onTap: onTap) { index in
            content(steps[index], step: index)
        }
    }

    private func content(_ step: ReadingMetrics.RuqyahStep, step index: Int) -> some View {
        let size = metrics.ruqyahText * step.scale
        let lineHeight = step.compact ? max(1.3, metrics.ruqyahLineHeight - step.lead)
            : metrics.ruqyahLineHeight - step.lead
        return VStack(spacing: 0) {
            if segment.basmala {
                let basmalaSize = size * 0.92
                Text(MushafEncoding.kfgqpc(Self.basmala))
                    .font(ReadingFont.mushaf(basmalaSize))
                    .cssLineHeight(lineHeight, size: basmalaSize, face: .mushaf)
                    .foregroundStyle(palette.textPrimary)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, index == 0 ? 11.2 : step.compact ? 3.2 : 8)
            }
            Text(ayat(size: size))
                .font(ReadingFont.mushaf(size))
                .cssLineHeight(lineHeight, size: size, face: .mushaf)
                .foregroundStyle(palette.textPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("deck.card.text.fit-\(index)")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, step.compact ? 6.4 : 13.6)
        .allowsHitTesting(false)
    }

    /// Each ayah followed by its number in ornate parentheses at 0.78em in the muted text colour.
    private func ayat(size: CGFloat) -> AttributedString {
        var result = AttributedString()
        for (offset, ayah) in segment.ayahs.enumerated() {
            if offset > 0 { result += AttributedString(" ") }
            // Set in KFGQPC HAFS, which reads the King Fahd Complex's encoding of the text.
            result += AttributedString(MushafEncoding.kfgqpc(ayah.text) + " ")
            var marker = AttributedString("﴿\(ArabicFormat.number(ayah.number))﴾")
            marker.font = ReadingFont.quran(size * 0.78)
            marker.foregroundColor = palette.textSecondary
            result += marker
        }
        return result
    }
}

// MARK: - «سور» page (`.sura-page`)

/// A «سور» page as `suraPageMarkup` sets it: the basmala above a sura's first page, then the ayat, each followed by its
/// ﴿number﴾ in the muted text colour, centred and stepped down through `fitSuraPage` until the page fits.
private struct SuwarPageBody: View {
    let page: SuwarPageContent
    let basmala: String?
    let onTap: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.readingMetrics) private var metrics

    var body: some View {
        let steps = ReadingMetrics.suraPageSteps
        FittedBody(steps: steps.count, alignment: .center, onTap: onTap) { index in
            content(steps[index], step: index)
        }
    }

    private func content(_ step: ReadingMetrics.SuraPageStep, step index: Int) -> some View {
        let size = metrics.quranText * step.scale
        let prefixSize = metrics.quranPrefix * step.scale
        return VStack(spacing: 0) {
            if let basmala {
                Text(MushafEncoding.kfgqpc(basmala))
                    .font(ReadingFont.mushaf(prefixSize))
                    .cssLineHeight(1.7, size: prefixSize, face: .mushaf)
                    .foregroundStyle(palette.textPrimary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 5.6)
            }
            Text(ayat(size: size))
                .font(ReadingFont.mushaf(size))
                .cssLineHeight(max(1.6, metrics.quranLineHeight * step.lead), size: size, face: .mushaf)
                .foregroundStyle(palette.textPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("deck.card.text.fit-\(index)")
        }
        .frame(maxWidth: .infinity)
        .allowsHitTesting(false)
    }

    /// `quranTextMarkup` of `${ayah.text} ﴿n﴾` joined by spaces: the text in the KFGQPC encoding, each number in Uthman
    /// Taha (`.ayah-number`) in the muted text colour.
    private func ayat(size: CGFloat) -> AttributedString {
        var result = AttributedString()
        for (offset, ayah) in page.ayahs.enumerated() {
            if offset > 0 { result += AttributedString(" ") }
            result += AttributedString(MushafEncoding.kfgqpc(ayah.text) + " ")
            var marker = AttributedString("﴿\(ArabicFormat.number(ayah.number))﴾")
            marker.font = ReadingFont.quran(size)
            marker.foregroundColor = palette.textSecondary
            result += marker
        }
        return result
    }
}

// MARK: - Reading card (§12)

/// A card of «أذكار النوم» or «الصلاة على النبي ﷺ», in the order spec/sessions/deck-definition.md §12 gives and each
/// only when the item has it: the Friday pill (salawat's opening card), the title as the heading, the prefix in the
/// detail style, each Quran passage in the mushaf face as a «سور» page sets ayahs (under the basmala when it opens a
/// sura) with its citation below, the text in the dhikr style, the numbered steps, then the note in the detail style.
/// It steps down through the «سور» page steps (`fitSuraPage`), every text by the same scale, and scrolls inside the
/// card once the smallest step does not fit (al-Mulk), where a vertical drag scrolls and a tap still counts.
private struct ReadingCardBody: View {
    let content: ReadingCardContent
    let onTap: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.readingMetrics) private var metrics

    var body: some View {
        let steps = ReadingMetrics.suraPageSteps
        FittedBody(steps: steps.count, alignment: .top, onTap: onTap) { index in
            layout(steps[index], step: index)
        }
    }

    private func layout(_ step: ReadingMetrics.SuraPageStep, step index: Int) -> some View {
        let dhikr = metrics.dhikrText * step.scale
        let dhikrLineHeight = max(1.5, metrics.dhikrLineHeight * step.lead)
        let detail = metrics.detailText * step.scale
        let detailLineHeight = max(1.4, metrics.detailLineHeight * step.lead)
        return VStack(alignment: .leading, spacing: 12 * step.scale) {
            if content.showsFridayPill {
                FridayPill()
            }
            if let title = content.title {
                Text(title)
                    .font(.system(size: 15 * metrics.typeScale * step.scale, weight: .bold))
                    .foregroundStyle(palette.accentStrong)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("deck.card.title")
            }
            if let prefix = content.prefix {
                detailText(prefix, size: detail, lineHeight: detailLineHeight)
            }
            ForEach(Array(content.passages.enumerated()), id: \.offset) { _, passage in
                passageView(passage, step: step)
            }
            if let text = content.text {
                dhikrText(text, size: dhikr, lineHeight: dhikrLineHeight)
                    .accessibilityIdentifier("deck.card.text.fit-\(index)")
            }
            if !content.steps.isEmpty {
                VStack(alignment: .leading, spacing: 8 * step.scale) {
                    ForEach(Array(content.steps.enumerated()), id: \.offset) { number, line in
                        dhikrText("\(ArabicFormat.number(number + 1)). \(line)", size: dhikr, lineHeight: dhikrLineHeight)
                    }
                }
            }
            if let note = content.note {
                detailText(note, size: detail, lineHeight: detailLineHeight)
                    .accessibilityIdentifier("deck.card.note")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .allowsHitTesting(false)
    }

    /// `quranTextMarkup` under the basmala, centred, with the citation below in the reference colour.
    private func passageView(_ passage: ReadingCardContent.Passage, step: ReadingMetrics.SuraPageStep) -> some View {
        let size = metrics.quranText * step.scale
        let prefixSize = metrics.quranPrefix * step.scale
        return VStack(spacing: 4 * step.scale) {
            if let basmala = passage.basmala {
                Text(MushafEncoding.kfgqpc(basmala))
                    .font(ReadingFont.mushaf(prefixSize))
                    .cssLineHeight(1.7, size: prefixSize, face: .mushaf)
                    .foregroundStyle(palette.textPrimary)
                    .multilineTextAlignment(.center)
            }
            Text(DhikrCardBody.quranText(passage.text, size: size, markerColor: palette.textSecondary))
                .font(ReadingFont.mushaf(size))
                .cssLineHeight(max(1.6, metrics.quranLineHeight * step.lead), size: size, face: .mushaf)
                .foregroundStyle(palette.textPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("deck.card.quran")
            Text(passage.citation)
                .font(ReadingFont.detail(metrics.detailText * step.scale))
                .foregroundStyle(palette.reference)
        }
        .frame(maxWidth: .infinity)
    }

    private func dhikrText(_ text: String, size: CGFloat, lineHeight: CGFloat) -> some View {
        Text(text)
            .font(ReadingFont.dhikr(size))
            .cssLineHeight(lineHeight, size: size, face: .system)
            .foregroundStyle(palette.textPrimary)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func detailText(_ text: String, size: CGFloat, lineHeight: CGFloat) -> some View {
        Text(text)
            .font(ReadingFont.detail(size))
            .cssLineHeight(lineHeight, size: size, face: .system)
            .foregroundStyle(palette.reference)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// «ليلة الجمعة» or «يوم الجمعة» from Thursday's Maghrib to Friday's Maghrib (spec/night/night.md), checked against the
/// clock every minute; nothing outside that window.
private struct FridayPill: View {
    @Environment(\.palette) private var palette
    @Environment(\.fridayPhase) private var fridayPhase

    var body: some View {
        TimelineView(.everyMinute) { context in
            if let phase = fridayPhase(context.date) {
                Text(phase.title)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(palette.accentStrong)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 3)
                    .background(palette.accentSoft, in: Capsule())
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("deck.card.friday")
            }
        }
    }
}
