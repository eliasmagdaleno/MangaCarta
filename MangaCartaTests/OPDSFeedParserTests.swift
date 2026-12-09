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
