import Foundation

@MainActor
final class LocalMatchingCoordinator {
    enum ListingOwnership: Equatable {
        case linkable
        case alreadyLinked
        case ownedByOtherWork(title: String)
    }

    enum Confirmation: Equatable {
        case confirmed(WorkID)
        case combineRequired(incumbent: WorkID, warning: String)
        case failed(String)
    }

    private let works: WorkStore
    private let matches: LocalMatchStore
    private let progress: MALProgressCoordinator
    private let sourceAvailable: (String) -> Bool
    private let metadataChanged: (WorkID) -> Void
    private let requestMetadata: (WorkID) -> Void

    init(works: WorkStore, matches: LocalMatchStore, progress: MALProgressCoordinator,
         sourceAvailable: @escaping (String) -> Bool = { _ in true },
         metadataChanged: @escaping (WorkID) -> Void,
         requestMetadata: @escaping (WorkID) -> Void = { _ in }) {
        self.works = works
        self.matches = matches
        self.progress = progress
        self.sourceAvailable = sourceAvailable
        self.metadataChanged = metadataChanged
        self.requestMetadata = requestMetadata
    }

    func confirm(localWorkID: WorkID, ids: ExternalIDs, remoteListing: Manga? = nil,
                 providerTitle: String? = nil, evidence: [LocalMatchEvidence] = [], combine: Bool = false,
                 at date: Date = Date()) -> Confirmation {
        guard let localID = works.canonicalWorkID(localWorkID) else {
            return .failed("Couldn’t save this match. Try again.")
        }
        let previousRecord = (matches.record(for: localWorkID) ?? matches.record(for: localID))
            .flatMap { $0.status == .confirmed ? $0 : nil }
        if let listing = remoteListing, !sourceAvailable(listing.sourceId) {
            return .failed("That reading source is unavailable. Try again later.")
        }
        if let incumbent = works.workId(externalId: ids), incumbent != localID, !combine {
            let title = works.work(incumbent)?.displayTitle ?? "this title"
            return .combineRequired(incumbent: incumbent,
                                    warning: "This will combine with \(title) in your library. This can't be undone.")
        }
        guard works.canConfirmExternalIds(ids, on: localID, linking: remoteListing) else {
            return .failed("Couldn’t link that reading source. Try again.")
        }

        let survivorBeforeWrite = works.workId(externalId: ids) ?? localID
        let introducedIDs = projectedIntroducedIDs(ids, previousRecord: previousRecord,
                                                    localID: localID, survivorID: survivorBeforeWrite)
        if let previousRecord {
            removeConfirmedMatch(previousRecord, from: localID)
        }
        let live = works.confirmExternalIds(ids, on: localID)
        var confirmedRemoteListing: ListingKey?
        if let listing = remoteListing {
            switch works.linkListing(listing, to: live) {
            case .added:
                confirmedRemoteListing = ListingKey(listing)
            case .alreadyLinked:
                break
            case .belongsToOtherWork, .workNotFound:
                preconditionFailure("preflighted local match Listing link became invalid")
            }
        }
        let record = LocalMatchRecord(localWorkID: live, originalLocalWorkID: localID,
                                      confirmedAt: date, status: .confirmed,
                                      malID: ids.mal, aniListID: ids.anilist,
                                      providerTitle: providerTitle,
                                      remoteListing: confirmedRemoteListing,
                                      introducedMalID: introducedIDs.mal,
                                      introducedAniListID: introducedIDs.anilist, evidence: evidence)
        matches.save(record)
        metadataChanged(live)
        requestMetadata(live)
        progress.workMetadataChanged(live)
        return .confirmed(live)
    }

    func listingOwnership(localWorkID: WorkID, ids: ExternalIDs, candidate: Manga) -> ListingOwnership {
        guard let localID = works.canonicalWorkID(localWorkID) else { return .ownedByOtherWork(title: "") }
        let incumbentID = works.workId(externalId: ids).flatMap { works.canonicalWorkID($0) }
        let survivorID = incumbentID ?? localID
        guard let ownerID = works.workId(for: ListingKey(candidate)) else { return .linkable }
        let canonicalOwner = works.canonicalWorkID(ownerID)
        if canonicalOwner == localID || canonicalOwner == survivorID { return .alreadyLinked }
        return .ownedByOtherWork(title: works.work(ownerID)?.displayTitle ?? "")
    }

    func unmatch(workID: WorkID, at date: Date = Date()) -> String? {
        guard let live = works.canonicalWorkID(workID), works.work(live) != nil else {
            return "Couldn’t unmatch this title. Try again."
        }
        guard let record = matches.record(for: workID) ?? matches.record(for: live) else { return nil }
        guard record.status == .confirmed else { return nil }
        removeConfirmedMatch(record, from: live)
        matches.markUnmatched(workID: live, at: date)
        return nil
    }

    private func removeConfirmedMatch(_ record: LocalMatchRecord, from live: WorkID) {
        if let remote = record.remoteListing, remote.sourceId != LocalSource.sourceID,
           works.work(live)?.listings.contains(remote) == true {
            _ = works.removeListing(remote, from: live, keepingReadState: true)
        }
        works.removeExternalIds(ExternalIDs(mal: record.introducedMalID,
                                            anilist: record.introducedAniListID), from: live)
        progress.unmatch(workID: record.originalLocalWorkID)
    }

    private func projectedIntroducedIDs(_ ids: ExternalIDs, previousRecord: LocalMatchRecord?,
                                        localID: WorkID, survivorID: WorkID) -> ExternalIDs {
        let localIDs = works.work(localID)?.externalIds
        var survivorIDs = works.work(survivorID)?.externalIds
        if survivorID == localID, previousRecord?.introducedMalID == survivorIDs?.mal {
            survivorIDs?.mal = nil
        }
        if survivorID == localID, previousRecord?.introducedAniListID == survivorIDs?.anilist {
            survivorIDs?.anilist = nil
        }
        let localMal = previousRecord?.introducedMalID == localIDs?.mal ? nil : localIDs?.mal
        let localAniList = previousRecord?.introducedAniListID == localIDs?.anilist ? nil : localIDs?.anilist
        return ExternalIDs(mal: localMal == nil && survivorIDs?.mal == nil ? ids.mal : nil,
                           anilist: localAniList == nil && survivorIDs?.anilist == nil ? ids.anilist : nil)
    }
}
