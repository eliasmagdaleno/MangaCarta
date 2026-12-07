import Foundation

/// Explicit Source authority for page loads. Covers and local/vector paths use nil.
struct PageImagePolicy: Equatable, Sendable {
    let sourceID: QualifiedSourceID
    let referer: ImageRefererPolicy

    func referer(for url: URL) -> String? {
        guard (try? HostDestinationPolicy.validatedHost(url)) != nil,
              let origin = HostURLPolicy.canonicalOrigin(for: url),
              referer.destinations.contains(origin) else { return nil }
        return referer.origin + "/"
    }

    func cacheIdentity(for url: URL) -> String {
        // Length framing prevents collisions between values with embedded separators.
        let fields = ["page-referer-v1", sourceID.rawValue, referer.origin]
            + referer.destinations + [url.absoluteString]
        return fields.map { "\($0.utf8.count):\($0)" }.joined()
    }
}
