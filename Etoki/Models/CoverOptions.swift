import Foundation

/// A cover the reader can choose, with the words that name it.
struct CoverOption: Identifiable, Equatable {
    let cover: MangaCover
    let label: String
    var id: URL { cover.url }

    /// Labels each cover "Volume 3", or "Cover 5" by position when it has no volume. The
    /// language is added when the covers have more than one, and a number when two would
    /// still read the same.
    static func options(from covers: [MangaCover], locale: Locale = .current) -> [CoverOption] {
        let namesLanguage = Set(covers.map(\.language)).count > 1
        var used: [String: Int] = [:]
        return covers.enumerated().map { index, cover in
            var label = cover.volume.map { "Volume \($0)" } ?? "Cover \(index + 1)"
            if namesLanguage, let language = cover.language {
                label += ", " + SourceLanguageSetting.displayName(for: language, locale: locale)
            }
            let count = used[label, default: 0] + 1
            used[label] = count
            return CoverOption(cover: cover, label: count == 1 ? label : "\(label) (\(count))")
        }
    }
}

/// The covers a Work's Sources offer, loaded when the reader opens a title's cover.
@MainActor
final class CoverOptionsModel: ObservableObject {
    /// Empty until loaded, and when there is nothing to choose between.
    @Published private(set) var options: [CoverOption] = []
    /// The Listing `options` came from.
    @Published private(set) var listing: ListingKey?

    /// Asks `serving` first, then the Work's other Listings, and stops at the first Source
    /// with more than one cover (ADR-0031). A Source that fails is skipped: the control it
    /// would add stays hidden, and opening the cover again asks again.
    func load(serving: ListingKey, others: [ListingKey], registry: SourceRegistry) async {
        if listing == serving { return }
        var found: (listing: ListingKey, covers: [MangaCover])?
        for key in [serving] + others.filter({ $0 != serving }) {
            guard let source = registry.source(id: key.sourceId), source.supportsCovers else { continue }
            let covers = try? await source.covers(mangaId: key.mangaId)
            guard !Task.isCancelled else { return }
            if let covers, covers.count > 1 {
                found = (key, covers)
                break
            }
        }
        listing = found?.listing
        options = found.map { CoverOption.options(from: $0.covers) } ?? []
    }
}
