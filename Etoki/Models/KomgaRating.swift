import Foundation

/// Only native Komga metadata is evidence; callers establish the feed's identity first.
enum KomgaRating: Sendable {
    case visible, adult, unreadable

    static func url(for listing: URL, record: ServerRecord) throws -> URL? {
        guard var parts = URLComponents(url: listing, resolvingAgainstBaseURL: true) else {
            throw ServerError.invalidURL
        }
        let marker = "/opds/v1.2/series/"
        guard let range = parts.percentEncodedPath.range(of: marker, options: .backwards) else { return nil }
        let encodedID = String(parts.percentEncodedPath[range.upperBound...])
        guard parts.query == nil, parts.fragment == nil,
              let id = encodedID.removingPercentEncoding, !id.isEmpty,
              id != ".", id != "..", !id.contains("/"), !id.contains("\\"), !id.contains("%"),
              let escaped = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else {
            throw ServerError.invalidID
        }
        let prefix = String(parts.percentEncodedPath[..<range.lowerBound])
        parts.percentEncodedPath = prefix + "/api/v1/series/" + escaped
        guard let url = parts.url else { throw ServerError.invalidURL }
        try ServerRequestPolicy.validate(url, record: record)
        return url
    }

    private struct Series: Decodable {
        let metadata: Metadata
    }

    private struct Metadata: Decodable {
        let ageRating: Int32?
    }

    static func read(_ url: URL, transport: any ServerTransport) async throws -> KomgaRating {
        do {
            try Task.checkCancellation()
            let data = try await transport.getRating(url)
            try Task.checkCancellation()
            guard data.count <= OPDSFeedParser.maximumBytes else { return .unreadable }
            let series = try JSONDecoder().decode(Series.self, from: data)
            return (series.metadata.ageRating ?? 0) >= 18 ? .adult : .visible
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch { return .unreadable }
    }
}

extension KomgaRating {
    static func load(listings: [URL], record: ServerRecord, transport: any ServerTransport) async throws -> [URL: KomgaRating] {
        var addresses: [URL: URL] = [:]
        var ratings: [URL: KomgaRating] = [:]
        var unique: [URL] = []
        var seen: Set<URL> = []
        for listing in listings {
            do {
                guard let address = try url(for: listing, record: record) else {
                    ratings[listing] = .unreadable
                    continue
                }
                addresses[listing] = address
                if seen.insert(address).inserted { unique.append(address) }
            } catch { ratings[listing] = .unreadable }
        }
        let fetched = try await readBatch(unique, transport: transport)
        for (listing, address) in addresses { ratings[listing] = fetched[address] }
        return ratings
    }

    private static func readBatch(_ urls: [URL], transport: any ServerTransport) async throws -> [URL: KomgaRating] {
        try await withThrowingTaskGroup(of: (URL, KomgaRating).self) { group in
            defer { group.cancelAll() }
            var next = urls.makeIterator()
            for _ in 0..<min(4, urls.count) {
                if let url = next.next() { group.addTask { (url, try await read(url, transport: transport)) } }
            }
            var results: [URL: KomgaRating] = [:]
            while let (url, rating) = try await group.next() {
                try Task.checkCancellation()
                results[url] = rating
                if let url = next.next() { group.addTask { (url, try await read(url, transport: transport)) } }
            }
            return results
        }
    }
}
