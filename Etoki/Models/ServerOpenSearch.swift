import Foundation

struct ServerOpenSearch: Codable, Equatable, Sendable {
    let template: String

    static func parse(_ data: Data) throws -> ServerOpenSearch {
        guard data.count <= OPDSFeedParser.maximumBytes,
              let text = String(data: data, encoding: .utf8),
              !text.localizedCaseInsensitiveContains("<!DOCTYPE"),
              !text.localizedCaseInsensitiveContains("<!ENTITY") else { throw OPDSFeedError.notOPDS }
        let delegate = OpenSearchDelegate()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse(), let template = delegate.template else { throw OPDSFeedError.notOPDS }
        let search = ServerOpenSearch(template: template)
        _ = try search.url(query: "test", relativeTo: URL(string: "https://validation.invalid/")!)
        return search
    }

    func url(query: String, relativeTo base: URL) throws -> URL {
        let regex = try NSRegularExpression(pattern: "\\{([^{}]+)\\}")
        var expanded = template
        let matches = regex.matches(in: template, range: NSRange(template.startIndex..., in: template))
        guard matches.contains(where: { Range($0.range, in: template).map { template[$0] == "{searchTerms}" } == true })
        else { throw OPDSFeedError.notOPDS }
        for match in matches.reversed() {
            guard let range = Range(match.range, in: expanded), let variable = Range(match.range(at: 1), in: template)
            else { throw OPDSFeedError.notOPDS }
            let name = String(template[variable])
            let value: String
            if name == "searchTerms" {
                value = query.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
            } else if name == "key" { continue }
            else if name.hasSuffix("?") { value = "" }
            else { throw OPDSFeedError.notOPDS }
            expanded.replaceSubrange(range, with: value)
        }
        guard let url = URL(string: expanded, relativeTo: base)?.absoluteURL else { throw OPDSFeedError.notOPDS }
        return url
    }
}

private final class OpenSearchDelegate: NSObject, XMLParserDelegate {
    private var depth = 0
    private(set) var template: String?
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String]) {
        depth += 1
        guard depth <= OPDSFeedParser.maximumDepth,
              depth != 1 || name == "OpenSearchDescription" && namespaceURI == "http://a9.com/-/spec/opensearch/1.1/"
        else { parser.abortParsing(); return }
        if depth == 2, name == "Url", namespaceURI == "http://a9.com/-/spec/opensearch/1.1/",
           attributes["type"]?.split(separator: ";").first == "application/atom+xml",
           attributes["rel"] == nil || attributes["rel"] == "results", template == nil {
            template = attributes["template"]
        }
    }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        depth -= 1
    }
}
