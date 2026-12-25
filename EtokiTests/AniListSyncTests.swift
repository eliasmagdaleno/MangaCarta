import Foundation
import Testing
@testable import Etoki

/// Stands in for AniList's server: answers in turn, and keeps what it was sent.
private actor AniListServer {
    private var answers: [(Int, String, [String: String])]
    private(set) var requests: [(token: String?, query: String, variables: [String: Any])] = []

    init(_ answers: [(Int, String)], headers: [String: String] = [:]) { self.answers = answers.map { ($0.0, $0.1, headers) } }

    func answer(_ request: URLRequest) throws -> (Data, HTTPURLResponse) {
        let body = request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        requests.append((request.value(forHTTPHeaderField: "Authorization"), body?["query"] as? String ?? "",
                         body?["variables"] as? [String: Any] ?? [:]))
        guard !answers.isEmpty else { throw URLError(.notConnectedToInternet) }
        let (status, text, headers) = answers.removeFirst()
        return (Data(text.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: headers)!)
    }

    var count: Int { requests.count }
    func sent(_ index: Int, _ name: String) -> Any? { requests[index].variables[name] }
    func token(_ index: Int) -> String? { requests[index].token }
}

private struct FixedPresenter: MALAuthPresenting {
    let result: Result<URL, MALAuthPresentationError>
    func authenticate(url: URL, callbackScheme: String) async throws -> URL { try result.get() }
}

struct AniListSignInTests {
    private let now = Date(timeIntervalSince1970: 1_000)

    @Test func theAddressCarriesTheClientAndAsksForAToken() throws {
        let url = try #require(AniListSignIn.authorizationURL(clientID: "42"))
        #expect(url.absoluteString == "https://anilist.co/api/v2/oauth/authorize?client_id=42&response_type=token")
    }

    @Test func theTokenIsReadFromAfterTheHash() throws {
        let url = try #require(URL(string: "etoki-anilist://auth#access_token=a.b-c&token_type=Bearer&expires_in=60"))
        let answer = try AniListSignIn.token(from: url, now: now)
        #expect(answer.token == "a.b-c")
        #expect(answer.expiresAt == now.addingTimeInterval(60))
    }

    @Test(arguments: [
        ("etoki-anilist://auth?error=access_denied", AniListSignIn.Failure.declined),
        ("etoki-anilist://auth#error=access_denied", .declined),
        ("etoki-anilist://auth", .unusableAnswer),
        ("etoki-anilist://auth#access_token=&expires_in=60", .unusableAnswer),
        ("etoki-anilist://auth#access_token=a", .unusableAnswer),
        ("etoki-anilist://auth?access_token=a&expires_in=60", .unusableAnswer),
        ("other://auth#access_token=a&expires_in=60", .unusableAnswer)
    ])
    func anythingElseIsRefused(address: String, failure: AniListSignIn.Failure) throws {
        let url = try #require(URL(string: address))
        #expect(throws: failure) { try AniListSignIn.token(from: url, now: now) }
    }

    @Test func aCredentialNeverPrintsItsToken() {
        let credential = AniListCredential(token: "secret-token", expiresAt: now,
                                           user: MALUserIdentity(id: 1, name: "a", pictureURL: nil))
        #expect(!"\(credential) \(String(reflecting: credential))".contains("secret"))
    }

    @Test func aReinstallForgetsTheOldSignIn() throws {
        let data = MALInMemoryCredentialDataStore(), marker = MALInMemoryInstallationMarkerStore()
        let store = AniListCredentialStore(data: data, marker: marker)
        let credential = AniListCredential(token: "t", expiresAt: now, user: MALUserIdentity(id: 1, name: "a", pictureURL: nil))
        try store.save(credential)
        #expect(store.load() == credential)
        marker.simulateReinstall()
        #expect(store.load() == nil)
        #expect(try data.read() == nil)
    }
}

struct AniListProgressClientTests {
    private func client(_ server: AniListServer, token: String? = "t") -> AniListProgressClient {
        AniListProgressClient(token: { token }, transport: { try await server.answer($0) },
                              limiter: AniListRateLimiter(minimumInterval: 0))
    }

    @Test func readsTheEntryAndSaysWhoIsAsking() async throws {
        let server = AniListServer([(200, #"{"data":{"Media":{"mediaListEntry":{"status":"PAUSED","progress":7}}}}"#),
                                    (200, #"{"data":{"Media":{"mediaListEntry":null}}}"#)])
        #expect(try await client(server).listStatus(mangaID: 5) == MALListStatus(status: "PAUSED", numChaptersRead: 7))
        #expect(try await client(server).listStatus(mangaID: 5) == nil)
        #expect(await server.token(0) == "Bearer t")
        #expect(await server.sent(0, "id") as? Int == 5)
    }

    @Test func aStatusIsSentOnlyForANewTitle() async throws {
        let saved = #"{"data":{"SaveMediaListEntry":{"status":"CURRENT","progress":3,"media":{"chapters":null}}}}"#
        let server = AniListServer([(200, saved), (200, saved)])
        _ = try await client(server).updateProgress(mangaID: 5, update: MALListStatusUpdate(numChaptersRead: 3))
        _ = try await client(server).updateProgress(mangaID: 5, update: MALListStatusUpdate(status: "reading", numChaptersRead: 3))
        #expect(await server.sent(0, "status") == nil)
        #expect(await server.sent(1, "status") as? String == "CURRENT")
        #expect(await server.sent(1, "progress") as? Int == 3)
    }

    /// AniList knows 10 chapters and the Source has 12: the list ends at 10, and that is delivered.
    @Test func progressPastTheKnownTotalCountsAsSent() async throws {
        let server = AniListServer([
            (200, #"{"data":{"SaveMediaListEntry":{"status":"COMPLETED","progress":10,"media":{"chapters":10}}}}"#),
            (200, #"{"data":{"SaveMediaListEntry":{"status":"CURRENT","progress":4,"media":{"chapters":10}}}}"#)
        ])
        #expect(try await client(server).updateProgress(mangaID: 1, update: MALListStatusUpdate(numChaptersRead: 12)).numChaptersRead == 12)
        #expect(try await client(server).updateProgress(mangaID: 1, update: MALListStatusUpdate(numChaptersRead: 6)).numChaptersRead == 4)
    }

    /// The first two bodies are AniList's own, recorded 2026-12-24.
    @Test(arguments: [
        (400, #"{"data":null,"errors":[{"message":"Invalid token","status":400}]}"#, MALRequestFailure.reauthorizationRequired),
        (401, #"{"errors":[{"message":"Unauthorized.","status":401}],"data":{"SaveMediaListEntry":null}}"#, .reauthorizationRequired),
        (404, #"{"data":{"Media":null},"errors":[{"message":"Not Found.","status":404}]}"#, .permanentItem(status: 404)),
        (400, #"{"data":null,"errors":[{"message":"validation","status":400}]}"#, .permanentItem(status: 400)),
        (403, #"{"data":null,"errors":[{"message":"temporarily disabled","status":403}]}"#, .transient(retryAfter: 30)),
        (429, #"{"data":null,"errors":[{"message":"Too Many Requests.","status":429}]}"#, .transient(retryAfter: 30)),
        (502, "<html>", .transient(retryAfter: 30)),
        (200, "<html>", .unknown(status: nil)),
        (200, #"{"data":null}"#, .unknown(status: nil))
    ])
    func failuresAreSorted(status: Int, body: String, expected: MALRequestFailure) async {
        let server = AniListServer([(status, body)], headers: ["Retry-After": "30"])
        await #expect(throws: expected) { try await client(server).listStatus(mangaID: 1) }
    }

    @Test func noConnectionWaitsAndNoTokenAsksNobody() async {
        let server = AniListServer([])
        await #expect(throws: MALRequestFailure.transient(retryAfter: nil)) { try await client(server).listStatus(mangaID: 1) }
        await #expect(throws: MALRequestFailure.reauthorizationRequired) {
            try await client(server, token: nil).listStatus(mangaID: 1)
        }
        #expect(await server.count == 1)
    }
}

@MainActor
struct AniListAccountStoreTests {
    private final class Clock { var now = Date(timeIntervalSince1970: 1_000) }

    private struct Harness {
        let defaults = TestDefaults("AniListAccount")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let data = MALInMemoryCredentialDataStore()
        let marker = MALInMemoryInstallationMarkerStore()
        let clock = Clock()
        let outbox: MALProgressOutbox
        init() { outbox = MALProgressOutbox(directory: directory, name: "anilist-progress-outbox") }

        @MainActor
        func store(answer: Result<URL, MALAuthPresentationError> = .success(Self.good), clientID: String = "42",
                   user: @escaping (String) async throws -> MALUserIdentity = { _ in MALUserIdentity(id: 9, name: "Ana", pictureURL: nil) })
            -> AniListAccountStore {
            AniListAccountStore(clientID: clientID, presenter: FixedPresenter(result: answer),
                                credentials: AniListCredentialStore(data: data, marker: marker), defaults: defaults.defaults,
                                outbox: outbox, fetchUser: user, now: { clock.now }, retryDelivery: {})
        }
        static let good = URL(string: "etoki-anilist://auth#access_token=t&token_type=Bearer&expires_in=100")!
    }

    private let ana = MALUserIdentity(id: 9, name: "Ana", pictureURL: nil)

    @Test func signingInIsKeptAndEndsWhenTheTokenDoes() async {
        let h = Harness(), account = h.store()
        await account.signIn()
        #expect(account.state == .signedIn(ana))
        #expect(account.token == "t")
        #expect(account.syncUserID == 9)

        let next = h.store()
        next.restore()
        #expect(next.state == .signedIn(ana))
        h.clock.now += 101
        #expect(next.token == nil)
        let later = h.store()
        later.restore()
        #expect(later.state == .signInAgain(ana))
        #expect(later.syncUserID == nil)
    }

    @Test func aFailedSignInKeepsNothing() async throws {
        let h = Harness()
        let offline = h.store(user: { _ in throw URLError(.timedOut) })
        await offline.signIn()
        #expect(offline.state == .signedOut)
        #expect(offline.message != nil)
        #expect(try h.data.read() == nil)

        let closed = h.store(answer: .failure(.cancelled))
        await closed.signIn()
        #expect(closed.state == .signedOut)
        #expect(closed.message == nil)
    }

    @Test func signingOutRemovesTheTokenAndStopsSync() async throws {
        let h = Harness(), account = h.store()
        await account.signIn()
        account.signOut()
        #expect(account.state == .signedOut)
        #expect(account.token == nil)
        #expect(account.syncUserID == nil)
        #expect(try h.data.read() == nil)
    }

    @Test func switchesAreRememberedAndOffMeansNobodyToSyncFor() async {
        let h = Harness(), account = h.store()
        await account.signIn()
        #expect(account.syncEnabled)
        account.syncsProgress = false
        account.addsTitles = false
        #expect(!account.syncEnabled)
        let next = h.store()
        #expect(!next.syncsProgress)
        #expect(!next.automaticallyAddsTitles)
    }

    @Test func withoutAClientIDThereIsNoAniList() async {
        let h = Harness()
        #expect(!h.store(clientID: "").isAvailable)
    }

    // MARK: The queue

    private func completion(_ chapter: Int, malID: Int?, work: WorkID) -> ChapterCompletion {
        let manga = Manga(id: "m", sourceId: "s", title: "T", description: "", status: "", year: nil, coverURL: nil, malId: malID)
        return ChapterCompletion(manga: manga, chapter: Chapter(id: "c\(chapter)", number: "\(chapter)", title: nil),
                                 workID: work, progress: chapter, completedAt: Date(timeIntervalSince1970: 900))
    }

    @Test func aFinishedChapterReachesAniListUnderItsOwnID() async {
        let h = Harness(), account = h.store()
        await account.signIn()
        let server = AniListServer([
            (200, #"{"data":{"Media":{"mediaListEntry":{"status":"CURRENT","progress":2}}}}"#),
            (200, #"{"data":{"SaveMediaListEntry":{"status":"CURRENT","progress":3,"media":{"chapters":null}}}}"#)
        ])
        let work = WorkID()
        var known: Int?
        let progress = MALProgressCoordinator(
            outbox: h.outbox,
            client: AniListProgressClient(token: { await account.token }, transport: { try await server.answer($0) },
                                          limiter: AniListRateLimiter(minimumInterval: 0)),
            account: account, malID: { _ in known }, listedID: { _ in nil }, now: { h.clock.now })

        // The Source sent a MyAnimeList id. That number means another title on AniList.
        progress.chapterCompleted(completion(3, malID: 777, work: work))
        await progress.drain()
        #expect(await server.count == 0)
        #expect(h.outbox.summary(userID: 9).deferred == 1)

        known = 55
        progress.workMetadataChanged(work)
        await progress.drain()
        #expect(await server.count == 2)
        #expect(await server.sent(1, "id") as? Int == 55)
        #expect(await server.sent(1, "progress") as? Int == 3)
        #expect(h.outbox.summary(userID: 9) == MALProgressOutboxSummary(pending: 0, blocked: 0, deferred: 0))
    }

    @Test func aRefusedTokenAsksToSignInAndKeepsTheQueue() async {
        let h = Harness(), account = h.store()
        await account.signIn()
        let server = AniListServer([(400, #"{"data":null,"errors":[{"message":"Invalid token","status":400}]}"#)])
        let progress = MALProgressCoordinator(
            outbox: h.outbox,
            client: AniListProgressClient(token: { await account.token }, transport: { try await server.answer($0) },
                                          limiter: AniListRateLimiter(minimumInterval: 0)),
            account: account, malID: { _ in 55 }, listedID: { _ in nil }, now: { h.clock.now })
        progress.chapterCompleted(completion(3, malID: nil, work: WorkID()))
        await progress.drain()
        #expect(account.state == .signInAgain(ana))
        #expect(h.outbox.summary(userID: 9).pending == 1)
    }

    @Test func theTwoServicesKeepSeparateQueues() throws {
        let h = Harness()
        try h.outbox.enqueue(userID: 9, mangaID: 1, desiredProgress: 1, completedAt: h.clock.now, workID: nil)
        try h.outbox.flush()
        #expect(MALProgressOutbox(directory: h.directory).summary(userID: 9).pending == 0)
        #expect(MALProgressOutbox(directory: h.directory, name: "anilist-progress-outbox").summary(userID: 9).pending == 1)
    }

    @Test func theQueueNamesItsService() {
        #expect(MALSyncSummary(waiting: 2).lines == ["2 waiting for a MyAnimeList match"])
        #expect(MALSyncSummary(waiting: 2).lines(service: "AniList") == ["2 waiting for an AniList match"])
    }
}
