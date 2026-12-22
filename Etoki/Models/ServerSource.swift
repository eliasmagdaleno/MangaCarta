import Foundation

private actor ServerListingLedger {
    struct Cursor { let url: URL; let offset: Int }
    private var cursors: [String: Cursor] = [:]
    func cursor(_ key: String) -> Cursor? { cursors[key] }
    func save(_ cursor: Cursor, key: String) { cursors[key] = cursor }
}

struct ServerSource: MangaSource {
    let record: ServerRecord
    let catalog: ServerCatalog
    let transport: any ServerTransport
    let redactedHref: @Sendable (String) async throws -> String
    let contentPolicy: ServerContentPolicy
    var showAdultContent: @Sendable () -> Bool = AdultContentSetting.current
    private let ledger = ServerListingLedger()

    init(record: ServerRecord, catalog: ServerCatalog, transport: any ServerTransport,
         redactedHref: @escaping @Sendable (String) async throws -> String,
         contentPolicy: ServerContentPolicy,
         showAdultContent: @escaping @Sendable () -> Bool = AdultContentSetting.current) {
        self.record = record
        self.catalog = catalog
        self.transport = transport
        self.redactedHref = redactedHref
        self.contentPolicy = contentPolicy
        self.showAdultContent = showAdultContent
    }

    var id: String { record.sourceID }
    var name: String { record.name }
    var supportsSearch: Bool { catalog.search != nil }
    var participatesInExternalMatching: Bool { false }
    var admitsUnratedTitlesForDiscovery: Bool { true }
    var isNSFW: Bool { contentPolicy.isNSFW }
    var declaresAdultTitles: Bool { contentPolicy.declaresAdultTitles }
    var imagePrefetchConcurrency: Int { 4 }
    var pageImagePolicy: PageImagePolicy? {
        PageImagePolicy(sourceID: QualifiedSourceID(rawValue: id), referer: nil)
    }
    var homeRailTitles: [String] { ["", "", "Latest series"] }
    var homeFeedCapabilities: Set<SourceOperation> { catalog.newTitlesURL == nil ? [] : [.newTitles] }

    func popular(limit: Int, offset: Int) async throws -> [Manga] { throw SourceError.unsupported("popular") }

    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] {
        try await listingPage(operation: "search", query: title, limit: limit, offset: offset).items
    }

    func newTitles(limit: Int, offset: Int) async throws -> [Manga] {
        try await listingPage(operation: "newTitles", query: "", limit: limit, offset: offset).items
    }

    func listingPage(operation: String, query: String, limit: Int, offset: Int) async throws -> MangaListingPage {
        let url: URL
        let key: String
        switch operation {
        case "search":
            guard let search = catalog.search, let base = catalog.searchBaseURL else {
                throw SourceError.unsupported("search")
            }
            url = try search.url(query: query, relativeTo: base)
            key = "search:\(query)"
        case "newTitles":
            guard let latest = catalog.newTitlesURL else { throw SourceError.unsupported("newTitles") }
            url = latest; key = operation
        default: throw SourceError.unsupported(operation)
        }
        return try await listings(url: url, limit: limit, offset: offset, operation: key)
    }

    private func listings(url initial: URL, limit: Int, offset: Int, operation: String) async throws -> MangaListingPage {
        guard limit > 0, limit <= 100_000, offset >= 0, offset <= 5_000_000 else { throw ServerError.incomplete }
        let key = "\(operation)|\(limit)|\(offset)"
        let cursor = await ledger.cursor(key)
        var url = cursor?.url ?? initial
        var position = cursor?.offset ?? 0
        var selected: [(OPDSEntry, URL, Bool)] = []
        var hasMore = false
        let includeAdult = showAdultContent()
        var visited: Set<String> = []
        for page in 0..<50 {
            try Task.checkCancellation()
            guard visited.insert(url.absoluteString).inserted else { throw ServerError.incomplete }
            let feed = try await fetch(url)
            let start = max(0, offset - position)
            if start < feed.entries.count {
                selected += feed.entries.dropFirst(start).prefix(limit - selected.count).map { ($0, url, feed.isKomga) }
            }
            hasMore = position + feed.entries.count > offset + limit || feed.link(rel: "next") != nil
            position += feed.entries.count
            if selected.count == limit {
                if let next = feed.link(rel: "next"), position == offset + limit {
                    let nextURL = try ServerRequestPolicy.resolve(next.href, relativeTo: url, record: record)
                    await ledger.save(.init(url: nextURL, offset: position), key: "\(operation)|\(limit)|\(position)")
                }
                break
            }
            guard let next = feed.link(rel: "next") else {
                if offset > position { throw ServerError.incomplete }
                break
            }
            guard page < 49 else { throw ServerError.incomplete }
            url = try ServerRequestPolicy.resolve(next.href, relativeTo: url, record: record)
        }
        return try await classified(selected, hasMore: hasMore, includeAdult: includeAdult)
    }

    private func isSeries(_ entry: OPDSEntry, url: URL) async throws -> Bool {
        var isSeries = ServerCatalog.isSeries(entry, url: url)
        // A single child inspection establishes an unknown generic subsection; no recursion.
        if !isSeries, entry.stream == nil,
           !entry.links.contains(where: { $0.rel?.hasPrefix("http://opds-spec.org/acquisition") == true }) {
            let parts = url.path.split(separator: "/")
            let folders: Set<Substring> = ["libraries", "publishers", "collections", "library", "reading-list"]
            if !parts.contains(where: { folders.contains($0) }), url.path != record.catalogURL.path {
                let child = try await fetch(url)
                isSeries = child.entries.contains { $0.stream != nil || $0.detailHref != nil }
            }
        }
        return isSeries
    }

    private func classified(_ selected: [(OPDSEntry, URL, Bool)], hasMore: Bool,
                            includeAdult: Bool) async throws -> MangaListingPage {
        let candidates = try await listingCandidates(selected)
        let ratings = includeAdult ? [:] : try await KomgaRating.load(
            listings: candidates.filter { $0.isKomga }.map(\.url), record: record, transport: transport)
        var results: [Manga] = []
        var unreadable = false
        var hiddenTitlesSkipped = false
        for candidate in candidates {
            try Task.checkCancellation()
            let isKomga = candidate.isKomga
            var manga = try await mapped(candidate.entry, listingURL: candidate.url, base: candidate.base)
            if !includeAdult, isKomga {
                switch ratings[candidate.url] ?? .unreadable {
                case .unreadable: unreadable = true; hiddenTitlesSkipped = true; continue
                case .adult: hiddenTitlesSkipped = true; continue
                case .visible: manga.contentRating = nil
                }
            }
            if AdultContentFilter.admits(rating: manga.contentRating, sourceDeclaresAdultTitles: declaresAdultTitles,
                                         showAdultContent: includeAdult, admitsUnratedTitles: admitsUnratedTitlesForDiscovery) {
                results.append(manga)
            }
        }
        try Task.checkCancellation()
        guard includeAdult == showAdultContent() else { throw CancellationError() }
        return MangaListingPage(items: results, consumed: selected.count, hasMore: hasMore,
                                unreadableRatings: unreadable,
                                skipsHiddenPages: !includeAdult && selected.contains { $0.2 },
                                hiddenTitlesSkipped: hiddenTitlesSkipped)
    }

    private struct ListingCandidate {
        let entry: OPDSEntry
        let url: URL
        let base: URL
        let isKomga: Bool
    }

    private func listingCandidates(_ selected: [(OPDSEntry, URL, Bool)]) async throws -> [ListingCandidate] {
        var candidates: [ListingCandidate] = []
        for (entry, base, isKomga) in selected {
            try Task.checkCancellation()
            guard let link = entry.links.first(where: { $0.rel == "subsection" }), entry.detailHref == nil else { continue }
            let url = try ServerRequestPolicy.resolve(link.href, relativeTo: base, record: record)
            guard try await isSeries(entry, url: url) else { continue }
            candidates.append(ListingCandidate(entry: entry, url: url, base: base, isKomga: isKomga))
        }
        return candidates
    }

    func manga(id: String) async throws -> Manga? {
        let url = try listingURL(id)
        let feed = try await fetch(url)
        let header = OPDSEntry(id: feed.id, title: feed.title, summary: feed.subtitle,
                               authors: [], categories: [], links: feed.links, stream: nil)
        return try await mapped(header, listingURL: url, base: url)
    }

    func mangaDetail(id: String) async throws -> MangaDetail {
        let feed = try await fetch(listingURL(id))
        return MangaDetail(description: feed.subtitle ?? "",
            authors: Array(NSOrderedSet(array: feed.entries.flatMap(\.authors))) as? [String] ?? [],
            tags: Array(Set(feed.entries.flatMap(\.categories))).sorted().map { Tag(id: nil, name: $0, group: nil) },
            contentRating: nil)
    }

    private func mapped(_ entry: OPDSEntry, listingURL: URL, base: URL) async throws -> Manga {
        let href = try await redactedHref(listingURL.absoluteString)
        guard let mangaID = ServerMangaID(serverID: record.id, href: href, serverOrigin: record.catalogURL, pathKey: nil)
        else { throw ServerError.invalidID }
        let cover = entry.links.first { $0.rel == "http://opds-spec.org/image/thumbnail" }
            ?? entry.links.first { $0.rel == "http://opds-spec.org/image" }
        let coverURL: URL?
        if let cover {
            let resolved = try ServerRequestPolicy.resolve(cover.href, relativeTo: base, record: record)
            coverURL = try ServerRequestPolicy.resolve(await redactedHref(resolved.absoluteString), relativeTo: record.catalogURL, record: record)
        } else { coverURL = nil }
        return Manga(id: mangaID.rawValue, sourceId: self.id, title: entry.title,
                     description: entry.summary ?? "", status: "unknown", year: nil, coverURL: coverURL,
                     malId: nil, contentRating: contentPolicy.rating(for: entry))
    }

    private func listingURL(_ raw: String) throws -> URL {
        guard let parsed = ServerMangaID(rawValue: raw), parsed.serverID == record.id else {
            throw ServerError.invalidID
        }
        return try ServerRequestPolicy.resolve(parsed.path, relativeTo: record.catalogURL, record: record)
    }

    private func fetch(_ url: URL) async throws -> OPDSFeed {
        try ServerRequestPolicy.validate(url, record: record)
        return try OPDSFeedParser.parse(await transport.get(url))
    }

    struct ChapterLoadResult { let chapters: [Chapter]; let skippedBooks: Int }

    func chapters(mangaId: String) async throws -> [Chapter] { try await loadChapters(mangaId: mangaId).chapters }

    func loadChapters(mangaId: String) async throws -> ChapterLoadResult {
        var url = try listingURL(mangaId)
        var visited: Set<String> = []
        var seenBooks: Set<String> = []
        var uniqueBooks: [(OPDSEntry, URL)] = []
        var pageCount = 0
        while true {
            try Task.checkCancellation()
            guard pageCount < 50, visited.insert(url.absoluteString).inserted else { throw ServerError.incomplete }
            pageCount += 1
            let feed = try await fetch(url)
            for entry in feed.entries {
                let identity = entry.detailHref ?? entry.stream?.hrefTemplate
                    ?? entry.links.first(where: { $0.rel?.hasPrefix("http://opds-spec.org/acquisition") == true })?.href
                    ?? entry.id
                guard let identity else { throw ServerError.incomplete }
                let canonical = try ServerRequestPolicy.resolve(identity, relativeTo: url, record: record).absoluteString
                if seenBooks.insert(canonical).inserted { uniqueBooks.append((entry, url)) }
            }
            guard let next = feed.link(rel: "next") else { break }
            url = try ServerRequestPolicy.resolve(next.href, relativeTo: url, record: record)
        }
        let numbers = Self.chapterNumbers(uniqueBooks.map { $0.0.title })
        var chapters: [Chapter] = []
        var skipped = 0
        for (index, book) in uniqueBooks.enumerated() {
            try Task.checkCancellation()
            var (entry, base) = book
            if let detailHref = entry.detailHref {
                base = try ServerRequestPolicy.resolve(detailHref, relativeTo: base, record: record)
                let detail = try await fetch(base)
                guard detail.entries.count == 1 else { throw ServerError.incomplete }
                entry = entry.adoptingStream(from: detail)
            }
            guard let stream = entry.stream, let count = stream.count, count > 0 else { skipped += 1; continue }
            guard count <= 100_000 else { throw ServerError.invalidID }
            let resolved = try ServerRequestPolicy.resolve(stream.hrefTemplate, relativeTo: base, record: record)
            let template = try await redactedHref(resolved.absoluteString)
                .replacingOccurrences(of: "%7BpageNumber%7D", with: "{pageNumber}", options: .caseInsensitive)
                .replacingOccurrences(of: "%7BmaxWidth%7D", with: "{maxWidth}", options: .caseInsensitive)
            guard template.contains("{pageNumber}"),
                  let chapterID = ServerChapterID(count: count, hrefTemplate: template, serverOrigin: record.catalogURL, pathKey: nil)
            else { throw ServerError.invalidID }
            chapters.append(Chapter(id: chapterID.rawValue, number: numbers[index], title: entry.title))
        }
        if chapters.isEmpty && !uniqueBooks.isEmpty { throw ServerError.noStreamableBooks }
        return ChapterLoadResult(chapters: chapters, skippedBooks: skipped)
    }

    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] {
        guard let id = ServerChapterID(rawValue: chapterId), id.count <= 100_000,
              id.template.contains("{pageNumber}") else { throw ServerError.invalidID }
        if id.template.contains("{maxWidth}") && !preferDataSaver { throw ServerError.unsupportedOriginalQuality }
        return try (0..<id.count).map { page in
            let text = id.template.replacingOccurrences(of: "{pageNumber}", with: String(page))
                .replacingOccurrences(of: "{maxWidth}", with: "1600")
            let url = try ServerRequestPolicy.resolve(text, relativeTo: record.catalogURL, record: record)
            guard var components = URLComponents(url: url, resolvingAgainstBaseURL: true) else { throw ServerError.invalidURL }
            if let items = components.queryItems {
                components.queryItems = items.map {
                    $0.name == "updateProgress" ? URLQueryItem(name: $0.name, value: "false") : $0
                }
            }
            guard let result = components.url else { throw ServerError.invalidURL }
            return result
        }
    }

    static func chapterNumbers(_ titles: [String]) -> [String] {
        let marker = try? NSRegularExpression(pattern: "(?i)(?:\\bvol(?:ume)?\\.?|\\bch(?:apter)?\\.?|#)\\s*(\\d+(?:\\.\\d+)?)")
        let decimal = try? NSRegularExpression(pattern: "(\\d+(?:\\.\\d+)?)")
        let parsed: [Decimal] = titles.enumerated().map { index, title in
            for regex in [marker, decimal].compactMap({ $0 }) {
                if let match = regex.firstMatch(in: title, range: NSRange(title.startIndex..., in: title)),
                   let range = Range(match.range(at: 1), in: title),
                   let number = Decimal(string: String(title[range]), locale: Locale(identifier: "en_US_POSIX")) { return number }
            }
            return Decimal(index + 1)
        }
        var reserved = Set(parsed)
        var seen: Set<Decimal> = []
        return parsed.map { original in
            var number = original
            if !seen.insert(original).inserted {
                repeat { number += Decimal(string: "0.1")! } while reserved.contains(number)
                reserved.insert(number)
            }
            return NSDecimalNumber(decimal: number).stringValue
        }
    }
}
