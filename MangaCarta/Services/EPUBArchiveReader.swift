import Foundation

/// Synchronous package interpretation only. Importing and image decoding belong to the store.
struct EPUBArchiveReader: LocalArchiveReading {
    let package: EPUBPackage
    private let archive: ZIPLocalArchiveReader

    init(zip: ZipArchiveReader) throws {
        archive = ZIPLocalArchiveReader(reader: zip)
        package = try PackageParser(archive: archive).read()
    }
    static func recognizes(_ zip: ZipArchiveReader, source: URL) -> Bool {
        if let entry = zip.listEntries().first(where: { $0.name == "mimetype" }),
           entry.uncompressedSize <= 64, let data = try? zip.data(for: entry),
           String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) == "application/epub+zip" { return true }
        return source.pathExtension.lowercased() == "epub"
    }
    func entries() -> [LocalArchiveEntry] { archive.entries() }
    func data(for entry: LocalArchiveEntry) throws -> Data { try archive.data(for: entry) }
    func chapters() -> [LocalArchiveChapter] { [.init(name: "Root", pages: package.pages)] }
}

private final class PackageParser {
    private let archive: ZIPLocalArchiveReader
    private var byPath: [String: LocalArchiveEntry] = [:]
    private var manifest: [String: Item] = [:]
    private var manifestOrder: [Item] = []
    private var rasterPaths: Set<String> = []
    private var pageDocumentBytes: UInt64 = 0
    private static let opfNS = "http://www.idpf.org/2007/opf"
    private static let dcNS = "http://purl.org/dc/elements/1.1/"
    private static let xhtmlNS = "http://www.w3.org/1999/xhtml"
    private static let svgNS = "http://www.w3.org/2000/svg"
    private static let rasterTypes: Set<String> = ["image/jpeg", "image/png", "image/webp", "image/gif", "image/avif", "image/heic"]
    private struct Item {
        let id: String
        let location: Result<String, Error>
        let media: String
        let fallback: String?
        let properties: Set<String>
    }
    private struct Meta {
        let name: String
        let namespace: String?
        let attributes: [String: String]
        var text: String
    }
    init(archive: ZIPLocalArchiveReader) { self.archive = archive }

    func read() throws -> EPUBPackage {
        try indexEntries()
        try checkProtection()
        let opfPath = try findOPF()
        let opf = try parseOPF(at: opfPath)
        let (pages, skipped) = try collectSpinePages(opf.spine, metadata: opf.metadata)
        let cover = chooseCover(metadata: opf.metadata)
        return EPUBPackage(metadata: extractMetadata(opf.metadata, direction: opf.direction), pages: pages,
                           cover: cover, skippedPageCount: skipped)
    }

    private func indexEntries() throws {
        for entry in archive.entries() {
            // Swift String equality is canonically equivalent, so this also catches NFC collisions.
            let normalized = entry.path.precomposedStringWithCanonicalMapping
            guard byPath.updateValue(entry, forKey: normalized) == nil else { throw EPUBError.malformed("ambiguous entry name") }
        }
    }

    private func findOPF() throws -> String {
        var opfPath: String?
        try xml(entry("META-INF/container.xml"), maxBytes: 64 * 1024, start: { element in
            if element.name == "rootfile", element.namespace == "urn:oasis:names:tc:opendocument:xmlns:container",
               element.attributes["media-type"] == "application/oebps-package+xml", opfPath == nil {
                guard let path = element.attributes["full-path"] else { throw EPUBError.malformed("rootfile path") }
                opfPath = try self.resolve(path, relativeTo: "")
            }
        })
        guard let opfPath else { throw EPUBError.malformed("no package rootfile") }
        return opfPath
    }

    private struct ParsedOPF {
        let spine: [(String, Bool)]
        let metadata: [Meta]
        let direction: ReadingMode?
    }

    private func parseOPF(at opfPath: String) throws -> ParsedOPF {
        var spine: [(String, Bool)] = []
        var metadata: [Meta] = []
        var stack: [String] = []
        var capture: Meta?
        var direction: ReadingMode?
        var sawPackage = false, sawManifest = false, sawSpine = false
        try xml(entry(opfPath), maxBytes: 8 * 1024 * 1024, start: { element in
            let parent = stack.last
            if stack.isEmpty {
                guard element.name == "package", element.namespace == Self.opfNS else { throw EPUBError.malformed("package root") }
                sawPackage = true
            }
            if element.namespace == Self.opfNS {
                if element.name == "manifest", parent == "package" { sawManifest = true }
                if element.name == "spine", parent == "package" {
                    sawSpine = true
                    switch element.attributes["page-progression-direction"] {
                    case "rtl": direction = .rightToLeft
                    case "ltr": direction = .leftToRight
                    default: break
                    }
                }
                if element.name == "item", parent == "manifest" {
                    try self.indexManifestItem(element, relativeTo: opfPath)
                }
                if element.name == "itemref", parent == "spine" {
                    guard let id = element.attributes["idref"], !id.isEmpty else { throw EPUBError.malformed("spine idref") }
                    spine.append((id, element.attributes["linear"] != "no"))
                }
            }
            if parent == "metadata" {
                capture = Meta(name: element.name, namespace: element.namespace, attributes: element.attributes, text: "")
            }
            stack.append(element.name)
        }, text: { capture?.text += $0 }, end: { _ in
            if stack.count >= 2, stack[stack.count - 2] == "metadata", let value = capture {
                metadata.append(value); capture = nil
            }
            stack.removeLast()
        })
        guard sawPackage, sawManifest, sawSpine, !spine.isEmpty else { throw EPUBError.malformed("missing package structure") }
        return ParsedOPF(spine: spine, metadata: metadata, direction: direction)
    }

    private func indexManifestItem(_ element: XMLElementStart, relativeTo opfPath: String) throws {
        guard let id = element.attributes["id"], !id.isEmpty,
              let href = element.attributes["href"], let media = element.attributes["media-type"] else {
            throw EPUBError.malformed("manifest item")
        }
        let item = Item(id: id, location: Result { try self.resolve(href, relativeTo: opfPath) }, media: media,
                        fallback: element.attributes["fallback"],
                        properties: Set((element.attributes["properties"] ?? "").split(whereSeparator: \.isWhitespace).map(String.init)))
        guard manifest.updateValue(item, forKey: id) == nil else { throw EPUBError.malformed("duplicate manifest id") }
        manifestOrder.append(item)
    }

    private func collectSpinePages(_ spine: [(String, Bool)], metadata: [Meta]) throws -> ([LocalArchiveEntry], Int) {
        // One index for all document image references; never rescan the manifest per <img>.
        rasterPaths = Set(manifestOrder.compactMap { item in
            Self.rasterTypes.contains(item.media) ? try? item.location.get() : nil
        })
        let declared = metadata.contains {
            $0.name == "meta" && $0.namespace == Self.opfNS
                && $0.attributes["property"] == "rendition:layout" && trimmed($0.text) == "pre-paginated"
        }
        var seen: Set<String> = [], pages: [LocalArchiveEntry] = []
        var skipped = 0
        var outputBytes: UInt64 = 0
        for (id, linear) in spine {
            guard seen.insert(id).inserted else { throw EPUBError.malformed("duplicate spine reference") }
            guard manifest[id] != nil else { throw EPUBError.malformed("missing spine item") }
            if !linear { continue }
            guard pages.count + skipped < 10_000 else { throw EPUBError.tooLarge }
            if let page = try page(id: id) {
                guard page.uncompressedSize <= 512 * 1024 * 1024 - outputBytes else { throw EPUBError.tooLarge }
                outputBytes += page.uncompressedSize
                pages.append(page)
            } else {
                guard declared else { throw EPUBError.notFixedLayout }
                skipped += 1
            }
        }
        guard !pages.isEmpty, skipped <= pages.count else { throw EPUBError.notFixedLayout }
        return (pages, skipped)
    }

    private func chooseCover(metadata: [Meta]) -> LocalArchiveEntry? {
        let coverID = manifestOrder.first { $0.properties.contains("cover-image") }?.id
            ?? metadata.first { $0.name == "meta" && $0.namespace == Self.opfNS && $0.attributes["name"] == "cover" }?.attributes["content"]
        // A bad optional cover must not refuse the book. The importer validates its bytes later.
        return coverID.flatMap { manifest[$0] }.flatMap { item -> LocalArchiveEntry? in
            guard Self.rasterTypes.contains(item.media), let path = try? item.location.get() else { return nil }
            return byPath[path]
        }
    }

    private func entry(_ path: String) throws -> LocalArchiveEntry {
        guard let entry = byPath[path.precomposedStringWithCanonicalMapping], !entry.isDirectory else {
            throw EPUBError.malformed("missing entry: \(path)")
        }
        return entry
    }
    private func xml(_ entry: LocalArchiveEntry, maxBytes: Int,
                     start: @escaping (XMLElementStart) throws -> Void,
                     text: @escaping (String) -> Void = { _ in }, end: @escaping (String) -> Void = { _ in }) throws {
        guard entry.uncompressedSize <= maxBytes else { throw EPUBError.tooLarge }
        do {
            try UntrustedXML.parse(archive.data(for: entry), limits: .init(maxBytes: maxBytes), namespaces: true,
                                   start: start, text: text, end: end)
        } catch let error as UntrustedXMLError {
            switch error {
            case .tooLarge, .tooDeep: throw EPUBError.tooLarge
            default: throw EPUBError.malformed("unsafe or malformed XML")
            }
        }
    }

    private func checkProtection() throws {
        if byPath["META-INF/sinf.xml"] != nil || byPath["META-INF/license.lcpl"] != nil { throw EPUBError.protected }
        guard let encryption = byPath["META-INF/encryption.xml"] else { return }
        let allowed: Set<String> = ["http://www.idpf.org/2008/embedding", "http://ns.adobe.com/pdf/enc#RC"]
        var encryptedDepth: Int?
        var depth = 0
        var methodCount = 0
        var invalidResource = false
        var validRoot = false
        do {
            try xml(encryption, maxBytes: 4 * 1024 * 1024, start: { element in
                depth += 1
                if depth == 1 { validRoot = element.name == "encryption" }
                if element.name == "EncryptedData" {
                    guard encryptedDepth == nil, element.namespace == "http://www.w3.org/2001/04/xmlenc#" else { throw EPUBError.protected }
                    encryptedDepth = depth; methodCount = 0
                }
                if element.name == "EncryptionMethod" {
                    guard encryptedDepth != nil, element.namespace == "http://www.w3.org/2001/04/xmlenc#",
                          let algorithm = element.attributes["Algorithm"], allowed.contains(algorithm) else { throw EPUBError.protected }
                    methodCount += 1
                }
            }, end: { _ in
                if encryptedDepth == depth {
                    // An encrypted resource without a declared allowed algorithm is protected.
                    if methodCount != 1 { invalidResource = true }
                    encryptedDepth = nil
                }
                depth -= 1
            })
            guard validRoot, !invalidResource else { throw EPUBError.protected }
        } catch { throw EPUBError.protected }
    }

    private func resolve(_ href: String, relativeTo document: String) throws -> String {
        let raw = String(href.prefix { $0 != "#" && $0 != "?" })
        guard !raw.isEmpty, !raw.lowercased().contains("%2f"), !raw.lowercased().contains("%5c"),
              let decoded = raw.removingPercentEncoding else { throw EPUBError.malformed("encoded separator") }
        guard !decoded.hasPrefix("/"), !decoded.contains(":"), !decoded.contains("\\"), !decoded.contains("\0") else {
            throw EPUBError.externalPages
        }
        var parts = document.split(separator: "/").dropLast().map(String.init)
        for part in decoded.split(separator: "/") {
            if part == "." { continue }
            if part == ".." {
                guard !parts.isEmpty else { throw EPUBError.malformed("link leaves archive") }
                parts.removeLast()
            } else { parts.append(String(part)) }
        }
        guard !parts.isEmpty else { throw EPUBError.malformed("empty link") }
        return parts.joined(separator: "/").precomposedStringWithCanonicalMapping
    }

    private func page(id: String) throws -> LocalArchiveEntry? {
        var current = id
        var visited: Set<String> = []
        while true {
            guard visited.insert(current).inserted else { throw EPUBError.malformed("fallback cycle") }
            guard visited.count <= 64 else { throw EPUBError.tooLarge }
            guard let item = manifest[current] else { throw EPUBError.malformed("missing fallback") }
            // Even unsupported resources in a used fallback chain must have safe links.
            let path = try item.location.get()
            if Self.rasterTypes.contains(item.media) { return try entry(path) }
            if item.media == "application/xhtml+xml" || item.media == "image/svg+xml" { return try documentPage(item, path: path) }
            guard let fallback = item.fallback else { throw EPUBError.notFixedLayout }
            current = fallback
        }
    }

    private struct PageScope {
        let active: Bool
        let ignored: Bool
    }
    private func documentPage(_ item: Item, path documentPath: String) throws -> LocalArchiveEntry? {
        let document = try entry(documentPath)
        guard document.uncompressedSize <= 1024 * 1024,
              document.uncompressedSize <= 64 * 1024 * 1024 - pageDocumentBytes else { throw EPUBError.tooLarge }
        pageDocumentBytes += document.uncompressedSize
        var scopes: [PageScope] = []
        var pictures: Set<String> = []
        var visibleText = false, unsupported = false, validRoot = false
        let ignoredNames: Set<String> = ["title", "desc", "metadata", "style", "script"]
        let unsupportedNames: Set<String> = ["object", "iframe", "video", "audio", "canvas", "foreignObject"]
        let shapes: Set<String> = ["path", "rect", "circle", "ellipse", "line", "polyline", "polygon", "text", "use"]
        try xml(document, maxBytes: 1024 * 1024, start: { element in
            let name = element.name
            let svg = element.namespace == Self.svgNS
            let html = element.namespace == Self.xhtmlNS
            let parent = scopes.last
            if scopes.isEmpty {
                validRoot = (item.media == "image/svg+xml" && svg && name == "svg")
                    || (item.media == "application/xhtml+xml" && html && name == "html")
            }
            let active = parent?.active == true || (html && name == "body") || (scopes.isEmpty && svg && name == "svg")
            let style = (element.attributes["style"] ?? "").lowercased().filter { !$0.isWhitespace }
            let hidden = element.attributes["hidden"] != nil
                || style.split(separator: ";").contains { $0 == "display:none" || $0 == "display:none!important" }
            let ignored = parent?.ignored == true || hidden || ((html || svg) && ignoredNames.contains(name))
            scopes.append(PageScope(active: active, ignored: ignored))
            guard active else { return }
            if unsupportedNames.contains(name) || (svg && shapes.contains(name)) { unsupported = true }
            if (html && name == "img") || (svg && name == "image") {
                let href = html ? element.attributes["src"] : (element.attributes["href"] ?? element.attributes["xlink:href"])
                guard let href else { throw EPUBError.notFixedLayout }
                let path = try self.resolve(href, relativeTo: documentPath)
                guard self.rasterPaths.contains(path) else { throw EPUBError.malformed("picture is not in manifest") }
                pictures.insert(path)
            }
        }, text: { string in
            if scopes.last?.active == true, scopes.last?.ignored == false,
               !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { visibleText = true }
        }, end: { _ in scopes.removeLast() })
        guard validRoot, !unsupported, pictures.count <= 1 else { throw EPUBError.notFixedLayout }
        if let path = pictures.first {
            guard !visibleText else { throw EPUBError.notFixedLayout }
            return try entry(path)
        }
        return nil
    }

    private func extractMetadata(_ values: [Meta], direction: ReadingMode?) -> EPUBMetadata {
        func dc(_ name: String) -> [String] {
            values.filter { $0.namespace == Self.dcNS && $0.name == name }.compactMap { nonempty($0.text) }
        }
        let meta = values.filter { $0.namespace == Self.opfNS && $0.name == "meta" }
        var result = EPUBMetadata(title: dc("title").first, creators: dc("creator"), summary: dc("description").first,
                                  readingMode: direction)
        // Summarize each refinement group once. Repeated collection ids also do O(1) lookups.
        let grouped = Dictionary(grouping: meta) { $0.attributes["refines"] ?? "" }
        let refinementsByTarget = grouped.mapValues { refinements in
            (type: refinements.first { $0.attributes["property"] == "collection-type" }.flatMap { nonempty($0.text) },
             position: refinements.first { $0.attributes["property"] == "group-position" }.flatMap { nonempty($0.text) })
        }
        for collection in meta where collection.attributes["property"] == "belongs-to-collection" {
            guard let id = collection.attributes["id"] else { continue }
            let refinement = refinementsByTarget["#" + id]
            let type = refinement?.type
            let position = refinement?.position
            if type == "series" || (type == nil && position != nil), let series = nonempty(collection.text) {
                result.series = series; result.seriesPosition = position; break
            }
        }
        if result.series == nil {
            result.series = meta.first { $0.attributes["name"] == "calibre:series" }.flatMap { nonempty($0.attributes["content"] ?? "") }
            result.seriesPosition = meta.first { $0.attributes["name"] == "calibre:series_index" }
                .flatMap { nonempty($0.attributes["content"] ?? "") }
        }
        return result
    }
}

private func trimmed(_ string: String) -> String { string.trimmingCharacters(in: .whitespacesAndNewlines) }
private func nonempty(_ string: String) -> String? { let value = trimmed(string); return value.isEmpty ? nil : value }
