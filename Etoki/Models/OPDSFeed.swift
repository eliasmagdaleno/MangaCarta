import Foundation

/// One Atom `<link>`. `href` and `type` stay exactly as the server wrote them: resolving an
/// href against the server's address is the caller's job.
struct OPDSLink: Equatable, Sendable {
    let rel: String?
    let type: String?
    let href: String
    let title: String?

    /// Whether the media type carries this parameter, as in `application/atom+xml;type=entry`.
    func hasTypeParameter(_ parameter: String) -> Bool {
        (type ?? "").lowercased().split(separator: ";").dropFirst()
            .contains { $0.trimmingCharacters(in: .whitespaces) == parameter }
    }
}

/// An OPDS Page Streaming Extension link: one URL template for every page of a book.
struct OPDSStreamLink: Equatable, Sendable {
    /// Still contains `{pageNumber}`, and `{maxWidth}` when the server offers it.
    let hrefTemplate: String
    /// `nil` when the PSE count attribute is missing or is not an integer.
    let count: Int?
}

struct OPDSEntry: Equatable, Sendable {
    /// Atom `<id>`, for diagnostics only. Identity is `ServerMangaID`, which is fetchable.
    let id: String?
    let title: String
    /// `<summary>`, else the text of `<content>`.
    let summary: String?
    let authors: [String]
    /// Each `<category>`'s label, else its term.
    let categories: [String]
    /// This entry's links, without its PSE stream link.
    let links: [OPDSLink]
    let stream: OPDSStreamLink?

    /// A book can be read only when it has a PSE link **with** a usable page count.
    var isStreamable: Bool { (stream?.count ?? 0) > 0 }

    /// Where to fetch this book's stream link when its series feed leaves it out. Suwayomi does
    /// that by default, and links each book to a one-entry feed that has it. Only a link whose
    /// type says `type=entry` counts: a plain `subsection` link leads to a folder or a series.
    var detailHref: String? {
        guard stream == nil else { return nil }
        return links.first { $0.rel == "subsection" && $0.hasTypeParameter("type=entry") }?.href
    }

    /// This book with the stream link from its detail feed. Unchanged when that feed has none, or
    /// has more than one book and so cannot say which is this one.
    func adoptingStream(from detail: OPDSFeed) -> OPDSEntry {
        guard stream == nil, detail.entries.count == 1, let found = detail.entries[0].stream else { return self }
        return OPDSEntry(id: id, title: title, summary: summary, authors: authors,
                         categories: categories, links: links, stream: found)
    }
}

struct OPDSFeed: Equatable, Sendable {
    let id: String?
    let title: String
    let subtitle: String?
    /// Feed-level links only, never an entry's.
    let links: [OPDSLink]
    let entries: [OPDSEntry]
    var isKomga = false

    func link(rel: String) -> OPDSLink? { links.first { $0.rel == rel } }
}

enum OPDSFeedError: Error, Equatable, Sendable {
    /// Not a well-formed Atom feed, or one the parser refuses to read (see `OPDSFeedParser`).
    case notOPDS
}

/// Reads an OPDS 1.2 (Atom) feed. Pure: data in, values out, no networking.
///
/// The bytes come from whatever answered at an address the reader typed, so they are treated as
/// hostile. Input is capped before parsing and nesting is capped during it. External entities are
/// never loaded (`XMLParser` drops the reference, and may drop the rest of that text run, without
/// reporting either). A document that declares an internal entity is refused, because no OPDS feed
/// needs one and expansion can turn a small document into a huge one.
enum OPDSFeedParser {
    static let maximumBytes = 8 * 1024 * 1024
    static let maximumDepth = 64

    static func parse(_ data: Data) throws -> OPDSFeed {
        guard data.count <= maximumBytes else { throw OPDSFeedError.notOPDS }
        let delegate = FeedDelegate()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.shouldReportNamespacePrefixes = true
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse(), let feed = delegate.feed else {
            throw OPDSFeedError.notOPDS
        }
        return feed
    }
}

private final class FeedDelegate: NSObject, XMLParserDelegate {
    private static let atom = "http://www.w3.org/2005/Atom"
    private static let pse = "http://vaemendis.net/opds-pse/ns"
    private static let streamRel = "http://vaemendis.net/opds-pse/stream"

    private struct PartialEntry {
        var id: String?
        var title = ""
        var summary: String?
        var content: String?
        var authors: [String] = []
        var categories: [String] = []
        var links: [OPDSLink] = []
        var stream: OPDSStreamLink?
    }

    /// Set only when the Atom `<feed>` root closes.
    private(set) var feed: OPDSFeed?

    private var authorName: String?
    private var authorURI: String?
    private var isKomga = false
    private var id: String?
    private var title = ""
    private var subtitle: String?
    private var links: [OPDSLink] = []
    private var entries: [OPDSEntry] = []
    private var entry: PartialEntry?

    /// Open elements from the root down. A non-Atom element is recorded as "", so it can never
    /// be mistaken for an Atom one of the same name.
    private var path: [String] = []
    /// The stack of URIs each prefix is bound to; the last is in scope.
    private var prefixes: [String: [String]] = [:]
    private var buffer = ""
    /// Depth of the text element being read. Markup nested in it (XHTML content) adds its text.
    private var textDepth: Int?

    // MARK: Elements

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes: [String: String] = [:]) {
        let element = namespaceURI == Self.atom ? name : ""
        path.append(element)
        guard path.count <= OPDSFeedParser.maximumDepth else { return refuse(parser) }
        guard path.first == "feed" else { return refuse(parser) }
        guard textDepth == nil else { return }

        switch path.dropFirst().joined(separator: "/") {
        case "entry":
            entry = PartialEntry()
        case "link":
            if let link = Self.link(attributes) { links.append(link) }
        case "entry/link":
            addEntryLink(attributes)
        case "entry/category":
            entry?.categories += [Self.text(attributes["label"]) ?? Self.text(attributes["term"])].compactMap { $0 }
        case "author/name", "author/uri", "id", "title", "subtitle", "entry/id", "entry/title", "entry/summary",
             "entry/content", "entry/author/name":
            buffer = ""
            textDepth = path.count
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard textDepth != nil else { return }
        buffer += string
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?,
                qualifiedName qName: String?) {
        if textDepth == path.count { finishText() }
        if path.count == 2, path.last == "entry", let finished = entry {
            entries.append(OPDSEntry(id: finished.id, title: finished.title,
                                     summary: finished.summary ?? finished.content,
                                     authors: finished.authors, categories: finished.categories,
                                     links: finished.links, stream: finished.stream))
            entry = nil
        }
        if path == ["feed", "author"] {
            isKomga = isKomga || (authorName == "Komga" && authorURI == "https://github.com/gotson/komga")
            authorName = nil; authorURI = nil
        }
        if path.count == 1 {
            feed = OPDSFeed(id: id, title: title, subtitle: subtitle, links: links, entries: entries, isKomga: isKomga)
        }
        path.removeLast()
    }

    private func finishText() {
        textDepth = nil
        let value = Self.text(buffer)
        switch path.dropFirst().joined(separator: "/") {
        case "author/name": authorName = value
        case "author/uri": authorURI = value
        case "id": id = value
        case "title": title = value ?? ""
        case "subtitle": subtitle = value
        case "entry/id": entry?.id = value
        case "entry/title": entry?.title = value ?? ""
        case "entry/summary": entry?.summary = value
        case "entry/content": entry?.content = value
        case "entry/author/name": if let value { entry?.authors.append(value) }
        default: break
        }
    }

    // MARK: Links

    private func addEntryLink(_ attributes: [String: String]) {
        guard let link = Self.link(attributes) else { return }
        guard link.rel == Self.streamRel else {
            entry?.links.append(link)
            return
        }
        if entry?.stream == nil {
            entry?.stream = OPDSStreamLink(hrefTemplate: link.href, count: pseCount(attributes))
        }
    }

    /// The count attribute is found by namespace. Its prefix is whatever the document declared,
    /// usually but not always `pse`.
    private func pseCount(_ attributes: [String: String]) -> Int? {
        for (name, value) in attributes {
            let parts = name.split(separator: ":", maxSplits: 1)
            guard parts.count == 2, parts[1] == "count",
                  prefixes[String(parts[0])]?.last == Self.pse else { continue }
            return Int(value.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }

    private static func link(_ attributes: [String: String]) -> OPDSLink? {
        guard let href = attributes["href"], !href.isEmpty else { return nil }
        return OPDSLink(rel: attributes["rel"], type: attributes["type"], href: href,
                        title: attributes["title"])
    }

    private static func text(_ raw: String?) -> String? {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: Namespaces

    func parser(_ parser: XMLParser, didStartMappingPrefix prefix: String, toURI namespaceURI: String) {
        prefixes[prefix, default: []].append(namespaceURI)
    }

    func parser(_ parser: XMLParser, didEndMappingPrefix prefix: String) {
        _ = prefixes[prefix]?.popLast()
    }

    // MARK: Refusals

    func parser(_ parser: XMLParser, foundInternalEntityDeclarationWithName name: String, value: String?) {
        refuse(parser)
    }

    /// An aborted parse returns `false`, which `OPDSFeedParser` reports as `notOPDS`.
    private func refuse(_ parser: XMLParser) {
        parser.abortParsing()
    }
}
