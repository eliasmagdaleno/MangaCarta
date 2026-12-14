import Foundation

/// A series on one of the reader's own servers: `"<server uuid>|<path>"`.
///
/// The path is relative to the server's origin, so the id survives an address change, and a
/// catalog key embedded in it (Kavita) is replaced by `{key}`, so the id can be stored in
/// Library, History and update state without storing a secret.
struct ServerMangaID: Equatable, Hashable, Sendable {
    /// Stands in for the server's path key; filled back in only to build a request.
    static let keyToken = "{key}"

    let serverID: UUID
    /// Path and query, starting with exactly one `/`.
    let path: String

    /// `href` is absolute or starts with `/`. `nil` when it belongs to another origin.
    init?(serverID: UUID, href: String, serverOrigin: URL, pathKey: String?) {
        guard let path = ServerHref.relative(href, to: serverOrigin, hiding: pathKey) else { return nil }
        self.serverID = serverID
        self.path = path
    }

    init?(rawValue: String) {
        let parts = rawValue.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, let serverID = UUID(uuidString: String(parts[0])),
              ServerHref.isOriginRelative(parts[1]) else { return nil }
        self.serverID = serverID
        self.path = String(parts[1])
    }

    var rawValue: String { "\(serverID.uuidString.lowercased())|\(path)" }
}

/// A streamable book: `"<page count>|<page URL template>"`. It carries everything needed to
/// build the page URLs, so a chapter opened from History needs no feed fetch first.
struct ServerChapterID: Equatable, Hashable, Sendable {
    let count: Int
    /// Origin-relative, with `{pageNumber}` kept and the server's path key hidden.
    let template: String

    /// `hrefTemplate` is absolute or starts with `/`. `nil` when it belongs to another origin.
    init?(count: Int, hrefTemplate: String, serverOrigin: URL, pathKey: String?) {
        guard count > 0,
              let template = ServerHref.relative(hrefTemplate, to: serverOrigin, hiding: pathKey)
        else { return nil }
        self.count = count
        self.template = template
    }

    init?(rawValue: String) {
        let parts = rawValue.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, let count = Int(parts[0]), count > 0,
              ServerHref.isOriginRelative(parts[1]) else { return nil }
        self.count = count
        self.template = String(parts[1])
    }

    var rawValue: String { "\(count)|\(template)" }
}

/// Everything here compares scalars or bytes, never `Character`s: a combining mark after a `/`
/// makes one `Character` that is not equal to "/", while a URL parser still sees the slash.
private enum ServerHref {
    /// Works on the text rather than a parsed `URL`, because `URL` percent-encodes the braces of
    /// `{pageNumber}` and an id must keep the server's exact spelling.
    static func relative(_ href: String, to origin: URL, hiding pathKey: String?) -> String? {
        var path = Substring(href)
        if href.utf8.first != UInt8(ascii: "/"), let separator = href.range(of: "://", options: .literal) {
            let end = href.unicodeScalars[separator.upperBound...].firstIndex { "/?#".unicodeScalars.contains($0) }
                ?? href.endIndex
            guard let url = URL(string: String(href[..<end])), sameOrigin(url, origin) else { return nil }
            path = href[end...]
        }
        path = Substring(path.unicodeScalars.prefix { $0 != "#" })
        guard isOriginRelative(path) else { return nil }
        guard let pathKey, !pathKey.isEmpty else { return String(path) }
        return path.replacingOccurrences(of: pathKey, with: ServerMangaID.keyToken, options: .literal)
    }

    /// `//host/x` is refused: resolved against a base URL it would leave the server. So are
    /// backslashes and control characters, which URL parsers variously drop or read as `/`.
    static func isOriginRelative(_ path: Substring) -> Bool {
        let bytes = path.utf8
        let slash = UInt8(ascii: "/")
        return bytes.first == slash && bytes.dropFirst().first != slash
            && bytes.allSatisfy { $0 >= 0x20 && $0 != 0x7F && $0 != UInt8(ascii: "\\") }
    }

    private static func sameOrigin(_ lhs: URL, _ rhs: URL) -> Bool {
        guard let scheme = lhs.scheme?.lowercased(), let host = lhs.host?.lowercased() else { return false }
        return scheme == rhs.scheme?.lowercased() && host == rhs.host?.lowercased()
            && port(lhs) == port(rhs)
    }

    private static func port(_ url: URL) -> Int? {
        url.port ?? ["http": 80, "https": 443][url.scheme?.lowercased() ?? ""]
    }
}
