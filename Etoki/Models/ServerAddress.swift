import Foundation

enum ServerAddress {
    /// One provisional scheme rule; explicit HTTPS is never downgraded.
    static func normalized(_ text: String) throws -> URL {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("\\"),
              trimmed.unicodeScalars.allSatisfy({ $0.value > 32 && $0.value != 127 }) else { throw ServerError.invalidURL }
        let explicit = trimmed.contains("://")
        guard let provisional = URL(string: explicit ? trimmed : "https://" + trimmed),
              let host = provisional.host, !host.isEmpty else { throw ServerError.invalidURL }
        var components = URLComponents(url: provisional, resolvingAgainstBaseURL: true)
        let scheme = components?.scheme?.lowercased()
        components?.scheme = scheme
        if !explicit { components?.scheme = ServerRequestPolicy.isLAN(host) ? "http" : "https" }
        guard let url = components?.url, url.fragment == nil else { throw ServerError.invalidURL }
        let record = ServerRecord(name: "", catalogURL: url, allowsCleartext: url.scheme == "http")
        try ServerRequestPolicy.validate(url, record: record)
        return url
    }

    static func candidates(_ url: URL) -> [URL] {
        var components = URLComponents(url: url, resolvingAgainstBaseURL: true)!
        components.query = nil
        let base = components.url!
        let choices = [url, base.appendingPathComponent("opds/v1.2/catalog"), base.appendingPathComponent("api/opds")]
        var seen: Set<URL> = []
        return choices.filter { seen.insert($0).inserted }
    }

    static func separatingKey(_ url: URL) -> (url: URL, key: String?) {
        var parts = URLComponents(url: url, resolvingAgainstBaseURL: true)!
        var segments = parts.path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        var key: String?
        if let api = segments.indices.first(where: { index in
            segments[index] == "api" && index + 2 < segments.count && segments[index + 1] == "opds"
        }), !segments[api + 2].isEmpty, segments[api + 2] != "{key}" {
            key = segments[api + 2]
            segments[api + 2] = "{key}"
            parts.path = segments.joined(separator: "/")
        }
        if var items = parts.queryItems {
            for index in items.indices where items[index].name.lowercased() == "apikey" {
                if let value = items[index].value, value != "{key}" { key = key ?? value; items[index].value = "{key}" }
            }
            parts.queryItems = items
        }
        return (parts.url!, key)
    }
}
