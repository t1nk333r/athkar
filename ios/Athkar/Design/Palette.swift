import SwiftUI

/// The app's colours, one set per colour scheme: navy surfaces with a red accent (plans/reference-app-adoption.md,
/// slice B). Screens sit on `background`; their sections are filled `surface` cards (``SwiftUI/View/card(_:)``); rules
/// (`border`) separate rows inside a card, and `divider` draws the hairlines beside a ``SectionTitle``. `accent` fills
/// the selected tab, the counter and a screen's main button, and tints symbols; text in the accent's colour takes
/// `accentStrong`, which stays readable on a card; so does a red mark (a line, a ring, a small symbol) drawn on a card
/// or on `surfaceRaised`, where the dark `accent` is too faint. `surfaceRaised` is a well set into a card (the qibla
/// dial, the undo bar, a field). Every text colour reads at 4.5:1 or more on `background`, `surface` and
/// `surfaceRaised`, `onAccent` on `accent` and `onCompleted` on `completed`. A switch that is on is tinted
/// `accentStrong`. The PWA has the same colours (`index.html`, `:root`), except the calendar's marks, which only the
/// app draws.
struct Palette: Sendable {
    /// The scheme these colours are for. A sheet takes the palette from the screen that opened it, and the sheet's
    /// own `colorScheme` can lag behind a theme changed while it is open, so an asset that has light and dark
    /// versions picks by this.
    var colorScheme: ColorScheme
    var background: Color
    var surface: Color
    var surfaceRaised: Color
    var textPrimary: Color
    var textSecondary: Color
    var reference: Color
    var accent: Color
    var accentStrong: Color
    var accentSoft: Color
    /// Text and symbols on an `accent` fill.
    var onAccent: Color
    /// Text and symbols on a `completed` fill: white reads too faintly on the dark theme's mint.
    var onCompleted: Color
    var border: Color
    var divider: Color
    var completed: Color
    var completedSoft: Color
    var warning: Color
    var warningSoft: Color
    /// The calendar's marks for a day's morning adhkar, evening adhkar and ruqyah: three hues told apart in its legend,
    /// each at 3:1 or more on `surface`, `surfaceRaised` and `accentSoft`.
    var markMorning: Color
    var markEvening: Color
    var markRuqyah: Color

    static func resolve(_ scheme: ColorScheme) -> Palette {
        scheme == .dark ? dark : light
    }

    private static let light = Palette(
        colorScheme: .light,
        background: Color(hex: 0xeef1f6), surface: Color(hex: 0xffffff), surfaceRaised: Color(hex: 0xf7f8fb),
        textPrimary: Color(hex: 0x1d2538), textSecondary: Color(hex: 0x556072), reference: Color(hex: 0x3b4558),
        accent: Color(hex: 0xc8333e), accentStrong: Color(hex: 0xa8242f), accentSoft: Color(hex: 0xf8dfe1),
        onAccent: Color(hex: 0xffffff), onCompleted: Color(hex: 0xffffff), border: Color(hex: 0xd6dce6),
        divider: Color(hex: 0xa5b1c1), completed: Color(hex: 0x2e6a4e), completedSoft: Color(hex: 0xe0eee6),
        warning: Color(hex: 0x87602a), warningSoft: Color(hex: 0xf3e8d2),
        markMorning: Color(hex: 0x2e7d50), markEvening: Color(hex: 0x2f5fd0), markRuqyah: Color(hex: 0xa46f00))

    private static let dark = Palette(
        colorScheme: .dark,
        background: Color(hex: 0x1d2538), surface: Color(hex: 0x394a66), surfaceRaised: Color(hex: 0x2b3850),
        textPrimary: Color(hex: 0xffffff), textSecondary: Color(hex: 0xc3cbd6), reference: Color(hex: 0xd5dbe4),
        accent: Color(hex: 0xd63843), accentStrong: Color(hex: 0xffa3a8), accentSoft: Color(hex: 0x4a2a36),
        onAccent: Color(hex: 0xffffff), onCompleted: Color(hex: 0x1d2538), border: Color(hex: 0x56688a),
        divider: Color(hex: 0xa5b1c1), completed: Color(hex: 0x8fd6a8), completedSoft: Color(hex: 0x22403a),
        warning: Color(hex: 0xf0c46c), warningSoft: Color(hex: 0x403a2c),
        markMorning: Color(hex: 0x8fd6a8), markEvening: Color(hex: 0x9fb7ff), markRuqyah: Color(hex: 0xf0c46c))
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xff) / 255, green: Double(hex >> 8 & 0xff) / 255,
                  blue: Double(hex & 0xff) / 255)
    }

    /// CSS `color-mix(in srgb, self fraction, other)`.
    func mixed(_ fraction: Double, with other: Color) -> Color {
        let resolvedSelf = UIColor(self)
        let resolvedOther = UIColor(other)
        var (r1, g1, b1, a1): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        var (r2, g2, b2, a2): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        resolvedSelf.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        resolvedOther.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let p = CGFloat(fraction)
        return Color(.sRGB, red: r1 * p + r2 * (1 - p), green: g1 * p + g2 * (1 - p), blue: b1 * p + b2 * (1 - p),
                     opacity: a1 * p + a2 * (1 - p))
    }
}

extension EnvironmentValues {
    @Entry var palette = Palette.resolve(.light)
}

extension Palette {
    /// A control's edge under Increase Contrast: the PWA's `--border` under `prefers-contrast: more`.
    var contrastBorder: Color { colorScheme == .dark ? Color(hex: 0x8e9cb6) : Color(hex: 0x69758a) }
}

extension View {
    /// Under Increase Contrast, a 1 pt ``Palette/contrastBorder`` edge inside `shape`, for a control whose fill is
    /// barely different from what it sits on (the PWA's `prefers-contrast: more` rules).
    func contrastEdge(_ shape: some InsettableShape, lineWidth: CGFloat = 1) -> some View {
        modifier(ContrastEdge(shape: shape, lineWidth: lineWidth))
    }
}

private struct ContrastEdge<Edge: InsettableShape>: ViewModifier {
    let shape: Edge
    let lineWidth: CGFloat
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.palette) private var palette

    func body(content: Content) -> some View {
        content.overlay {
            if contrast == .increased {
                shape.strokeBorder(palette.contrastBorder, lineWidth: lineWidth).allowsHitTesting(false)
            }
        }
    }
}
