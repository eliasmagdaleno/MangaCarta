import Foundation

/// Source authority for images. A server carries identity without a Referer; Extension
/// Referers apply to covers only when opted in (Host API 1.7). Local/vector paths use nil.
struct PageImagePolicy: Equatable, Sendable {
    let sourceID: QualifiedSourceID
    let referer: ImageRefererPolicy?

    func referer(for url: URL) -> String? {
        guard let referer, (try? HostDestinationPolicy.validatedHost(url)) != nil,
              let origin = HostURLPolicy.canonicalOrigin(for: url),
              referer.destinations.contains(origin) else { return nil }
        return referer.origin + "/"
    }

    /// Source-only policies cover both surfaces; a Referer still requires cover opt-in.
    var coverPolicy: PageImagePolicy? { referer == nil || referer?.covers == true ? self : nil }

    func cacheIdentity(for url: URL) -> String {
        guard let referer else {
            let fields = ["source-image-v1", sourceID.rawValue, url.absoluteString]
            return fields.map { "\($0.utf8.count):\($0)" }.joined()
        }
        // Length framing prevents collisions between values with embedded separators.
        // The covers flag is part of the full policy; a policy without it keeps its v1 identity.
        let tag = referer.covers ? "page-referer-covers-v1" : "page-referer-v1"
        let fields = [tag, sourceID.rawValue, referer.origin]
            + referer.destinations + [url.absoluteString]
        return fields.map { "\($0.utf8.count):\($0)" }.joined()
    }
}
