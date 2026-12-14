import Foundation
import Testing
@testable import MangaCarta

@Suite struct ServerSourceTests {
    private func source(_ replies: [String: Data] = [:], search: ServerOpenSearch? = nil,
                        latest: URL? = nil) -> ServerSource {
        let record = ServerRecord(id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
                                  name: "Test", catalogURL: URL(string: "https://server.local/opds")!)
        return ServerSource(record: record, catalog: ServerCatalog(search: search,
            searchBaseURL: record.catalogURL, newTitlesURL: latest), transport: ServerFixtureTransport(replies),
            redactedHref: { try ServerRequestPolicy.redactedHref($0, record: record, pathKey: "TESTKEY0000") },
            contentPolicy: .opdsEvidenceOnly, showAdultContent: { false })
    }

    @Test func pageURLsSurviveAddressChange() async throws {
        let source = source()
        let pages = try await source.pageURLs(chapterId: "3|/pages/{pageNumber}?key={key}&updateProgress=true", preferDataSaver: false)
        #expect(pages.map(\.path) == ["/pages/0", "/pages/1", "/pages/2"])
        #expect(pages.allSatisfy { $0.host == "server.local" && $0.query?.contains("updateProgress=false") == true })
        #expect(pages.allSatisfy { $0.absoluteString.contains("%7Bkey%7D") })
        await #expect(throws: ServerError.unsupportedOriginalQuality) {
            try await source.pageURLs(chapterId: "1|/pages/{pageNumber}?width={maxWidth}", preferDataSaver: false)
        }
        #expect(try await source.pageURLs(chapterId: "1|/pages/{pageNumber}?width={maxWidth}", preferDataSaver: true).first?.query == "width=1600")
        for id in ["100001|/pages/{pageNumber}", "2|/pages/no-placeholder", "2|//evil/pages/{pageNumber}"] {
            await #expect(throws: ServerError.self) { try await source.pageURLs(chapterId: id, preferDataSaver: false) }
        }
    }

    @Test func noSearchDispatchesThroughExistential() async throws {
        let source: any MangaSource = source()
        #expect(!source.supportsSearch)
        #expect(!source.participatesInExternalMatching)
        #expect(source.participatesInUpdates)
        do { _ = try await source.search(title: "anything", limit: 10, offset: 0); Issue.record("Expected unsupported") }
        catch SourceError.unsupported(let name) { #expect(name == "search") }
    }

    @Test func chapterNumbersReserveRealDecimals() {
        #expect(ServerSource.chapterNumbers(["Ch. 1", "Ch. 1", "Ch. 1.1"]) == ["1", "1.2", "1.1"])
        #expect(ServerSource.chapterNumbers(["Saga 2024 Chapter 2.5", "Untitled", "Volume 4"]) == ["2.5", "2", "4"])
    }

    @Test func unstreamableSeriesThrowsAndMixedSeriesCountsSkippedBooks() async throws {
        let source = source(["/series": try OPDSFixture.data("komga/series.xml")])
        // Fixture URLs belong to the captured origin, so use a matching record for this test.
        let record = ServerRecord(name: "Komga", catalogURL: URL(string: "http://127.0.0.1:25600/opds/v1.2")!, allowsCleartext: true)
        let adapter = ServerSource(record: record, catalog: source.catalog,
            transport: ServerFixtureTransport(["/series": try OPDSFixture.data("komga/series.xml")]),
            redactedHref: { try ServerRequestPolicy.redactedHref($0, record: record, pathKey: nil) }, contentPolicy: .opdsEvidenceOnly)
        let id = ServerMangaID(serverID: record.id, href: "/series", serverOrigin: record.catalogURL, pathKey: nil)!
        let result = try await adapter.loadChapters(mangaId: id.rawValue)
        #expect(result.chapters.map(\.number) == ["1", "2"])
        #expect(result.skippedBooks == 1)
    }
}
