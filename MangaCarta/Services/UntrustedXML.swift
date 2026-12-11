import Foundation

/// Limits apply before decoding and while streaming; no XML tree or external resource is loaded.
enum UntrustedXMLError: Error, Equatable { case tooLarge, tooDeep, forbiddenEntity, malformed }

struct XMLElementStart {
    let name: String
    let namespace: String?
    let attributes: [String: String]
}

enum UntrustedXML {
    struct Limits {
        var maxBytes: Int
        var maxDepth = 128
        var maxElements = 200_000
    }

    static func parse(_ data: Data, limits: Limits, namespaces: Bool,
                      start: @escaping (XMLElementStart) throws -> Void,
                      text: @escaping (String) -> Void,
                      end: @escaping (String) -> Void) throws {
        guard data.count <= limits.maxBytes else { throw UntrustedXMLError.tooLarge }
        let delegate = Delegate(limits: limits, start: start, text: text, end: end)
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = namespaces
        parser.shouldResolveExternalEntities = false
        parser.externalEntityResolvingPolicy = .never
        parser.delegate = delegate
        let parsed = parser.parse()
        if let error = delegate.error { throw error }
        guard parsed else { throw UntrustedXMLError.malformed }
    }

    private final class Delegate: NSObject, XMLParserDelegate {
        let limits: Limits
        let start: (XMLElementStart) throws -> Void
        let text: (String) -> Void
        let end: (String) -> Void
        var depth = 0
        var elements = 0
        var error: Error?

        init(limits: Limits, start: @escaping (XMLElementStart) throws -> Void,
             text: @escaping (String) -> Void, end: @escaping (String) -> Void) {
            self.limits = limits; self.start = start; self.text = text; self.end = end
        }
        func fail(_ error: Error, parser: XMLParser) {
            if self.error == nil { self.error = error }
            parser.abortParsing()
        }
        func parser(_ parser: XMLParser, foundInternalEntityDeclarationWithName name: String, value: String?) {
            fail(UntrustedXMLError.forbiddenEntity, parser: parser)
        }
        func parser(_ parser: XMLParser, resolveExternalEntityName name: String, systemID: String?) -> Data? { nil }
        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                    qualifiedName qName: String?, attributes: [String: String]) {
            guard error == nil else { return }
            depth += 1; elements += 1
            guard depth <= limits.maxDepth else { fail(UntrustedXMLError.tooDeep, parser: parser); return }
            guard elements <= limits.maxElements else { fail(UntrustedXMLError.tooLarge, parser: parser); return }
            do { try start(XMLElementStart(name: name, namespace: namespaceURI, attributes: attributes)) }
            catch { fail(error, parser: parser) }
        }
        func parser(_ parser: XMLParser, foundCharacters string: String) { if error == nil { text(string) } }
        func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
            if error == nil { text(String(decoding: CDATABlock, as: UTF8.self)) }
        }
        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName qName: String?) {
            if error == nil { end(name); depth -= 1 }
        }
    }
}
