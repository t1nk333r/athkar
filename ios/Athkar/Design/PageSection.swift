import SwiftUI

/// A list section: its title centred between hairlines (``SectionTitle``), rows on a filled card with a
/// ``Rule``-coloured line between them. The list it sits in takes ``pageList()``.
struct PageSection<Content: View, Footer: View>: View {
    private let title: String?
    private let content: Content
    private let footer: Footer

    @Environment(\.palette) private var palette

    init(_ title: String? = nil, @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.title = title
        self.content = content()
        self.footer = footer()
    }

    var body: some View {
        Section {
            content
                .listRowBackground(palette.surface)
                .listRowSeparatorTint(palette.border)
        } header: {
            if let title {
                SectionTitle(title)
                    .textCase(nil)
                    .padding(.horizontal, -4)
            }
        } footer: {
            footer
                .font(.footnote)
                .foregroundStyle(palette.textSecondary)
        }
        .listSectionSeparator(.hidden)
        .listSectionSpacing(16)
    }
}

extension PageSection where Footer == EmptyView {
    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(title, content: content) { EmptyView() }
    }
}

extension View {
    /// The list ``PageSection``s sit in: inset cards on the page's background instead of the grouped grey.
    func pageList() -> some View {
        modifier(PageList())
    }
}

private struct PageList: ViewModifier {
    @Environment(\.palette) private var palette

    func body(content: Content) -> some View {
        content
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(palette.background)
    }
}
