import SwiftUI

/// The one corner radius the rounded boxes share: cards, the counter, filled buttons, fields and panels. Rows inside a
/// card sit between ``Rule``s. A box drawn inside another with a small gap takes the gap off, so the two curves stay
/// parallel. Round icon buttons stay circles.
enum Corner {
    static let radius: CGFloat = 14

    static var box: RoundedRectangle { inner(gap: 0) }

    /// A box drawn `gap` points inside a ``box``.
    static func inner(gap: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: max(radius - gap, 0), style: .continuous)
    }
}

/// The line that separates rows inside a card, and the parts of a screen that are not in one.
struct Rule: View {
    @Environment(\.palette) private var palette

    var body: some View {
        Rectangle().fill(palette.border).frame(height: 1).accessibilityHidden(true)
    }
}

/// `.progress-track`: a 2 pt line, `value` of `total` filled in `tint` from the leading edge.
struct ProgressLine: View {
    var value: Double
    var total: Double
    var tint: Color
    @Environment(\.palette) private var palette

    var body: some View {
        GeometryReader { proxy in
            Rectangle()
                .fill(tint)
                .frame(width: proxy.size.width * min(max(value / max(total, 1), 0), 1))
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.border)
        }
        .frame(height: 2)
    }
}

/// `.progress-track` above a deck: a 4 pt rounded bar on a `border` track, `value` of `total` filled in `tint` from the
/// leading edge.
struct ProgressBar: View {
    var value: Double
    var total: Double
    var tint: Color
    @Environment(\.palette) private var palette

    var body: some View {
        GeometryReader { proxy in
            Capsule()
                .fill(tint)
                .frame(width: proxy.size.width * min(max(value / max(total, 1), 0), 1))
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.border, in: Capsule())
        }
        .frame(height: 4)
    }
}

/// A section's title centred between two hairlines in `divider`, as «تنبيهات رمضان» or «الصيام» sit over their cards.
struct SectionTitle: View {
    let title: String

    @Environment(\.palette) private var palette

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        HStack(spacing: 10) {
            hairline
            Text(title)
                .font(.footnote.weight(.bold))
                .foregroundStyle(palette.textSecondary)
                .lineLimit(1)
                .fixedSize()
            hairline
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var hairline: some View {
        Rectangle().fill(palette.divider).frame(height: 1).frame(maxWidth: .infinity).accessibilityHidden(true)
    }
}
