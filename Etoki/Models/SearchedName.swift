import Foundation

/// The name a search found a title by, when that is not the name shown.
///
/// Sources often list a title under its romanised name: searching MangaDex for "Solo Leveling"
/// returns "Na Honjaman Level-Up", which nobody who typed the first would recognise.
struct SearchedName {
    private let query: String

    init(_ query: String) { self.query = MALTitleMatcher.normalize(query) }

    func alternate(for manga: Manga) -> String? {
        guard !query.isEmpty, let names = manga.altTitles, !names.isEmpty else { return nil }
        let title = MALTitleMatcher.normalize(manga.title)
        guard !title.contains(query) else { return nil }
        let matches = names.filter { MALTitleMatcher.normalize($0).contains(query) }
        // The shortest is the plain title rather than an edition of it.
        guard let name = matches.min(by: { $0.count < $1.count }) else { return nil }
        // "SPY×FAMILY" needs no "Spy x Family" below it.
        return MALTitleMatcher.similarity(title, MALTitleMatcher.normalize(name)) < 0.8 ? name : nil
    }
}
