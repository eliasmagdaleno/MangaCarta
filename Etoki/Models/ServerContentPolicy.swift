import Foundation

/// OPDS-only evidence (ADR-0022 A8). None of the captured dialects documents an
/// adult rating field. Genres and titles are never evidence. Komga native metadata is
/// checked separately by ServerSource; see ADR-0022 Amendment 8.
struct ServerContentPolicy: Sendable {
    let isNSFW: Bool
    let declaresAdultTitles: Bool
    private let classify: @Sendable (OPDSEntry) -> String?

    init(isNSFW: Bool, declaresAdultTitles: Bool, rating: @escaping @Sendable (OPDSEntry) -> String?) {
        self.isNSFW = isNSFW
        self.declaresAdultTitles = declaresAdultTitles
        self.classify = rating
    }

    func rating(for entry: OPDSEntry) -> String? { classify(entry) }

    static let opdsEvidenceOnly = ServerContentPolicy(isNSFW: false, declaresAdultTitles: true, rating: { _ in nil })
}
