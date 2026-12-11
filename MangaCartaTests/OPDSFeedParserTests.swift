import Foundation
import Testing
@testable import MangaCarta

enum OPDSFixture {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("__Fixtures__/opds")

    static func data(_ path: String) throws -> Data {
        try Data(contentsOf: root.appendingPathComponent(path))
    }

    static func feed(_ path: String) throws -> OPDSFeed {
        try OPDSFeedParser.parse(data(path))
    }
}

@Suite struct OPDSFeedParserTests {
    private static let atom = "xmlns=\"http://www.w3.org/2005/Atom\""

    // MARK: Recorded servers

    @Test func parsesKomgaRootCatalog() throws {
        let feed = try OPDSFixture.feed("komga/root.xml")
        #expect(feed.title == "Komga OPDS catalog")
        #expect(feed.links.map(\.rel) == ["self", "start", "search", "alternate"])
        #expect(feed.link(rel: "search")?.href == "http://127.0.0.1:25600/opds/v1.2/search")
        #expect(feed.entries.map(\.title) == [
            "Keep Reading", "On Deck", "All series", "Latest series", "Latest books", "All libraries",
            "All collections", "All read lists", "All publishers",
        ])
        // Komga 1.30.3 offers "Latest series" as a navigation entry, not as a `sort/new` link.
        #expect(feed.link(rel: "http://opds-spec.org/sort/new") == nil)
        #expect(feed.entries[3].links == [OPDSLink(
            rel: "subsection", type: "application/atom+xml;profile=opds-catalog;kind=navigation",
            href: "http://127.0.0.1:25600/opds/v1.2/series/latest", title: nil)])
    }

    @Test func parsesPSEStreamLinks() throws {
        let feed = try OPDSFixture.feed("komga/series.xml")
        #expect(feed.title == "Paper Lanterns")
        #expect(feed.entries.map(\.title) == ["Lantern 1", "Lantern 2", "Lantern Notes"])
        #expect(feed.entries.map(\.stream) == [
            OPDSStreamLink(hrefTemplate: "http://127.0.0.1:25600/opds/v1.2/books/0SFW2MTKTSZR8/pages/{pageNumber}", count: 3),
            OPDSStreamLink(hrefTemplate: "http://127.0.0.1:25600/opds/v1.2/books/0SFW2MTKPSV2Q/pages/{pageNumber}", count: 4),
            nil,
        ])
        #expect(feed.entries.map(\.isStreamable) == [true, true, false])
        #expect(feed.entries.map { $0.links.count } == [3, 3, 3])
        #expect(feed.entries[0].summary == "cbz - 1.1 KiB<br/><br/>Original test pages & nothing else.")
        #expect(feed.entries[0].authors == ["MangaCarta Fixtures"])
    }

    @Test func parsesKomgaPagination() throws {
        let first = try OPDSFixture.feed("komga/latest-series-page-1.xml")
        let second = try OPDSFixture.feed("komga/latest-series-page-2.xml")
        #expect(first.entries.count == 20)
        #expect(first.link(rel: "next")?.href == "http://127.0.0.1:25600/opds/v1.2/series/latest?page=1")
        #expect(second.entries.count == 2)
        #expect(second.link(rel: "next") == nil)
    }

    @Test func parsesSuwayomiRootCatalog() throws {
        let feed = try OPDSFixture.feed("suwayomi/root.xml")
        #expect(feed.title == "Suwayomi OPDS Catalog")
        #expect(feed.link(rel: "search")?.href == "/api/opds/v1.2/search?lang=en")
        #expect(feed.entries.map(\.title) == [
            "All Series", "Sources", "Categories", "Genres", "Status", "Languages", "Explore",
            "Library Update History", "History",
        ])
    }

    /// Suwayomi's `opdsSkipChapterMetadataFeed` setting puts the stream in the series feed.
    @Test func suwayomiSeriesBooksCarryPSE() throws {
        let feed = try OPDSFixture.feed("suwayomi/series-direct.xml")
        #expect(feed.entries.map { $0.stream?.count } == [5, 4, 3])
        #expect(feed.entries.allSatisfy { $0.isStreamable && $0.detailHref == nil })
    }

    @Test func suwayomiDefaultBooksStreamThroughTheirDetailFeed() throws {
        let series = try OPDSFixture.feed("suwayomi/series.xml")
        #expect(series.entries.count == 3)
        #expect(series.entries.allSatisfy { !$0.isStreamable })
        #expect(series.entries.map(\.detailHref) == [3, 2, 1].map {
            "/api/opds/v1.2/series/1/chapter/\($0)/metadata?lang=en"
        })

        let listed = try #require(series.entries.last)
        let book = listed.adoptingStream(from: try OPDSFixture.feed("suwayomi/book-detail.xml"))
        #expect(book.stream == OPDSStreamLink(
            hrefTemplate: "/api/v1/manga/1/chapter/1/page/{pageNumber}?updateProgress=true&opds=true", count: 3))
        #expect(book.isStreamable)
        #expect(book.detailHref == nil)
        #expect(book.id == listed.id)
        #expect(book.links == listed.links)
    }

    @Test func aStreamIsAdoptedOnlyFromAOneBookFeed() throws {
        let listed = try #require(try OPDSFixture.feed("suwayomi/series.xml").entries.last)
        #expect(listed.adoptingStream(from: try OPDSFixture.feed("suwayomi/series-direct.xml")) == listed)
        #expect(listed.adoptingStream(from: try OPDSFixture.feed("suwayomi/search-result.xml")) == listed)
    }

    @Test(arguments: ["suwayomi/library-series.xml", "komga/latest-series-page-1.xml", "kavita/library.xml", "komga/root.xml"])
    func foldersAndSeriesAreNotBooksWithDetails(_ file: String) throws {
        let feed = try OPDSFixture.feed(file)
        #expect(!feed.entries.isEmpty)
        #expect(feed.entries.allSatisfy { $0.detailHref == nil && !$0.isStreamable })
    }

    @Test func parsesKavitaRootAndSeries() throws {
        let root = try OPDSFixture.feed("kavita/root.xml")
        #expect(root.title == "Kavita")
        #expect(root.entries.map(\.title) == [
            "On Deck", "Recently Updated", "Recently Added", "Reading Lists", "Want to Read", "All Libraries",
            "All Collections",
        ])
        #expect(root.link(rel: "start")?.href == "/api/opds/TESTKEY0000")

        // Kavita binds the PSE namespace to `p5`, and declares it on the link itself.
        let series = try OPDSFixture.feed("kavita/series.xml")
        #expect(series.title == "灯台の本 - Storyline")
        #expect(series.entries.map { $0.stream?.count } == [3, 4, 5])
        #expect(series.entries.first?.stream?.hrefTemplate == "/api/opds/TESTKEY0000/image?libraryId=1&seriesId=1"
            + "&volumeId=3&chapterId=3&pageNumber={pageNumber}")
    }

    /// Search descriptions are not feeds. Slice 2 reads them separately.
    @Test(arguments: ["suwayomi/opensearch.xml", "komga/opensearch.xml", "kavita/opensearch.xml"])
    func searchDescriptionsAreNotFeeds(_ file: String) throws {
        let data = try OPDSFixture.data(file)
        #expect(throws: OPDSFeedError.notOPDS) { try OPDSFeedParser.parse(data) }
    }

    // MARK: Refusals

    @Test(arguments: ["malformed.xml", "trailing-content.xml", "not-atom.html", "feed-without-atom-namespace.xml"])
    func rejectsMalformedAndNonAtom(_ file: String) throws {
        let data = try OPDSFixture.data("synthetic/\(file)")
        #expect(throws: OPDSFeedError.notOPDS) { try OPDSFeedParser.parse(data) }
    }

    @Test func rejectsEmptyInput() {
        #expect(throws: OPDSFeedError.notOPDS) { try OPDSFeedParser.parse(Data()) }
    }

    @Test func doesNotResolveExternalEntities() throws {
        let secret = FileManager.default.temporaryDirectory.appendingPathComponent("opds-\(UUID().uuidString).txt")
        try Data("CONTENTS-OF-A-LOCAL-FILE".utf8).write(to: secret)
        defer { try? FileManager.default.removeItem(at: secret) }
        let template = try #require(String(data: OPDSFixture.data("synthetic/external-entity.xml"), encoding: .utf8))
        let document = template.replacingOccurrences(of: "\"SECRET_FILE_URL\"", with: "\"\(secret.absoluteString)\"")
        #expect(document.contains(secret.absoluteString))

        let title = try OPDSFeedParser.parse(Data(document.utf8)).title
        #expect(title.hasPrefix("before"))
        #expect(!title.contains("CONTENTS"))
    }

    @Test func refusesEntityExpansion() throws {
        let data = try OPDSFixture.data("synthetic/entity-expansion.xml")
        #expect(throws: OPDSFeedError.notOPDS) { try OPDSFeedParser.parse(data) }

        // Even one harmless entity: the refusal is the declaration, not libxml2's own
        // amplification limit, which the document above would also hit.
        let one = "<!DOCTYPE feed [<!ENTITY a \"x\">]><feed \(Self.atom)><title>&a;</title></feed>"
        #expect(throws: OPDSFeedError.notOPDS) { try OPDSFeedParser.parse(Data(one.utf8)) }
    }

    @Test func capsNestingDepth() throws {
        // The root and its title take the first two levels.
        func nested(_ levels: Int) -> Data {
            let inner = levels - 2
            return Data(("<feed \(Self.atom)><title>T" + String(repeating: "<b>", count: inner)
                + String(repeating: "</b>", count: inner) + "</title></feed>").utf8)
        }
        #expect(try OPDSFeedParser.parse(nested(OPDSFeedParser.maximumDepth)).title == "T")
        #expect(throws: OPDSFeedError.notOPDS) {
            try OPDSFeedParser.parse(nested(OPDSFeedParser.maximumDepth + 1))
        }
    }

    @Test func capsInputSize() throws {
        let feed = Data("<feed \(Self.atom)><title>T</title></feed>".utf8)
        let padding = Data(repeating: UInt8(ascii: " "), count: OPDSFeedParser.maximumBytes - feed.count)
        #expect(try OPDSFeedParser.parse(feed + padding).title == "T")
        #expect(throws: OPDSFeedError.notOPDS) { try OPDSFeedParser.parse(feed + padding + Data(" ".utf8)) }
    }

    // MARK: Reading

    @Test func readsPSECountUnderAnyPrefix() throws {
        let feed = try OPDSFixture.feed("synthetic/pse-other-prefix.xml")
        let stream = try #require(feed.entries.first?.stream)
        #expect(stream == OPDSStreamLink(hrefTemplate: "/opds/book/1/pages/{pageNumber}", count: 12))
    }

    @Test func readsPSECountUnderAReboundPrefix() throws {
        let feed = """
        <feed \(Self.atom) xmlns:p="urn:synthetic:other"><entry>
          <link rel="http://vaemendis.net/opds-pse/stream" href="/b/{pageNumber}"
            xmlns:p="http://vaemendis.net/opds-pse/ns" p:count="4"/>
        </entry><entry>
          <link rel="http://vaemendis.net/opds-pse/stream" href="/c/{pageNumber}" p:count="5"/>
        </entry></feed>
        """
        // The second link is outside the inner binding, so its `p:count` is not PSE's.
        #expect(try OPDSFeedParser.parse(Data(feed.utf8)).entries.map { $0.stream?.count } == [4, nil])
    }

    @Test func missingCountIsUnstreamable() throws {
        let feed = try OPDSFixture.feed("synthetic/pse-missing-count.xml")
        #expect(feed.entries.map { $0.stream?.hrefTemplate } == [
            "/opds/book/1/pages/{pageNumber}", "/opds/book/2/pages/{pageNumber}", "/opds/book/3/pages/{pageNumber}",
        ])
        #expect(feed.entries.map { $0.stream?.count } == [nil, nil, 0])
        #expect(feed.entries.allSatisfy { !$0.isStreamable })
    }

    @Test func keepsTextSplitAcrossCallbacks() throws {
        let feed = try OPDSFixture.feed("synthetic/non-ascii.xml")
        #expect(feed.title == "漫画 & コミック")
        #expect(feed.entries.map(\.title) == ["第1巻 — はじまり <特別版>"])
        #expect(feed.entries.map(\.summary) == ["前半 <b>太字</b> & 後半"])
    }

    @Test func readsEachFieldAtItsOwnLevel() throws {
        let feed = try OPDSFixture.feed("synthetic/nested-elements.xml")
        #expect(feed == OPDSFeed(
            id: "urn:synthetic:nested", title: "Feed title", subtitle: "Feed subtitle",
            links: [OPDSLink(rel: "self", type: nil, href: "/opds/nested", title: nil)],
            entries: [OPDSEntry(
                id: "urn:synthetic:nested:1", title: "Entry title", summary: "Some bold text",
                authors: ["First Author", "Second Author"], categories: ["Adventure", "unlabelled"],
                links: [OPDSLink(rel: "subsection", type: "application/atom+xml", href: "/opds/nested/1", title: "Open")],
                stream: nil)]))
    }

    @Test func sliceTwoEdgeCasesParse() throws {
        let noSearch = try OPDSFixture.feed("synthetic/no-search.xml")
        #expect(noSearch.link(rel: "self") != nil)
        #expect(noSearch.link(rel: "search") == nil)
        #expect(try OPDSFixture.feed("synthetic/pagination-loop-1.xml").link(rel: "next")?.href == "/opds/loop?page=2")
        #expect(try OPDSFixture.feed("synthetic/pagination-loop-2.xml").link(rel: "next")?.href == "/opds/loop?page=1")
    }
}
