import Foundation

/// The adhkar search's matching rules (spec/search/search.md): a query matches a text when every word of the query,
/// after both are normalised, appears in it.
public enum ArabicSearch {
    /// Folds what a reader does not type: tashkeel and the Quranic marks (U+0610–U+061A, U+064B–U+065F, the superscript
    /// alef U+0670, U+06D6–U+06ED), tatweel, the alef forms (أ إ آ ٱ ٲ ٳ → ا), alef maqsura and Farsi yeh (ى ی → ي),
    /// teh marbuta (ة → ه), hamza on waw and yeh (ؤ → و, ئ → ي), a bare hamza (dropped), Arabic-Indic digits (→ 0–9) and
    /// punctuation (→ a space), then collapses spaces. Latin letters are lower-cased.
    public static func normalize(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        var lastWasSpace = true
        func append(_ scalar: Unicode.Scalar) {
            if scalar == " " {
                if !lastWasSpace { scalars.append(scalar) }
                lastWasSpace = true
            } else {
                scalars.append(scalar)
                lastWasSpace = false
            }
        }
        for scalar in text.unicodeScalars {
            let value = scalar.value
            switch value {
            case 0x0610...0x061A, 0x064B...0x065F, 0x0670, 0x06D6...0x06ED, 0x0640, 0x0621:
                continue
            case 0x0623, 0x0625, 0x0622, 0x0671, 0x0672, 0x0673:
                append("\u{0627}")
            case 0x0649, 0x06CC, 0x0626:
                append("\u{064A}")
            case 0x0629:
                append("\u{0647}")
            case 0x0624:
                append("\u{0648}")
            case 0x0660...0x0669:
                append(Unicode.Scalar(0x30 + value - 0x0660)!)
            case 0x06F0...0x06F9:
                append(Unicode.Scalar(0x30 + value - 0x06F0)!)
            default:
                if CharacterSet.whitespacesAndNewlines.contains(scalar)
                    || CharacterSet.punctuationCharacters.contains(scalar)
                    || CharacterSet.symbols.contains(scalar) {
                    append(" ")
                } else if CharacterSet.uppercaseLetters.contains(scalar) {
                    for lower in String(scalar).lowercased().unicodeScalars { append(lower) }
                } else {
                    append(scalar)
                }
            }
        }
        if scalars.last == " " { scalars.removeLast() }
        return String(scalars)
    }

    /// The query's words, normalised; empty for a query of only marks, punctuation or spaces.
    public static func words(_ query: String) -> [String] {
        normalize(query).split(separator: " ").map(String.init)
    }

    /// Whether every word of `query` appears in `normalizedText` (already ``normalize(_:)``d). An empty query matches
    /// nothing.
    public static func matches(_ words: [String], in normalizedText: String) -> Bool {
        !words.isEmpty && words.allSatisfy { normalizedText.contains($0) }
    }
}
