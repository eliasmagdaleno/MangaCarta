import Foundation

@MainActor
final class LocalMatchingCoordinator {
    enum ListingOwnership: Equatable {
        case linkable
        case alreadyLinked
        case conflictingRetainedMALID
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
    private let aniListProgress: MALProgressCoordinator?
    private let sourceAvailable: (String) -> Bool
    private let metadataChanged: (WorkID) -> Void
    private let requestMetadata: (WorkID) -> Void

    init(works: WorkStore, matches: LocalMatchStore, progress: MALProgressCoordinator, aniListProgress: MALProgressCoordinator? = nil,
         sourceAvailable: @escaping (String) -> Bool = { _ in true },
         metadataChanged: @escaping (WorkID) -> Void,
         requestMetadata: @escaping (WorkID) -> Void = { _ in }) {
        self.works = works
        self.matches = matches
        self.progress = progress
        self.aniListProgress = aniListProgress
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
        let previousRecord = confirmedRecord(for: localWorkID, canonicalID: localID)
        if let listing = remoteListing, !sourceAvailable(listing.sourceId) {
            return .failed("That reading source is unavailable. Try again later.")
        }
        let projected = preflight(ids, on: localID, linking: remoteListing, undoing: previousRecord)
        guard let preflight = projected, preflight.canConfirm else {
            return .failed(preflightFailureMessage(projected))
        }
        let incumbent = preflight.survivorID
        if incumbent != localID, !combine {
            let title = works.work(incumbent)?.displayTitle ?? "this title"
            return .combineRequired(incumbent: incumbent,
                                    warning: "This will combine with \(title) in your library. This can't be undone.")
        }
        let survivorIDs = incumbent == localID ? preflight.local.externalIds : works.work(incumbent)?.externalIds
        let introducedIDs = ExternalIDs(
            mal: preflight.local.externalIds.mal == nil && survivorIDs?.mal == nil ? ids.mal : nil,
            anilist: preflight.local.externalIds.anilist == nil && survivorIDs?.anilist == nil ? ids.anilist : nil)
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
        let record = LocalMatchRecord(localWorkID: live, originalLocalWorkID: previousRecord?.originalLocalWorkID ?? localID,
                                      confirmedAt: date, status: .confirmed,
                                      malID: ids.mal, aniListID: ids.anilist,
                                      providerTitle: providerTitle,
                                      remoteListing: confirmedRemoteListing,
                                      introducedMalID: introducedIDs.mal,
                                      introducedAniListID: introducedIDs.anilist, evidence: evidence)
        if let previousRecord, previousRecord.localWorkID != live {
            matches.remove(workID: previousRecord.localWorkID)
        }
        matches.save(record)
        metadataChanged(live)
        requestMetadata(live)
        progress.workMetadataChanged(live)
        aniListProgress?.workMetadataChanged(live)
        return .confirmed(live)
    }

    func listingOwnership(localWorkID: WorkID, ids: ExternalIDs, candidate: Manga) -> ListingOwnership {
        guard let localID = works.canonicalWorkID(localWorkID) else { return .ownedByOtherWork(title: "") }
        let previousRecord = confirmedRecord(for: localWorkID, canonicalID: localID)
        guard let preflight = preflight(ids, on: localID, linking: candidate, undoing: previousRecord) else {
            return .ownedByOtherWork(title: "")
        }
        if preflight.hasRetainedMALConflict { return .conflictingRetainedMALID }
        if let blocker = preflight.blockingWorkID {
            return .ownedByOtherWork(title: works.work(blocker)?.displayTitle ?? "")
        }
        guard let ownerID = works.workId(for: ListingKey(candidate)) else { return .linkable }
        let canonicalOwner = works.canonicalWorkID(ownerID)
        if canonicalOwner == localID || canonicalOwner == preflight.survivorID { return .alreadyLinked }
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

    private func preflightFailureMessage(_ preflight: WorkStore.ConfirmationPreflight?) -> String {
        if preflight?.hasRetainedMALConflict == true {
            return "This title already uses a different MyAnimeList entry. Its current match has been kept."
        }
        return "Couldn’t link that reading source. Try again."
    }

    private func removeConfirmedMatch(_ record: LocalMatchRecord, from live: WorkID) {
        if let remote = record.remoteListing, remote.sourceId != LocalSource.sourceID,
           works.work(live)?.listings.contains(remote) == true {
            _ = works.removeListing(remote, from: live, keepingReadState: true)
        }
        // The AniList number is looked up later, from the MyAnimeList one, so the record does not know
        // it. Left behind, it would keep sending progress to the title the reader just rejected.
        let current = works.work(live)?.externalIds
        let isStillThisMatch = record.introducedMalID != nil && current?.mal == record.introducedMalID
        let aniListID = isStillThisMatch ? current?.anilist : record.introducedAniListID
        works.removeExternalIds(ExternalIDs(mal: record.introducedMalID, anilist: aniListID), from: live)
        progress.unmatch(workID: record.originalLocalWorkID)
        aniListProgress?.unmatch(workID: record.originalLocalWorkID)
    }

    private func confirmedRecord(for workID: WorkID, canonicalID: WorkID) -> LocalMatchRecord? {
        (matches.record(for: workID) ?? matches.record(for: canonicalID))
            .flatMap { $0.status == .confirmed ? $0 : nil }
    }

    private func preflight(_ ids: ExternalIDs, on localID: WorkID, linking listing: Manga?,
                           undoing record: LocalMatchRecord?) -> WorkStore.ConfirmationPreflight? {
        works.confirmationPreflight(ids, on: localID, linking: listing,
            removingIDs: ExternalIDs(mal: record?.introducedMalID, anilist: record?.introducedAniListID),
            removingListing: record?.remoteListing)
    }
}
