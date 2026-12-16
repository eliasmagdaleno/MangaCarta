import Foundation
import Testing
@testable import MangaCarta

struct EPUBPackageTests {
    private func read(_ opf: String, extra: [EPUBFixture.Member] = []) throws -> EPUBArchiveReader {
        try EPUBArchiveReader(zip: ZipArchiveReader(data: EPUBFixture.archive(EPUBFixture.members(opf: opf, extra: extra))))
    }
    private let pictureItem = "<item id='pic' href='images/p.png' media-type='image/png'/>"
    private var picture: EPUBFixture.Member { .init("OPS/images/p.png", data: EPUBFixture.picture()) }

    @Test func spineOrderWinsOverZIPOrder() throws {
        let reader = try read(EPUBFixture.opf(manifest: pictureItem + "<item id='other' href='b.png' media-type='image/png'/>",
                                            spine: "<itemref idref='other'/><itemref idref='pic'/>"),
                              extra: [picture, .init("OPS/b.png", data: EPUBFixture.picture())])
        #expect(reader.package.pages.map(\.path) == ["OPS/b.png", "OPS/images/p.png"])
        #expect(reader.chapters() == [.init(name: "Root", pages: reader.package.pages)])
        #expect(try reader.data(for: reader.package.pages[0]) == EPUBFixture.picture())
    }

    @Test(arguments: [EPUBFixture.img,
                      "<svg xmlns='http://www.w3.org/2000/svg'><title>Cover</title><image xlink:href='images/p.png'/></svg>",
                      "<div style='display:none;'>.</div>" + EPUBFixture.img,
                      EPUBFixture.img + "<div>" + EPUBFixture.img + "</div>"])
    func acceptsRealToolPageShapes(body: String) throws {
        #expect(try EPUBFixture.book(documents: [EPUBFixture.xhtml(body)]).package.pages.count == 1)
    }

    @Test func acceptsStandaloneSVGPage() throws {
        let reader = try read(EPUBFixture.opf(manifest: pictureItem + "<item id='svg' href='p.svg' media-type='image/svg+xml'/>", spine: "<itemref idref='svg'/>"),
                              extra: [picture, .init("OPS/p.svg", "<svg xmlns='http://www.w3.org/2000/svg'><desc>Cover</desc><image href='images/p.png'/></svg>")])
        #expect(reader.package.pages.map(\.path) == [picture.name])
    }

    @Test func repeatedPicturesUseManifestPathIndex() throws {
        let unused = (0..<2000).map { "<item id='unused\($0)' href='unused\($0).png' media-type='image/png'/>" }.joined()
        let documents = "<item id='d' href='p.xhtml' media-type='application/xhtml+xml'/>"
        let body = String(repeating: EPUBFixture.img, count: 2000)
        let reader = try read(EPUBFixture.opf(manifest: unused + documents + pictureItem, spine: "<itemref idref='d'/>"),
                              extra: [picture, .init("OPS/p.xhtml", EPUBFixture.xhtml(body))])
        #expect(reader.package.pages.map(\.path) == [picture.name])
        #expect(reader.package.skippedPageCount == 0)
    }

    @Test(arguments: [false, true])
    func collectionRefinementsAreIndexedByTarget(sharedTarget: Bool) throws {
        let collections = (0..<2000).map { "<meta property='belongs-to-collection' id='c\(sharedTarget ? 0 : $0)'>Set \($0)</meta>" }.joined()
        let sets = (0..<2000).map { "<meta refines='#c\(sharedTarget ? 0 : $0)' property='collection-type'>set</meta>" }.joined()
        let final = "<meta property='belongs-to-collection' id='chosen'>Chosen series</meta>"
            + "<meta refines='#chosen' property='collection-type'>series</meta>"
            + "<meta refines='#chosen' property='group-position'>4</meta>"
        let metadata = try read(EPUBFixture.opf(manifest: pictureItem, spine: "<itemref idref='pic'/>", metadata: collections + sets + final), extra: [picture]).package.metadata
        #expect(metadata.series == "Chosen series")
        #expect(metadata.seriesPosition == "4")
    }

    @Test(arguments: [64, 65])
    func fallbackTraversalHasBoundedSteps(itemCount: Int) throws {
        let chain = (0..<(itemCount - 1)).map {
            "<item id='a\($0)' href='unused\($0)' media-type='application/octet-stream' "
                + "fallback='\($0 == itemCount - 2 ? "pic" : "a" + String($0 + 1))'/>"
        }.joined()
        let opf = EPUBFixture.opf(manifest: chain + pictureItem, spine: "<itemref idref='a0'/>")
        if itemCount == 64 {
            #expect(try read(opf, extra: [picture]).package.pages.map(\.path) == [picture.name])
        } else {
            #expect(throws: EPUBError.tooLarge) { try read(opf, extra: [picture]) }
        }
    }

    @Test(arguments: ["https://example.test/a", "file:///tmp/a", "data:application/octet-stream,AA==", "../../escape"])
    func unusedInvalidManifestLinksDoNotRefuseBook(href: String) throws {
        let unused = "<item id='font' href='\(href)' media-type='font/woff'/>"
            + "<item id='audio' href='\(href)' media-type='audio/mpeg'/>"
            + "<item id='cover' href='\(href)' media-type='image/png' properties='cover-image'/>"
        let reader = try read(EPUBFixture.opf(manifest: unused + pictureItem, spine: "<itemref idref='pic'/><itemref idref='audio' linear='no'/>"), extra: [picture])
        #expect(reader.package.pages.map(\.path) == [picture.name])
        #expect(reader.package.cover == nil)
    }

    @Test(arguments: [false, true])
    func invalidManifestLinkIsRefusedWhenUsed(inFallback: Bool) {
        let remote = "<item id='remote' href='https://example.test/p.png' media-type='image/png'/>"
        let first = inFallback ? "<item id='first' href='local.bin' media-type='application/octet-stream' fallback='remote'/>" : ""
        let id = inFallback ? "first" : "remote"
        #expect(throws: EPUBError.externalPages) { try read(EPUBFixture.opf(manifest: first + remote + pictureItem, spine: "<itemref idref='\(id)'/>"), extra: [picture]) }
    }

    @Test func undeclaredPictureIsNotInManifestPathIndex() {
        #expect(throws: EPUBError.malformed("picture is not in manifest")) {
            try EPUBFixture.book(documents: [EPUBFixture.xhtml("<img src='undeclared.png'/>")],
                                 extra: [.init("OPS/undeclared.png", data: EPUBFixture.picture())])
        }
    }

    @Test func invalidLinkInUnsupportedFallbackItemIsRefused() {
        let remote = "<item id='remote' href='https://example.test/data.bin' media-type='application/octet-stream' fallback='pic'/>"
        #expect(throws: EPUBError.externalPages) { try read(EPUBFixture.opf(manifest: remote + pictureItem, spine: "<itemref idref='remote'/>"), extra: [picture]) }
    }

    @Test func resolvesFallbackToPicture() throws {
        let reader = try read(EPUBFixture.opf(
            manifest: pictureItem + "<item id='a' href='a.bin' media-type='application/octet-stream' fallback='pic'/>",
            spine: "<itemref idref='a'/>"), extra: [picture])
        #expect(reader.package.pages.map(\.path) == [picture.name])
    }

    @Test func fallbackCycleIsRefused() {
        #expect(throws: EPUBError.malformed("fallback cycle")) {
            try read(EPUBFixture.opf(manifest: "<item id='a' href='a' media-type='x' fallback='b'/><item id='b' href='b' media-type='x' fallback='a'/>", spine: "<itemref idref='a'/>"))
        }
    }

    @Test(arguments: ["object", "iframe", "video", "audio", "canvas", "foreignObject", "path", "rect", "circle", "ellipse", "line", "polyline", "polygon", "text", "use"])
    func unsupportedContentIsNeverDropped(name: String) {
        let svg = "<svg xmlns='http://www.w3.org/2000/svg'><\(name)/></svg>"
        #expect(throws: EPUBError.notFixedLayout) { try EPUBFixture.book(documents: [EPUBFixture.xhtml(EPUBFixture.img + svg)]) }
    }

    @Test func textExclusionsAndCDATA() throws {
        let body = "<div hidden='hidden'>hidden text</div><div style='DISPLAY : NONE !important'>.</div>"
            + "<style>body { color: red }</style><script>ignored</script>"
            + "<svg xmlns='http://www.w3.org/2000/svg'><metadata>ignored</metadata><desc>ignored</desc></svg>" + EPUBFixture.img
        #expect(try EPUBFixture.book(documents: [EPUBFixture.xhtml(body)]).package.pages.count == 1)
        #expect(throws: EPUBError.notFixedLayout) { try EPUBFixture.book(documents: [EPUBFixture.xhtml(EPUBFixture.img + "<![CDATA[caption]]>")]) }
    }

    @Test(arguments: [true, false], ["", "text", EPUBFixture.img, EPUBFixture.img + "caption",
        EPUBFixture.img + "<img src='other.png'/>", "<canvas/>", "<svg xmlns='http://www.w3.org/2000/svg'><rect/></svg>"])
    func pageRuleTable(declared: Bool, body: String) throws {
        let documents = [EPUBFixture.xhtml(EPUBFixture.img), EPUBFixture.xhtml(body)]
        if body == EPUBFixture.img || (declared && (body.isEmpty || body == "text")) {
            let package = try EPUBFixture.book(documents: documents, declared: declared).package
            #expect(package.pages.count == (body == EPUBFixture.img ? 2 : 1))
        } else {
            #expect(throws: EPUBError.notFixedLayout) { try EPUBFixture.book(documents: documents, declared: declared) }
        }
    }

    @Test func declaredBookSkipsAndCountsTextPages() throws {
        let package = try EPUBFixture.book(documents: [EPUBFixture.xhtml("a text page"), EPUBFixture.xhtml(EPUBFixture.img)]).package
        #expect(package.skippedPageCount == 1)
        #expect(package.pages.count == 1)
    }

    @Test func mostlySkippedBookIsRefused() {
        #expect(throws: EPUBError.notFixedLayout) { try EPUBFixture.book(documents: [EPUBFixture.xhtml(""), EPUBFixture.xhtml("text"), EPUBFixture.xhtml(EPUBFixture.img)]) }
        #expect(throws: EPUBError.notFixedLayout) { try EPUBFixture.book(documents: [EPUBFixture.xhtml("")]) }
    }

    @Test func nonLinearItemsAreNotPages() throws {
        let reader = try read(EPUBFixture.opf(
            manifest: pictureItem + "<item id='unused' href='missing.xhtml' media-type='application/xhtml+xml'/>",
            spine: "<itemref idref='unused' linear='no'/><itemref idref='pic'/>"), extra: [picture])
        #expect(reader.package.pages.count == 1)
    }

    @Test(arguments: ["../../out.png", "%2e%2e/%2e%2e/out.png", "images%2Fp.png", "/x", "images\\p.png", "images/&#0;p.png"])
    func linksCannotLeaveTheArchive(href: String) {
        #expect(throws: EPUBError.self) {
            try EPUBFixture.book(documents: [EPUBFixture.xhtml("<img src='\(href)'/>")],
                                 extra: [.init("out.png", data: EPUBFixture.picture())],
                                 extraItems: "<item id='root' href='../out.png' media-type='image/png'/>")
        }
    }

    @Test func percentEncodedAndUnicodeNamesResolve() throws {
        let reader = try read(EPUBFixture.opf(manifest: "<item id='pic' href='images/caf%C3%A9%20p.png?q#f' media-type='image/png'/>", spine: "<itemref idref='pic'/>"),
                              extra: [.init("OPS/images/cafe\u{301} p.png", data: EPUBFixture.picture())])
        #expect(reader.package.pages.count == 1)
        let internalLink = "<img src='../OPS/images/p.png'/>"
        #expect(try EPUBFixture.book(documents: [EPUBFixture.xhtml(internalLink)]).package.pages.count == 1)
    }

    @Test func duplicateNormalizedNamesAreRefused() {
        #expect(throws: EPUBError.self) {
            try read(EPUBFixture.opf(manifest: pictureItem, spine: "<itemref idref='pic'/>"), extra: [picture, .init("caf\u{e9}", ""), .init("cafe\u{301}", "")])
        }
    }

    @Test(arguments: ["https://example.test/p.png", "//host/p.png", "file:///tmp/p.png", "data:image/png;base64,AA==", "%64ata:image/png;base64,AA=="])
    func remoteAndFileImagesAreRefused(href: String) {
        #expect(throws: EPUBError.externalPages) { try EPUBFixture.book(documents: [EPUBFixture.xhtml("<img src='\(href)'/>")]) }
    }

    @Test(arguments: [EPUBFixture.Member("META-INF/encryption.xml",
        "<encryption xmlns='urn:oasis:names:tc:opendocument:xmlns:container'>"
        + "<EncryptedData xmlns='http://www.w3.org/2001/04/xmlenc#'>"
        + "<EncryptionMethod Algorithm='http://www.w3.org/2001/04/xmlenc#aes256-cbc'/></EncryptedData></encryption>"),
        .init("META-INF/encryption.xml", "<broken>"),
        .init("META-INF/encryption.xml",
              "<encryption><EncryptedData xmlns='http://www.w3.org/2001/04/xmlenc#'/>"
              + "<EncryptedData xmlns='http://www.w3.org/2001/04/xmlenc#'>"
              + "<EncryptionMethod Algorithm='http://www.idpf.org/2008/embedding'/></EncryptedData></encryption>"),
        .init("META-INF/encryption.xml", "<wrong/>"), .init("META-INF/sinf.xml", ""), .init("META-INF/license.lcpl", "")])
    func protectedBooksAreRefused(member: EPUBFixture.Member) {
        #expect(throws: EPUBError.protected) { try read(EPUBFixture.opf(manifest: pictureItem, spine: "<itemref idref='pic'/>"), extra: [picture, member]) }
    }

    @Test(arguments: ["http://www.idpf.org/2008/embedding", "http://ns.adobe.com/pdf/enc#RC"])
    func obfuscatedFontsAreAllowed(algorithm: String) throws {
        let encryption = "<encryption><EncryptedData xmlns='http://www.w3.org/2001/04/xmlenc#'><EncryptionMethod Algorithm='\(algorithm)'/></EncryptedData></encryption>"
        #expect(try read(EPUBFixture.opf(manifest: pictureItem, spine: "<itemref idref='pic'/>"), extra: [picture, .init("META-INF/encryption.xml", encryption)]).package.pages.count == 1)
    }

    @Test func rightsFileAloneIsAllowed() throws {
        #expect(try read(EPUBFixture.opf(manifest: pictureItem, spine: "<itemref idref='pic'/>"), extra: [picture, .init("META-INF/rights.xml", "anything")]).package.pages.count == 1)
    }

    @Test func duplicateSpineReferenceIsRefused() {
        #expect(throws: EPUBError.self) { try read(EPUBFixture.opf(manifest: pictureItem, spine: "<itemref idref='pic'/><itemref idref='pic'/>"), extra: [picture]) }
    }

    @Test func repeatedImageCountsTowardTheBudgetPerPage() {
        let manifest = (0..<5).map { "<item id='p\($0)' href='images/p.png' media-type='image/png'/>" }.joined()
        let spine = (0..<5).map { "<itemref idref='p\($0)'/>" }.joined()
        #expect(throws: EPUBError.tooLarge) {
            try read(EPUBFixture.opf(manifest: manifest, spine: spine), extra: [.init("OPS/images/p.png", data: EPUBFixture.picture(), declaredSize: 128 * 1024 * 1024)])
        }
    }

    @Test func pageCountLimit() {
        let manifest = (0..<10_001).map { "<item id='p\($0)' href='images/p.png' media-type='image/png'/>" }.joined()
        let spine = (0..<10_001).map { "<itemref idref='p\($0)'/>" }.joined()
        #expect(throws: EPUBError.tooLarge) { try read(EPUBFixture.opf(manifest: manifest, spine: spine), extra: [picture]) }
    }

    static let xmlSizeCases: [(String, Int)] = [
        ("META-INF/container.xml", 64 * 1024), ("OPS/book.opf", 8 * 1024 * 1024),
        ("META-INF/encryption.xml", 4 * 1024 * 1024), ("OPS/p0.xhtml", 1024 * 1024)
    ]
    @Test(arguments: xmlSizeCases)
    func xmlLimitsAreEnforcedBeforeDecoding(target: (String, Int)) {
        let opf = EPUBFixture.opf(manifest: pictureItem + "<item id='d' href='p0.xhtml' media-type='application/xhtml+xml'/>", spine: "<itemref idref='d'/>")
        var members = EPUBFixture.members(opf: opf, extra: [picture, .init("OPS/p0.xhtml", EPUBFixture.xhtml(EPUBFixture.img))])
        members.removeAll { $0.name == target.0 }
        if target.0 == "META-INF/encryption.xml" {
            members.append(.init(target.0, "<encryption>" + String(repeating: " ", count: target.1) + "</encryption>"))
        } else {
            members.append(.init(target.0, data: Data([0]), declaredSize: UInt32(target.1 + 1)))
        }
        #expect(throws: EPUBError.self) { try EPUBArchiveReader(zip: ZipArchiveReader(data: EPUBFixture.archive(members))) }
    }

    @Test func totalPageDocumentBudget() {
        let manifest = (0..<65).map { "<item id='p\($0)' href='shared.xhtml' media-type='application/xhtml+xml'/>" }.joined() + pictureItem
        let spine = (0..<65).map { "<itemref idref='p\($0)'/>" }.joined()
        let prefix = EPUBFixture.xhtml(EPUBFixture.img)
        let xml = prefix + String(repeating: " ", count: 1024 * 1024 - prefix.utf8.count)
        let docs = [EPUBFixture.Member("OPS/shared.xhtml", xml)]
        #expect(throws: EPUBError.tooLarge) { try read(EPUBFixture.opf(manifest: manifest, spine: spine), extra: [picture] + docs) }
    }

    @Test(arguments: ["rtl", "ltr", "default"])
    func seriesPositionAndDirection(direction: String) throws {
        let metadata = "<dc:title> Title </dc:title><dc:creator>A</dc:creator><dc:creator>B</dc:creator>"
            + "<dc:description>Summary</dc:description><meta property='belongs-to-collection' id='s'>Series</meta>"
            + "<meta refines='#s' property='collection-type'>series</meta><meta refines='#s' property='group-position'>3.5</meta>"
        let result = try read(EPUBFixture.opf(
            manifest: pictureItem, spine: "<itemref idref='pic'/>", metadata: metadata,
            direction: "page-progression-direction='\(direction)'"), extra: [picture]).package.metadata
        #expect(result.title == "Title")
        #expect(result.creators == ["A", "B"])
        #expect(result.summary == "Summary")
        #expect(result.series == "Series")
        #expect(result.seriesPosition == "3.5")
        #expect(result.readingMode == (direction == "rtl" ? .rightToLeft : direction == "ltr" ? .leftToRight : nil))
    }

    @Test(arguments: ["", "series", "set"])
    func collectionTypeAndCalibreFallback(type: String) throws {
        let metadata = "<meta property='belongs-to-collection' id='s'>Collection</meta>"
            + "<meta refines='#s' property='group-position'>2</meta>"
            + (type.isEmpty ? "" : "<meta refines='#s' property='collection-type'>\(type)</meta>")
            + "<meta name='calibre:series' content='Calibre'/><meta name='calibre:series_index' content='7'/>"
        let result = try read(EPUBFixture.opf(manifest: pictureItem, spine: "<itemref idref='pic'/>", metadata: metadata), extra: [picture]).package.metadata
        #expect(result.series == (type == "set" ? "Calibre" : "Collection"))
        #expect(result.seriesPosition == (type == "set" ? "7" : "2"))
    }

    @Test func coverSelection() throws {
        let manifest = pictureItem + "<item id='front' href='front.png' media-type='image/png' properties='cover-image'/>"
        let package = try read(EPUBFixture.opf(
            manifest: manifest, spine: "<itemref idref='pic'/>", metadata: "<meta name='cover' content='pic'/>"),
            extra: [picture, .init("OPS/front.png", data: EPUBFixture.picture())]).package
        #expect(package.cover?.path == "OPS/front.png")
        #expect(try read(EPUBFixture.opf(manifest: pictureItem, spine: "<itemref idref='pic'/>", metadata: "<meta name='cover' content='pic'/>"), extra: [picture]).package.cover?.path == picture.name)
    }

    @Test func recognizesByMimetypeThenExtension() throws {
        let zip = try ZipArchiveReader(data: EPUBFixture.archive([.init("mimetype", " application/epub+zip\n")]))
        #expect(EPUBArchiveReader.recognizes(zip, source: URL(fileURLWithPath: "book.zip")))
        let empty = try ZipArchiveReader(data: EPUBFixture.archive([]))
        #expect(EPUBArchiveReader.recognizes(empty, source: URL(fileURLWithPath: "book.EPUB")))
    }

    @Test func cbzWithMetaInfIsNotAnEPUB() throws {
        let zip = try ZipArchiveReader(data: EPUBFixture.archive([.init("META-INF/container.xml", "anything")]))
        #expect(!EPUBArchiveReader.recognizes(zip, source: URL(fileURLWithPath: "book.cbz")))
    }
}
