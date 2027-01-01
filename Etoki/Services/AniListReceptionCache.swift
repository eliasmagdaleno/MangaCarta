import Foundation

/// Remembers AniList's answers while the app runs, so going back to a title asks nothing new.
/// In memory only: reviews are their writers' words, and Etoki keeps no copy of them.
actor AniListReceptionCache {
    typealias Fetch = @Sendable (Int) async throws -> AniListReception
    static let ttl: TimeInterval = 60 * 60
    static let limit = 50

    private let fetch: Fetch
    private var entries: [Int: (value: AniListReception?, at: Date)] = [:]
    private var inFlight: [Int: Task<AniListReception?, Never>] = [:]

    init(fetch: @escaping Fetch) {
        self.fetch = fetch
    }

    /// Nil when AniList has no such title or can't be reached. Only the first is remembered.
    func reception(malID: Int, now: Date = Date()) async -> AniListReception? {
        if let entry = entries[malID], now.timeIntervalSince(entry.at) < Self.ttl { return entry.value }
        if let task = inFlight[malID] { return await task.value }
        let task = Task { () -> AniListReception? in
            do {
                let value = try await fetch(malID)
                remember(value, for: malID, at: now)
                return value
            } catch {
                if error as? AniListError == .notFound { remember(nil, for: malID, at: now) }
                return nil
            }
        }
        inFlight[malID] = task
        let value = await task.value
        inFlight[malID] = nil
        return value
    }

    private func remember(_ value: AniListReception?, for malID: Int, at date: Date) {
        if entries.count >= Self.limit, let oldest = entries.min(by: { $0.value.at < $1.value.at })?.key {
            entries[oldest] = nil
        }
        entries[malID] = (value, date)
    }
}
