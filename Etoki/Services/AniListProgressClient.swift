//
//  AniListProgressClient.swift
//  Etoki
//
//  The signed-in half of AniList: who the reader is, how far their list says they are, and
//  moving that forward. It speaks the vocabulary of `MALProgressCoordinator` so one queue,
//  with its retries and pauses, serves both services (ADR-0033).
//

import Foundation

struct AniListProgressClient: MALProgressDelivering {
    /// nil when nobody is signed in.
    let token: @Sendable () async -> String?
    let transport: AniListAPI.Transport
    /// AniList's allowance is shared by the whole app (ADR-0007), so requests wait their turn.
    let limiter: AniListRateLimiter

    // MARK: Requests

    private static let viewerQuery = "query { Viewer { id name avatar { medium } } }"

    private static let entryQuery = """
    query ($id: Int) { Media(id: $id, type: MANGA) { mediaListEntry { status progress } } }
    """

    /// `$status` is left out of the variables for a title already on the list, and AniList then
    /// keeps the status it has.
    private static let saveMutation = """
    mutation ($id: Int, $progress: Int, $status: MediaListStatus) {
      SaveMediaListEntry(mediaId: $id, progress: $progress, status: $status) {
        status progress media { chapters }
      }
    }
    """

    /// For a token that is not stored yet: sign-in keeps nothing until it knows whose it is.
    static func user(token: String, transport: AniListAPI.Transport) async throws -> MALUserIdentity {
        let payload: ViewerPayload = try await send(viewerQuery, [:], token: token, transport: transport)
        let viewer = payload.viewer
        return MALUserIdentity(id: viewer.id, name: viewer.name,
                               pictureURL: viewer.avatar?.medium.flatMap(URL.init(string:)))
    }

    func listStatus(mangaID: Int) async throws -> MALListStatus? {
        let payload: EntryPayload = try await authorized(Self.entryQuery, ["id": mangaID])
        return payload.media.entry.map { MALListStatus(status: $0.status ?? "", numChaptersRead: $0.progress ?? 0) }
    }

    func updateProgress(mangaID: Int, update: MALListStatusUpdate) async throws -> MALListStatus {
        var variables: [String: Any] = ["id": mangaID, "progress": update.numChaptersRead]
        if update.status != nil { variables["status"] = "CURRENT" }
        let payload: SavePayload = try await authorized(Self.saveMutation, variables)
        let saved = payload.saved
        let progress = saved.progress ?? 0
        // A Source may number chapters past the total AniList knows, and its list stops at the
        // total. That is as far as the entry goes, so it counts as sent instead of being tried forever.
        let isAtTheEnd = saved.media?.chapters.map { progress >= $0 } ?? false
        return MALListStatus(status: saved.status ?? "",
                             numChaptersRead: isAtTheEnd ? max(progress, update.numChaptersRead) : progress)
    }

    // MARK: Sending

    private func authorized<Payload: Decodable>(_ query: String, _ variables: [String: Any]) async throws -> Payload {
        guard let token = await token() else { throw MALRequestFailure.reauthorizationRequired }
        return try await limiter.run {
            try await Self.send(query, variables, token: token, transport: transport)
        }
    }

    private static func send<Payload: Decodable>(_ query: String, _ variables: [String: Any], token: String,
                                                 transport: AniListAPI.Transport) async throws -> Payload {
        var request = URLRequest(url: AniListAPI.endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        // The answer is about one reader, so it is never kept on disk.
        request.cachePolicy = .reloadIgnoringLocalCacheData
        guard let body = try? JSONSerialization.data(withJSONObject: ["query": query, "variables": variables]) else {
            throw MALRequestFailure.unknown(status: nil)
        }
        request.httpBody = body

        let data: Data, response: HTTPURLResponse
        do {
            (data, response) = try await transport(request)
        } catch is CancellationError {
            throw MALRequestFailure.cancelled
        } catch let error as URLError where error.code == .cancelled {
            throw MALRequestFailure.cancelled
        } catch {
            throw MALRequestFailure.transient(retryAfter: nil)
        }
        let envelope = try? JSONDecoder().decode(Envelope<Payload>.self, from: data)
        // A GraphQL answer can carry its own status under a different HTTP one.
        let error = (try? JSONDecoder().decode(ErrorEnvelope.self, from: data))?.errors?.first
        if let status = error?.status ?? ((200...299).contains(response.statusCode) ? nil : response.statusCode) {
            throw failure(status: status, message: error?.message,
                          retryAfter: response.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init))
        }
        guard error == nil, let payload = envelope?.data else { throw MALRequestFailure.unknown(status: nil) }
        return payload
    }

    static func failure(status: Int, message: String?, retryAfter: TimeInterval?) -> MALRequestFailure {
        switch status {
        case 401: return .reauthorizationRequired
        // AniList answers a bad or revoked token with 400, the code it also uses for a bad request.
        case 400 where message?.localizedCaseInsensitiveContains("token") == true: return .reauthorizationRequired
        case 400, 404: return .permanentItem(status: status)
        // 403 is what AniList has sent while the whole service was switched off, so it is worth
        // trying again later. So are 429 and every server error.
        case 403, 429, 500...599: return .transient(retryAfter: retryAfter)
        default: return .unknown(status: status)
        }
    }

    // MARK: Answers

    private struct Envelope<Payload: Decodable>: Decodable { let data: Payload? }

    private struct ErrorEnvelope: Decodable {
        struct Item: Decodable {
            let message: String?
            let status: Int?
        }
        let errors: [Item]?
    }

    private struct ViewerPayload: Decodable {
        struct Viewer: Decodable {
            struct Avatar: Decodable { let medium: String? }
            let id: Int
            let name: String
            let avatar: Avatar?
        }
        let viewer: Viewer
        enum CodingKeys: String, CodingKey { case viewer = "Viewer" }
    }

    private struct Entry: Decodable {
        struct Media: Decodable { let chapters: Int? }
        let status: String?
        let progress: Int?
        let media: Media?
    }

    private struct EntryPayload: Decodable {
        struct Media: Decodable {
            let entry: Entry?
            enum CodingKeys: String, CodingKey { case entry = "mediaListEntry" }
        }
        let media: Media
        enum CodingKeys: String, CodingKey { case media = "Media" }
    }

    private struct SavePayload: Decodable {
        let saved: Entry
        enum CodingKeys: String, CodingKey { case saved = "SaveMediaListEntry" }
    }
}
