import Foundation

struct ServerCatalog: Codable, Equatable, Sendable {
    let search: ServerOpenSearch?
    let searchBaseURL: URL?
    let newTitlesURL: URL?

    static let empty = ServerCatalog(search: nil, searchBaseURL: nil, newTitlesURL: nil)

    func redacted(record: ServerRecord, pathKey: String?) throws -> ServerCatalog {
        func safeURL(_ url: URL?) throws -> URL? {
            try url.map {
                let href = try ServerRequestPolicy.redactedHref($0.absoluteString, record: record, pathKey: pathKey)
                return try ServerRequestPolicy.resolve(href, relativeTo: record.catalogURL, record: record)
            }
        }
        var safeSearch = search
        if let search {
            let resolved = try ServerRequestPolicy.resolve(search.template, relativeTo: searchBaseURL ?? record.catalogURL, record: record)
            let href = try ServerRequestPolicy.redactedHref(resolved.absoluteString, record: record, pathKey: pathKey)
            safeSearch = ServerOpenSearch(template: href
                .replacingOccurrences(of: "%7BsearchTerms%7D", with: "{searchTerms}", options: .caseInsensitive))
        }
        return try ServerCatalog(search: safeSearch, searchBaseURL: safeURL(searchBaseURL), newTitlesURL: safeURL(newTitlesURL))
    }

    static func discover(record: ServerRecord, transport: any ServerTransport) async throws -> ServerCatalog {
        let root = try OPDSFeedParser.parse(await transport.get(record.catalogURL))
        var search: ServerOpenSearch?
        var searchBase: URL?
        if let link = root.link(rel: "search") {
            let url = try ServerRequestPolicy.resolve(link.href, relativeTo: record.catalogURL, record: record)
            search = try ServerOpenSearch.parse(await transport.get(url))
            searchBase = url
        }
        let standard = root.link(rel: "http://opds-spec.org/sort/new")
        let links = root.entries.flatMap(\.links).filter { $0.rel == "subsection" }
        let discovered = links.first {
            guard let url = URL(string: $0.href, relativeTo: record.catalogURL) else { return false }
            let prefix = record.catalogURL.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            return url.path == "/\(prefix)/series/latest" || url.path == "/\(prefix)/recently-added"
        }
        let latest = try (standard ?? discovered).map {
            try ServerRequestPolicy.resolve($0.href, relativeTo: record.catalogURL, record: record)
        }
        return ServerCatalog(search: search, searchBaseURL: searchBase, newTitlesURL: latest)
    }

    static func isSeries(_ entry: OPDSEntry, url: URL) -> Bool {
        guard entry.stream == nil, entry.detailHref == nil,
              !entry.links.contains(where: { $0.rel?.hasPrefix("http://opds-spec.org/acquisition") == true }) else { return false }
        let parts = url.path.split(separator: "/")
        guard let index = parts.lastIndex(of: "series"), parts.count > index + 1 else { return false }
        let reserved: Set<Substring> = ["latest", "all", "recent", "search"]
        guard !reserved.contains(parts[index + 1]) else { return false }
        return parts.count == index + 2 || parts.count == index + 3 && parts.last == "chapters"
    }
}
