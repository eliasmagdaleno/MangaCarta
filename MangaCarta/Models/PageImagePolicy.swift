import Foundation

/// Explicit Source authority for page loads, and for cover loads only when the Source opted
/// covers in (Host API 1.7, ADR-0003 Amendment 16). Local/vector paths use nil.
struct PageImagePolicy: Equatable, Sendable {
    let sourceID: QualifiedSourceID
    let referer: ImageRefererPolicy

    func referer(for url: URL) -> String? {
        guard (try? HostDestinationPolicy.validatedHost(url)) != nil,
              let origin = HostURLPolicy.canonicalOrigin(for: url),
              referer.destinations.contains(origin) else { return nil }
        return referer.origin + "/"
    }

    /// This policy when the Source opted its covers in, otherwise nil: an unopted cover
    /// keeps today's header-free, URL-only load.
    var coverPolicy: PageImagePolicy? { referer.covers ? self : nil }

    func cacheIdentity(for url: URL) -> String {
        // Length framing prevents collisions between values with embedded separators.
        // The covers flag is part of the full policy; a policy without it keeps its v1 identity.
        let tag = referer.covers ? "page-referer-covers-v1" : "page-referer-v1"
        let fields = [tag, sourceID.rawValue, referer.origin]
            + referer.destinations + [url.absoluteString]
        return fields.map { "\($0.utf8.count):\($0)" }.joined()
    }
}
