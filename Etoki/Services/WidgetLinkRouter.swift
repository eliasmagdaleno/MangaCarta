import Foundation

enum WidgetLinkRouter {
    /// Returns false only for non-widget URLs, which keep the importer's existing route.
    @MainActor
    static func route(_ url: URL, works: WorkStore, library: LibraryStore,
                      navigator: WorkNavigator, selectLibrary: () -> Void) -> Bool {
        guard let link = WidgetDeepLink.parse(url) else { return false }
        navigator.request = nil
        selectLibrary()
        let raw: UUID
        let destination: WorkNavigator.Destination
        switch link {
        case .library: return true
        case .work(let id): raw = id; destination = .detail
        case .updates(let id): raw = id; destination = .updates
        }
        guard let work = works.work(WorkID(raw: raw)), work.listings.contains(where: { key in
            library.items.contains { $0.id == key.mangaId && ($0.sourceId ?? LegacySourceID.unattributed) == key.sourceId }
        }) else { return true }
        navigator.request = .init(work: work.id, destination: destination, origin: .widget)
        return true
    }
}
