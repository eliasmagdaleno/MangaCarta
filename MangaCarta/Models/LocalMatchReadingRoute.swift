import Foundation

/// A confirmed, still-held copy that the Local detail page may explicitly open.
/// Derived from the observed graph on each render; displaying it never links a Listing.
struct LocalMatchReadingRoute {
    let manga: Manga
    let sourceName: String

    @MainActor
    init?(localManga: Manga, work: Work?, record: LocalMatchRecord?, registry: SourceRegistry) {
        guard localManga.sourceId == LocalSource.sourceID,
              let record, record.status == .confirmed,
              let key = record.remoteListing, key.sourceId != LocalSource.sourceID,
              let work, work.listings.contains(key),
              let source = registry.source(id: key.sourceId) else { return nil }
        manga = localManga.relisted(as: key)
        sourceName = source.name
    }
}
