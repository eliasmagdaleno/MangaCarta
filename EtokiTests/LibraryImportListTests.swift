import Foundation
import Testing
@testable import Etoki

/// Reading the reader's MyAnimeList list, and what an import offers from it.
struct LibraryImportListTests {
    private actor Server: MALHTTPTransport {
        private var replies: [(Int, String)]
        private(set) var requests: [URLRequest] = []

        init(_ replies: [(Int, String)]) { self.replies = replies }

        func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            requests.append(request)
            guard !replies.isEmpty else { throw URLError(.notConnectedToInternet) }
            let (status, body) = replies.removeFirst()
            return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }

    private func reader(_ server: Server) throws -> MALListReader {
        let store = MALCredentialStore(dataStore: MALInMemoryCredentialDataStore(),
                                       markerStore: MALInMemoryInstallationMarkerStore(marker: "one")) { "one" }
        try store.save(MALStoredCredential(tokenType: "Bearer", accessToken: "a0", refreshToken: "r0",
                                           expiresAt: .distantFuture, malUserID: 1))
        let tokens = MALTokenManager(client: MALTokenClient(
            configuration: MALOAuthConfiguration(clientID: "test", redirectURI: "mangareader://oauth/mal"),
            transport: Server([(401, "{}")])), store: store)
        let client = MALAuthenticatedClient(tokens: tokens, transport: server)
        return MALListReader { try await client.mangaList(offset: $0, limit: $1) }
    }

    private func page(_ ids: [Int], next: String? = nil) -> String {
        let rows = ids.map { #"{"node":{"id":\#($0),"title":"Title \#($0)"},"list_status":{"status":"reading","num_chapters_read":3}}"# }
        let paging = next.map { #"{"next":"\#($0)"}"# } ?? "{}"
        return #"{"data":[\#(rows.joined(separator: ","))],"paging":\#(paging)}"#
    }

    @Test func readsEveryPageFromItsOwnAddress() async throws {
        // The address MyAnimeList sends for the next page is never followed: it could lead anywhere.
        let server = Server([(200, page([1, 2], next: "https://elsewhere.example/list")), (200, page([2, 3]))])
        let list = try await reader(server).read()
        #expect(list.entries.map(\.malID) == [1, 2, 3])
        #expect(!list.isCutShort)
        let requests = await server.requests
        #expect(requests.count == 2)
        #expect(requests.allSatisfy { $0.url?.host == "api.myanimelist.net" && ($0.httpMethod ?? "GET") == "GET" })
        #expect(requests[1].url?.query?.contains("offset=500") == true)
    }

    @Test func readsWhatAnImportNeeds() async throws {
        let body = #"""
        {"data":[{"node":{"id":7,"title":"Main","main_picture":{"medium":"https://cdn.example/7.jpg"},
        "alternative_titles":{"synonyms":["Other"],"en":"English","ja":"日本"},"media_type":"manhwa",
        "nsfw":"gray","num_chapters":0},"list_status":{"status":"on_hold","num_chapters_read":45}}]}
        """#
        let entry = try #require(try await reader(Server([(200, body)])).read().entries.first)
        #expect(entry.spellings == ["Main", "English", "Other", "日本"])
        #expect(entry.mediaType == "manhwa")
        #expect(entry.nsfw == .gray)
        #expect(entry.status == "on_hold")
        #expect(entry.chaptersRead == 45)
    }

    @Test(arguments: [(500, "{}"), (200, "not json"), (429, "{}")])
    func aPageThatFailsGivesNoListAtAll(_ reply: (Int, String)) async throws {
        let server = Server([(200, page([1], next: "x")), reply])
        let reader = try reader(server)
        await #expect(throws: (any Error).self) { try await reader.read() }
    }

    @Test func aRefusedSignInAsksForANewOne() async throws {
        let reader = try reader(Server([(401, "{}"), (401, "{}")]))
        await #expect(throws: MALRequestFailure.reauthorizationRequired) { try await reader.read() }
    }

    @Test func stopsAtTheLimitAndAtAnEmptyPage() async throws {
        let long = try await MALListReader { offset, limit in
            MALListPage(entries: (offset..<offset + limit).map { Self.entry($0) }, hasMore: true)
        }.read()
        #expect(long.entries.count == MALListReader.maximumTitles)
        #expect(long.isCutShort)
        let empty = try await MALListReader { _, _ in MALListPage(entries: [], hasMore: true) }.read()
        #expect(empty == MALList(entries: [], isCutShort: false))
    }

    @Test func theListReplyHasASizeLimit() throws {
        let fetcher = try #require(MALListTransport().fetcher as? URLSessionDataFetcher)
        #expect(fetcher.maxResponseBytes == 10 * 1024 * 1024)
    }

    // MARK: - What is offered

    static func entry(_ id: Int, title: String? = nil, type: String? = "manga", nsfw: MALNSFW? = .white,
                      status: String = "reading", read: Int = 0) -> MALListEntry {
        MALListEntry(malID: id, title: title ?? "Title \(id)", alternativeTitles: nil, coverURL: nil, mediaType: type,
                     totalChapters: nil, nsfw: nsfw, status: status, chaptersRead: read)
    }

    @Test func leavesOutAdultTitlesNovelsAndUnknownStatuses() {
        let list = MALList(entries: [
            Self.entry(1), Self.entry(2, nsfw: .gray), Self.entry(3, nsfw: .black), Self.entry(4, nsfw: nil),
            Self.entry(5, type: "light_novel"), Self.entry(6, status: "someday"), Self.entry(7, type: "novel", nsfw: .black)
        ], isCutShort: false)
        let hidden = LibraryImportList(list, showAdultContent: false)
        #expect(hidden.titles.map(\.id) == [1])
        #expect(hidden.novelCount == 1)
        #expect(LibraryImportList(list, showAdultContent: true).titles.map(\.id) == [1, 2, 3, 4])
    }

    private func chapters(_ numbers: String...) -> [Chapter] {
        numbers.enumerated().map { Chapter(id: "c\($0)", number: $1, title: nil) }
    }

    @Test func marksUpToTheNumberRead() {
        let list = chapters("1", "2", "2.5", "3", "", "Extra")
        #expect(LibraryImportMarks.plan(chaptersRead: 2, chapters: list).chapters(markingAnyway: false).map(\.number) == ["1", "2"])
        #expect(LibraryImportMarks.plan(chaptersRead: 0, chapters: list) == .nothing)
        #expect(LibraryImportMarks.plan(chaptersRead: 3, chapters: list).chapters(markingAnyway: false).map(\.number)
                == ["1", "2", "2.5", "3"])
    }

    @Test func aSourceThatEndsEarlyIsAskedAbout() {
        let plan = LibraryImportMarks.plan(chaptersRead: 45, chapters: chapters("11", "12", "Extra"))
        #expect(plan.chapters(markingAnyway: false).isEmpty)
        #expect(plan.chapters(markingAnyway: true).map(\.number) == ["11", "12"])
        #expect(LibraryImportMarks.plan(chaptersRead: 4, chapters: []).chapters(markingAnyway: true).isEmpty)
    }

    @Test func readingStartsAfterTheChaptersMarkedAsRead() {
        let list = chapters("1", "2", "3")
        #expect(resumeAction(entry: nil, chapters: list) == .start(list[0]))
        #expect(resumeAction(entry: nil, chapters: list) { $0.number != "3" } == .next(list[2]))
        #expect(resumeAction(entry: nil, chapters: list) { _ in true } == .reread(list[2]))
    }
}
