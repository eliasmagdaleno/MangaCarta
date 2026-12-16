import Foundation

enum SourceDisclosure: String, CaseIterable, Sendable {
    case adultClass, openAssetOrigins, imageReferer, imageLoadReports
}

struct SourceConsentDelta: Equatable, Sendable {
    let asks: Set<SourceDisclosure>
    let holds: Set<SourceDisclosure>
}

/// The single disclosure decision used by install, manual update and unattended update.
enum SourceConsentPolicy {
    static func install(_ new: SourceDeclaration) -> SourceConsentDelta {
        let disclosures = Set(SourceDisclosure.allCases.filter { disclosure in
            switch disclosure {
            case .adultClass: return new.adult != .none
            case .openAssetOrigins: return new.network.openAssetOrigins
            case .imageReferer: return new.network.imageReferer != nil
            case .imageLoadReports: return new.network.imageLoadReports != nil
            }
        })
        return SourceConsentDelta(asks: disclosures, holds: disclosures)
    }

    static func update(from record: InstalledSourceRecord, to new: SourceDeclaration) -> SourceConsentDelta {
        guard let old = try? SourceDeclarationValidator.validate(json: record.declaration,
                                                                  qualifiedId: record.qualifiedId).get() else {
            return install(new)
        }
        var asks: Set<SourceDisclosure> = []
        var holds: Set<SourceDisclosure> = []
        for disclosure in SourceDisclosure.allCases {
            let ask: Bool
            let hold: Bool
            switch disclosure {
            case .adultClass:
                ask = old.adult != new.adult
                hold = ask
            case .openAssetOrigins:
                ask = !old.network.openAssetOrigins && new.network.openAssetOrigins
                hold = ask
            case .imageReferer:
                ask = new.network.imageReferer != nil && old.network.imageReferer != new.network.imageReferer
                hold = ask
            case .imageLoadReports:
                ask = old.network.imageLoadReports == nil && new.network.imageLoadReports != nil
                hold = new.network.imageLoadReports != nil && old.network.imageLoadReports != new.network.imageLoadReports
            }
            if ask { asks.insert(disclosure) }
            if hold { holds.insert(disclosure) }
        }
        return SourceConsentDelta(asks: asks, holds: holds)
    }
}
