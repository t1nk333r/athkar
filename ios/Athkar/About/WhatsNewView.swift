import Foundation
import SwiftUI

/// What this version brought, for «ما الجديد»: the lines of `store/ar/whats_new.txt`, which the App Store shows as the
/// version's What's New too (`.github/workflows/ios-store-submit.yml`). The app bundles the file at its root as
/// `whats_new.txt`, so the release that updates it for the store updates the app's notes with it.
enum WhatsNew {
    /// The version the notes are for: the app's own (`CFBundleShortVersionString`), empty without an Info.plist.
    static var release: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    /// The bundled notes, one per line; none when the file is missing.
    static func bundledNotes(in bundle: Bundle = .main) -> [String] {
        guard let url = bundle.url(forResource: "whats_new", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return notes(text)
    }

    /// The lines of `text` that hold a note, trimmed and without the store's leading «•».
    static func notes(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline).compactMap { line in
            var note = line.trimmingCharacters(in: .whitespaces)
            if note.hasPrefix("•") { note = note.dropFirst().trimmingCharacters(in: .whitespaces) }
            return note.isEmpty ? nil : note
        }
    }
}

/// «ما الجديد»: shown once after each update that has notes (``AppModel/showsWhatsNew``), never on a fresh install.
/// It lists what the version brought (``WhatsNew``).
struct WhatsNewView: View {
    let notes: [String]

    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                PageSection {
                    Text("أهمّ ما في هذا التحديث:")
                        .font(.body)
                        .foregroundStyle(palette.textPrimary)
                        .accessibilityIdentifier("whatsNew.intro")
                }
                PageSection {
                    ForEach(Array(notes.enumerated()), id: \.offset) { index, note in
                        Label {
                            Text(note)
                                .font(.subheadline)
                                .foregroundStyle(palette.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                        } icon: {
                            Image(systemName: "sparkles")
                                .foregroundStyle(palette.accentStrong)
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, 4)
                        .accessibilityIdentifier("whatsNew.note.\(index)")
                    }
                }
            }
            .pageList()
            .navigationTitle("ما الجديد")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم") { dismiss() }
                        .accessibilityIdentifier("whatsNew.done")
                }
            }
        }
    }
}
