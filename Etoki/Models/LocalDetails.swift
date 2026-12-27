import Foundation

/// What was looked up for an imported title: shown, and used for recommendations. It is a guess
/// until the reader confirms it, so it never becomes the Work's identity (ADR-0025 Amendment 3).
struct FoundDetails: Codable, Equatable {
    let malID: Int
    let title: String
    let synopsis: String
    let authors: [String]
    let genres: [String]
    let coverURL: URL?
    /// Anything MyAnimeList does not call safe, "unknown" included.
    let isAdult: Bool

    init(malID: Int, title: String, synopsis: String = "", authors: [String] = [], genres: [String] = [],
         coverURL: URL? = nil, isAdult: Bool = false) {
        self.malID = malID; self.title = title; self.synopsis = synopsis; self.authors = authors
        self.genres = genres; self.coverURL = coverURL; self.isAdult = isAdult
    }

    init(_ detail: MyAnimeListMangaDetail) {
        self.init(malID: detail.id, title: detail.title, synopsis: detail.synopsis ?? "",
                  authors: detail.authorNames, genres: (detail.genres ?? []).map(\.name),
                  coverURL: (detail.mainPicture?.large ?? detail.mainPicture?.medium).flatMap(URL.init(string:)),
                  isAdult: detail.nsfw != .white)
    }
}

/// One imported title's details beyond its file: the reader's corrections, and what was found.
struct LocalDetails: Codable, Equatable {
    /// The reader's own wording; nil means as in the file.
    var title: String?
    var author: String?
    var usesFileCover = false
    var found: FoundDetails?
    /// Entries the reader said are not this title.
    var rejectedMALIDs: [Int] = []
    /// What the last finished search looked for, so the same question is not asked again.
    var searchedFor: LocalDetailsQuery?
    var searchedAt: Date?
}

struct LocalDetailsQuery: Codable, Equatable {
    /// Best spelling first.
    var titles: [String]
    var author: String?

    /// The reader's wording if they gave one, else the series name in the file, else what the
    /// file name says. ComicInfo's `Title` is left out: in a series it is the chapter's name.
    init(items: [LocalItemRecord], edits: LocalDetails?) {
        let series = items.compactMap(\.comicInfo?.series).first { !$0.isEmpty }
        if let title = edits?.title {
            titles = [title]
        } else if let series {
            titles = [series]
        } else {
            titles = items.first.map { LocalFilename.titles(in: $0.title) } ?? []
        }
        author = edits?.author ?? items.compactMap(\.comicInfo?.writer).first { !$0.isEmpty }
    }
}

/// Reads a title out of the usual comic file names, such as
/// `[Group] Some Title v03 (2014) (Digital)`.
enum LocalFilename {
    static func titles(in name: String) -> [String] {
        var text = name.replacingOccurrences(of: "_", with: " ")
        text = text.replacingOccurrences(of: #"\[[^\]]*\]|\([^)]*\)|\{[^}]*\}"#, with: " ", options: .regularExpression)
        // From the first volume or chapter mark on, the rest is about the part, not the title.
        text = text.replacingOccurrences(
            of: #"(?i)[\s,.-]*(\b[vc]\d+|\b(vol|volume|ch|chap|chapter|book|issue)\.?\s*\d+|#\s*\d+).*$"#,
            with: "", options: .regularExpression)
        let whole = tidy(text)
        // A bare number at the end is usually the volume, but can be the title ("Area 88"), so
        // both are tried and a tie between two titles is refused.
        let bare = tidy(whole.replacingOccurrences(of: #"[\s-]+\d{1,3}$"#, with: "", options: .regularExpression))
        // A name that is only a number says nothing about the title.
        return [bare, whole].reduce(into: []) { if $1.contains(where: \.isLetter), !$0.contains($1) { $0.append($1) } }
    }

    private static func tidy(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " -–—,."))
    }
}

enum LocalDetailsMatch {
    /// Whether two credits name the same person. Nil when they cannot be compared: one is
    /// missing, or they share no script. One shared name part is enough, because name order and
    /// romanization vary ("Eiichiro Oda", "Oda Eiichirou").
    static func authorsAgree(_ known: String?, _ found: [String]) -> Bool? {
        guard let known else { return nil }
        let mine = parts(of: known), theirs = parts(of: found.joined(separator: " "))
        guard !mine.isEmpty, !theirs.isEmpty else { return nil }
        return !mine.isDisjoint(with: theirs)
    }

    private static func parts(of name: String) -> Set<String> {
        Set(MALTitleMatcher.normalize(name).split(separator: " ").map(String.init)
            .filter { $0.count > 1 && $0.allSatisfy(\.isASCII) })
    }
}
