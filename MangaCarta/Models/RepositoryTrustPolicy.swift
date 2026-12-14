import Foundation

enum RepositoryTrustGesture: Equatable {
    case add, refresh, changeURL(sameAddress: Bool)
}

enum RepositoryTrustReason: Equatable, Sendable {
    case firstAdd, upgradeFromUnsigned
    case changedAddress(previousFingerprint: String)
    case reAdded(previousFingerprint: String)
}

enum RepositoryTrustRefusal: Error, Equatable, Sendable {
    case signatureRequired, unexpectedKey, olderThanAccepted
    case keyInUse(repositoryID: UUID, url: URL)
}

enum RepositoryTrustDecision: Equatable {
    case acceptUnsigned, accept
    case rotate(from: RepositoryPublicKey)
    case ask(RepositoryTrustReason)
    case refuse(RepositoryTrustRefusal)
}

struct RepositoryTrustRequest: Equatable, Sendable, Identifiable {
    let repositoryName: String
    let url: URL
    let key: RepositoryPublicKey
    let reason: RepositoryTrustReason
    var id: String { url.absoluteString + key.encoded }
}

enum RepositoryTrustPolicy {
    static func decide(record: RepositoryRecord?, signing: RepositoryIndexSigning?,
                       gesture: RepositoryTrustGesture, repositories: [RepositoryRecord]) -> RepositoryTrustDecision {
        guard let signing else {
            return record?.boundKey == nil ? .acceptUnsigned : .refuse(.signatureRequired)
        }
        let bound = record?.boundKey.flatMap(RepositoryPublicKey.init(encoded:))
        if bound != signing.key,
           let other = repositories.first(where: {
               $0.state == .active && $0.id != record?.id && $0.boundKey == signing.key.encoded
           }) {
            return .refuse(.keyInUse(repositoryID: other.id, url: other.indexURL))
        }
        guard let bound else {
            return .ask(gesture == .add ? .firstAdd : .upgradeFromUnsigned)
        }
        let rotates = signing.rotations.contains { $0.previousKey == bound && $0.replacement == signing.key }
        if bound == signing.key || rotates {
            if signing.sequence < (record?.lastSequence ?? 0) { return .refuse(.olderThanAccepted) }
            return bound == signing.key ? .accept : .rotate(from: bound)
        }
        switch gesture {
        case .changeURL(sameAddress: false):
            return .ask(.changedAddress(previousFingerprint: bound.fingerprint))
        case .add where record?.state == .removed:
            return .ask(.reAdded(previousFingerprint: bound.fingerprint))
        default:
            return .refuse(.unexpectedKey)
        }
    }
}
