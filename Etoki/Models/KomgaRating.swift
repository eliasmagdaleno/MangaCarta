import Foundation

/// Only native Komga metadata is evidence; callers establish the feed's identity first.
enum KomgaRating {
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
