import Foundation
import Testing
@testable import MangaCarta

actor ServerFixtureTransport: ServerTransport {
    var replies: [String: Data]
    private(set) var requests: [URL] = []
    init(_ replies: [String: Data]) { self.replies = replies }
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
}
