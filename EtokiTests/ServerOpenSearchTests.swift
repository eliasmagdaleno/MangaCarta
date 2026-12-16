import Foundation
import Testing
@testable import MangaCarta

actor ServerFixtureTransport: ServerTransport {
    var replies: [String: Data]
    private(set) var requests: [URL] = []
    init(_ replies: [String: Data]) { self.replies = replies }
    func set(_ data: Data?, for path: String) { replies[path] = data }
    func get(_ url: URL) throws -> Data {
        requests.append(url)
        guard let data = replies[url.path + (url.query.map { "?" + $0 } ?? "")] ?? replies[url.path] else {
            throw ServerError.unreachable
        }
        return data
    }
}

@Suite struct ServerOpenSearchTests {
    @Test func recordedTemplatesEncodeTerms() throws {
        for server in ["komga", "kavita", "suwayomi"] {
            let search = try ServerOpenSearch.parse(OPDSFixture.data("\(server)/opensearch.xml"))
            let url = try search.url(query: "灯 & +?#", relativeTo: URL(string: "http://127.0.0.1:25600/opds/search")!)
            let items = try #require(URLComponents(url: url, resolvingAgainstBaseURL: true)?.queryItems)
            #expect(items.first?.value == "灯 & +?#")
            #expect(items.count == (server == "suwayomi" ? 2 : 1))
        }
    }

    @Test func malformedOrHostileDescriptionsAreRefused() throws {
        for text in ["<html/>", "<OpenSearchDescription xmlns=\"fake\"/>",
                     "<!DOCTYPE x [<!ENTITY x 'boom'>]><OpenSearchDescription/>",
                     "<OpenSearchDescription xmlns=\"http://a9.com/-/spec/opensearch/1.1/\"><Url type=\"application/atom+xml\" template=\"/search?q={searchTerms}&amp;x={required}\"/></OpenSearchDescription>"] {
            #expect(throws: OPDSFeedError.self) { try ServerOpenSearch.parse(Data(text.utf8)) }
        }
    }

    @Test func catalogHasNoSearchWithoutOpenSearch() async throws {
        let record = ServerRecord(name: "None", catalogURL: URL(string: "https://server.local/root")!)
        let transport = ServerFixtureTransport(["/root": try OPDSFixture.data("synthetic/no-search.xml")])
        let catalog = try await ServerCatalog.discover(record: record, transport: transport)
        #expect(catalog.search == nil)
        #expect(await transport.requests.count == 1)
    }

    @Test func catalogDiscoveryUsesRecordedLayouts() async throws {
        for (server, root, searchPath, latest) in [
            ("komga", "http://127.0.0.1:25600/opds/v1.2", "/opds/v1.2/search", "/opds/v1.2/series/latest"),
            ("kavita", "https://server.local/api/opds/TESTKEY0000", "/api/opds/TESTKEY0000/search", "/api/opds/TESTKEY0000/recently-added"),
            ("suwayomi", "https://server.local/api/opds/v1.2", "/api/opds/v1.2/search?lang=en", "")
        ] {
            let record = ServerRecord(name: server, catalogURL: URL(string: root)!, allowsCleartext: server == "komga")
            let transport = ServerFixtureTransport([
                record.catalogURL.path: try OPDSFixture.data("\(server)/root.xml"),
                searchPath: try OPDSFixture.data("\(server)/opensearch.xml")
            ])
            let catalog = try await ServerCatalog.discover(record: record, transport: transport)
            #expect(catalog.search != nil)
            #expect(catalog.newTitlesURL?.path == (latest.isEmpty ? nil : latest))
            #expect(record.flavour == .opds)
            #expect(await transport.requests.count == 2)
        }
    }

    @Test func seriesDetectionDoesNotMistakeFoldersForListings() throws {
        let entry = OPDSEntry(id: nil, title: "Anything", summary: nil, authors: [], categories: [], links: [], stream: nil)
        for path in ["/opds/v1.2/series/abc", "/api/opds/{key}/series/1", "/api/opds/v1.2/series/2/chapters"] {
            #expect(ServerCatalog.isSeries(entry, url: URL(string: "https://server.local" + path)!))
        }
        for path in ["/opds", "/libraries/1", "/publishers/name", "/collections/1", "/series/latest", "/series/2/chapter/3/metadata"] {
            #expect(!ServerCatalog.isSeries(entry, url: URL(string: "https://server.local" + path)!))
        }
    }
}
