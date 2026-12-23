import SwiftUI

extension View {
    /// A `List` row that runs edge to edge: a length of the line (`SRLineRow`),
    /// or a page's sentence. No insets, no separator, and nothing of the list's
    /// own ground behind it to show as a cream sliver.
    ///
    /// `poster` is the section it belongs to on a main page (`srPoster`): a row
    /// has no page to be measured in, so it paints its own length of the
    /// poster's colour and they meet edge to edge, as the line's do.
    func srInkRow(poster: Int? = nil) -> some View { modifier(SRInkRow(section: poster)) }
}

private struct SRInkRow: ViewModifier {
    let section: Int?
    @Environment(\.srPage) private var page
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .modifier(SRPosterColours(poster: poster))
            .listRowInsets(EdgeInsets())
            .listRowBackground(poster?.ground ?? Color.clear)
            .listRowSeparator(.hidden)
    }

    private var poster: SRPosterInk? {
        guard let section, let page else { return nil }
        return SRPaint.current.poster(section, on: page, dark: scheme == .dark)
    }
}
