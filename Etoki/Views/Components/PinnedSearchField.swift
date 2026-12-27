import SwiftUI

extension View {
    /// A search field that stays under the title.
    ///
    /// The default placement hides the field once its drawer has collapsed, and on iOS 27 it can
    /// start out hidden, with nothing to say that pulling down brings it back. A full-width iPad
    /// keeps the default, a field or search button that stays in the toolbar: a pinned field covers
    /// the tabs while searching and offers no Cancel button.
    func pinnedSearchField(text: Binding<String>, prompt: LocalizedStringKey) -> some View {
        modifier(PinnedSearchField(text: text, prompt: prompt))
    }
}

private struct PinnedSearchField: ViewModifier {
    @Binding var text: String
    let prompt: LocalizedStringKey
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var placement: SearchFieldPlacement {
        let isWideIPad = UIDevice.current.userInterfaceIdiom == .pad && horizontalSizeClass == .regular
        return isWideIPad ? .automatic : .navigationBarDrawer(displayMode: .always)
    }

    func body(content: Content) -> some View {
        content.searchable(text: $text, placement: placement, prompt: Text(prompt))
    }
}
