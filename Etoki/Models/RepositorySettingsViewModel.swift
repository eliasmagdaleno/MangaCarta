import Foundation

@MainActor
final class RepositorySettingsViewModel: ObservableObject {
    @Published var errorMessage: String?
    @Published var statusMessage: String?
    struct PendingMigration: Identifiable {
        let record: InstalledSourceRecord
        let legacyID: String
        let repositoryName: String
        var id: String { record.qualifiedId.rawValue }
    }
    @Published var pendingMigration: PendingMigration?
    /// Legacy identities with saved data. Finding them parses the persisted stores, so it
    /// is computed on appear and after an install, never from the view's `body`.
    @Published private(set) var legacyIDsWithData: Set<String> = []
    /// The sheet the installer is waiting on. It appears before every install, with
    /// `installNoticeCopy` (ADR-0003 Amendment 18). It names the class of a `mixed` or
    /// `adultOnly` Source — a reader who has already confirmed their age still sees which
    /// Source is adult-classed and who says so (format design §7.1) — and discloses
    /// image-load reports, on install or on the update that adds them (ADR-0003
    /// Amendment 10), and open asset origins (Amendment 13). It asks the age question
    /// only for an adult Source on a device with no
    /// confirmation yet.
    struct PendingAcknowledgement: Identifiable, Equatable {
        let acknowledgement: AdultInstallAcknowledgement
        let asksForAge: Bool
        var id: String { acknowledgement.repositoryName + "/" + acknowledgement.sourceName }
    }

    @Published var pendingAcknowledgement: PendingAcknowledgement?
    @Published var pendingTrust: RepositoryTrustRequest?

    private var trustAnswer: CheckedContinuation<Bool, Never>?

    func answerTrust(_ accepted: Bool) {
        pendingTrust = nil
        trustAnswer?.resume(returning: accepted)
        trustAnswer = nil
    }
    @Published var storeUnreadable = false
    @Published var availableSources: [UUID: [RepositoryListing.Entry]] = [:]
    /// The repository the last add or address change saved, so its page can open or the
    /// address page can close. Cleared when either starts.
    @Published private(set) var savedRepositoryID: UUID?

    let composition: AppComposition.ExtensionComposition
    private let listingCounts: ListingCountCache
    private let defaults: UserDefaults
    private var ageAnswer: CheckedContinuation<Bool, Never>?

    init(composition: AppComposition.ExtensionComposition,
         listingCounts: ListingCountCache = ListingCountCache(),
         defaults: UserDefaults = .standard) {
        self.composition = composition
        self.listingCounts = listingCounts
        self.defaults = defaults
        composition.repositoryTrust.present = { [weak self] request in
            guard let self else { return false }
            return await withCheckedContinuation { continuation in
                self.trustAnswer?.resume(returning: false)
                self.pendingTrust = request
                self.trustAnswer = continuation
            }
        }
        composition.adultAcknowledgement.present = { [weak self] acknowledgement in
            guard let self else { return false }
            let asksForAge = acknowledgement.classification != .none
                && !self.defaults.bool(forKey: Self.declaredAgeKey)
            return await withCheckedContinuation { continuation in
                self.ageAnswer?.resume(returning: false)
                self.pendingAcknowledgement = PendingAcknowledgement(acknowledgement: acknowledgement,
                                                                     asksForAge: asksForAge)
                self.ageAnswer = continuation
            }
        }
    }

    func setLanguage(_ tag: String, for source: SourceDeclaration) {
        // The picker reads the choice back from UserDefaults, which SwiftUI does not observe.
        objectWillChange.send()
        Self.applyLanguageChange(tag, qualifiedID: source.qualifiedId.rawValue,
                                 defaults: defaults, listingCounts: listingCounts)
    }

    static func applyLanguageChange(_ tag: String, qualifiedID: String,
                                    defaults: UserDefaults, listingCounts: ListingCountCache) {
        SourceLanguageSetting.set(tag, for: qualifiedID, defaults: defaults)
        listingCounts.invalidate(sourceId: qualifiedID)
    }

    func effectiveLanguage(for source: SourceDeclaration) -> String? {
        SourceLanguageSetting.effective(policy: source.languages,
                                        stored: SourceLanguageSetting.stored(for: source.qualifiedId.rawValue,
                                                                            defaults: defaults))
    }

    static let declaredAgeKey = "settings.declaredAgeOver18"
    static let showAdultSourcesKey = AdultContentSetting.key
    /// Etoki also looks titles up by itself: matching, migrating and update checks query
    /// Sources with titles the reader has saved, so the sentence cannot stop at searches.
    static let installNoticeCopy = "{source} will receive your searches, the titles you open, and "
        + "titles from your library that Etoki looks up there."
    /// Names the maintainer as the one classifying, and never the developer: the class is
    /// what the repository attests by serving the declaration (format design §7.2), and
    /// ADR-0022 Amendment 2's copy rule is that nothing here reads as moderated by us.
    static let declarationCopy = "{repository} declares {source} as {classification}."
    /// `{action}` is "install" or "update": an update that adds reports to an adult Source
    /// can ask again when the switch was turned off, which clears the confirmation.
    static let ageQuestionCopy = "Confirm that you are 18 or over to {action} it."
    static let alreadyConfirmedCopy = "You have already confirmed your age on this device."
    static let imageLoadReportsCopy = "{source} may have Etoki send page-loading statistics to the "
        + "operator that serves its images: each image's address, whether it loaded, whether it "
        + "came from their cache, its size and load time. No cookies or identifiers are sent."
    static let openAssetOriginsCopy = "This Source loads images from any website a series points to. "
        + "Those sites see your IP address and which pages you open. Etoki checks each address "
        + "but cannot vet the sites."
    static let automaticUpdatesTitle = "Update sources automatically"
    static let reviewUpdateTitle = "Review update"
    static let classificationChangedTitle = "Source classification changed"
    static let classificationChangedCopy = "{repository} changed {source} from {old} to {new}."

    static let uninstallCopy = "You can't load its titles until you install it again. "
        + "Your library and reading history are kept."

    /// Names the Sources that go with the repository; the page above the alert may have scrolled away.
    static func removeRepositoryCopy(sourceNames: [String]) -> String {
        let kept = "Your library and reading history are kept. To get it back, add its address again."
        guard !sourceNames.isEmpty else { return kept }
        return "This also uninstalls \(sourceNames.formatted(.list(type: .and))). " + kept
    }

    static func classificationName(_ value: AdultClassification) -> String {
        switch value {
        case .none: return "general content"
        case .mixed: return "mixed adult and general content"
        case .adultOnly: return "adult-only"
        }
    }

    static func updateStatusCopy(_ status: BundleUpdateStatus) -> String {
        switch status.kind {
        case "pending": return status.declined ? "Update needs your approval — declined" : "Update needs your approval"
        case "failed": return updateFailureCopy(status.message)
        case "updated": return "Updated to version \(status.offeredVersion)"
        default: return ""
        }
    }

    static func updateFailureCopy(_ message: String) -> String { "Update failed: \(message)" }

    func reviewUpdate(_ status: BundleUpdateStatus) {
        run {
            let outcome = try await self.composition.installer.refresh(status.repositoryID)
            if case .movedPermanently(let destination) = outcome {
                let original = self.composition.repositories.repository(status.repositoryID)?.indexURL ?? destination
                throw ExtensionInstallError.indexMoved(from: original, to: destination)
            }
            try await self.composition.installer.updateBundle(status.bundleId, in: status.repositoryID)
        }
    }

    static func shouldShowAdultSourcesToggle(isConfirmed: Bool, hasRegisteredAdultSource: Bool) -> Bool {
        isConfirmed && hasRegisteredAdultSource
    }

    static func setAdultSourcesVisible(_ visible: Bool, defaults: UserDefaults) {
        defaults.set(visible, forKey: showAdultSourcesKey)
        if !visible { defaults.removeObject(forKey: declaredAgeKey) }
    }

    /// `nil` for an update: the reader agreed to this when they installed the Source.
    static func installNotice(for acknowledgement: AdultInstallAcknowledgement) -> String? {
        guard !acknowledgement.isUpdate else { return nil }
        return installNoticeCopy.replacingOccurrences(of: "{source}", with: acknowledgement.sourceName)
    }

    static func acknowledgementTitle(for item: PendingAcknowledgement) -> String {
        let acknowledgement = item.acknowledgement
        if item.asksForAge { return "Confirm your age" }
        if acknowledgement.previousClassification != nil { return classificationChangedTitle }
        if acknowledgement.classification != .none { return "Adult Source" }
        if acknowledgement.loadsFromOpenOrigins { return "Open image origins" }
        if acknowledgement.imageReferer != nil { return "Image Referer" }
        if acknowledgement.sendsImageLoadReports { return "Image-load reports" }
        return "Install this Source?"
    }

    func problemReport(for source: InstalledSourceRecord, appVersion: String) -> ProblemReport {
        let bundle = composition.repositories.bundle(source.bundleId, in: source.repositoryID)
        return ProblemReport(source: .init(name: source.displayName, id: source.localId, version: bundle?.version),
                             appVersion: appVersion)
    }

    static func ageConfirmationCopy(for acknowledgement: AdultInstallAcknowledgement,
                                    asksForAge: Bool = true, includeRefererAddresses: Bool = true) -> String {
        var sentences: [String] = []
        if let previous = acknowledgement.previousClassification, previous != acknowledgement.classification {
            sentences.append(classificationChangedCopy
                .replacingOccurrences(of: "{repository}", with: acknowledgement.repositoryName)
                .replacingOccurrences(of: "{source}", with: acknowledgement.sourceName)
                .replacingOccurrences(of: "{old}", with: classificationName(previous))
                .replacingOccurrences(of: "{new}", with: classificationName(acknowledgement.classification)))
        } else if acknowledgement.classification != .none {
            let classification: String = switch acknowledgement.classification {
            case .adultOnly: "adult-only"
            case .mixed: "mixed adult and general content"
            case .none: "general content"
            }
            sentences.append(declarationCopy
                .replacingOccurrences(of: "{source}", with: acknowledgement.sourceName)
                .replacingOccurrences(of: "{repository}", with: acknowledgement.repositoryName)
                .replacingOccurrences(of: "{classification}", with: classification))
        }
        if acknowledgement.sendsImageLoadReports {
            sentences.append(imageLoadReportsCopy.replacingOccurrences(of: "{source}",
                                                                         with: acknowledgement.sourceName))
        }
        if acknowledgement.loadsFromOpenOrigins {
            sentences.append(openAssetOriginsCopy)
        }
        if let referer = acknowledgement.imageReferer {
            let loads = referer.covers ? "pages and covers" : "pages"
            sentences.append("This Source sends its website address as a Referer when loading \(loads) from its declared image hosts. "
                + "Those hosts can tell which Source you are reading from. No chapter address or cookies are added by this permission.")
            if includeRefererAddresses {
                sentences.append("Website address: \(referer.origin)/. Image hosts: \(referer.destinations.joined(separator: ", ")).")
            }
        }
        if acknowledgement.classification != .none {
            let question = ageQuestionCopy.replacingOccurrences(
                of: "{action}", with: acknowledgement.isUpdate ? "update" : "install")
            sentences.append(asksForAge ? question : alreadyConfirmedCopy)
        }
        return sentences.joined(separator: " ")
    }

    func refreshStoreStatus() {
        do {
            try composition.repositories.loadIfNeeded()
            storeUnreadable = false
        } catch {
            storeUnreadable = true
            errorMessage = "Installed Sources could not be read. Nothing was removed."
        }
        legacyIDsWithData = composition.legacyIDsWithData()
    }

    /// The newer version of a Source's bundle that its repository lists, if any.
    func offeredUpdate(for source: InstalledSourceRecord) -> Int? {
        composition.installer.listings[source.repositoryID]?.availableUpdates[source.bundleId]
    }

    /// The language a Source is read in, or the ones it serves when there is nothing to pick.
    func languageSummary(for source: InstalledSourceRecord) -> String? {
        guard let policy = composition.installer.registry.declaration(for: source.qualifiedId)?.languages else { return nil }
        if SourceLanguageSetting.pickerVisible(for: policy) {
            let stored = SourceLanguageSetting.stored(for: source.qualifiedId.rawValue, defaults: defaults)
            return SourceLanguageSetting.effective(policy: policy, stored: stored).map {
                SourceLanguageSetting.displayName(for: $0)
            }
        }
        guard policy.tags.count <= 3 else { return "\(policy.tags.count) languages" }
        return policy.tags.map { SourceLanguageSetting.displayName(for: $0) }.joined(separator: ", ")
    }

    func canReconnect(_ source: InstalledSourceRecord) -> Bool {
        guard let legacyID = InstalledSourceIDMigration.legacyID(for: source.localId) else { return false }
        return legacyID != source.qualifiedId.rawValue && legacyIDsWithData.contains(legacyID)
    }

    func answerAgeGate(_ confirmed: Bool) {
        if confirmed, pendingAcknowledgement?.asksForAge == true {
            defaults.set(true, forKey: Self.declaredAgeKey)
        }
        pendingAcknowledgement = nil
        ageAnswer?.resume(returning: confirmed)
        ageAnswer = nil
    }

    func install(localId: String, from repositoryID: UUID) {
        run {
            let record = try await self.composition.installer.install(localId: localId,
                                                                       from: repositoryID)
            self.offerMigration(for: record)
        }
    }

    func offerMigration(for record: InstalledSourceRecord) {
        legacyIDsWithData = composition.legacyIDsWithData()
        guard let legacyID = composition.legacyDataID(for: record) else { return }
        let repositoryName = composition.repositories.repository(record.repositoryID)?.name ?? "this repository"
        pendingMigration = PendingMigration(record: record, legacyID: legacyID,
                                            repositoryName: repositoryName)
    }

    func answerMigration(_ reconnect: Bool) {
        guard let pendingMigration else { return }
        if reconnect {
            composition.requestLegacyDataMigration(for: pendingMigration.record)
            statusMessage = "Previous \(pendingMigration.record.localId) data will reconnect the next time Etoki opens."
        }
        self.pendingMigration = nil
    }

    func run(_ operation: @escaping () async throws -> Void) {
        Task {
            do {
                try await operation()
                errorMessage = nil
            } catch {
                errorMessage = sentence(for: error)
            }
        }
    }

    func sentence(for error: Error) -> String {
        if let error = error as? ExtensionInstallError { return error.message }
        if let error = error as? RepositoryIndexError { return error.message }
        if let error = error as? LocalizedError, let description = error.errorDescription { return description }
        return "The repository operation failed. Please check the URL and try again."
    }

    /// What the repository offers, once an add or refresh has fetched its index.
    func listedSources(in repositoryID: UUID) -> [RepositoryListing.Entry]? {
        availableSources[repositoryID] ?? composition.installer.listings[repositoryID]?.entries
    }

    func clearMessages() {
        errorMessage = nil
        statusMessage = nil
    }

    func addRepository(_ rawURL: String) {
        saveRepository(at: rawURL) { url in
            try await self.composition.installer.addRepository(at: url).id
        }
    }

    func changeRepositoryURL(_ id: UUID, to rawURL: String) {
        saveRepository(at: rawURL) { url in
            // Nothing is applied when the new address itself has moved, so say so.
            if case .movedPermanently(let destination) =
                try await self.composition.installer.changeRepositoryURL(id, to: url) {
                throw ExtensionInstallError.indexMoved(from: url, to: destination)
            }
            return id
        }
    }

    private func saveRepository(at rawURL: String, _ save: @escaping (URL) async throws -> UUID) {
        savedRepositoryID = nil
        // A paste often carries a trailing newline or space; it is still the same address.
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), url.scheme?.lowercased() == "https", url.host != nil else {
            errorMessage = "Enter a valid HTTPS repository URL."
            return
        }
        Task {
            do {
                let id = try await save(url)
                availableSources[id] = composition.installer.listings[id]?.entries ?? []
                errorMessage = nil
                savedRepositoryID = id
            } catch { errorMessage = sentence(for: error) }
        }
    }

    func refreshRepository(_ id: UUID) {
        Task {
            do {
                if case .refreshed(let listing) = try await composition.installer.refresh(id) {
                    availableSources[id] = listing.entries
                }
                errorMessage = nil
            } catch { errorMessage = sentence(for: error) }
        }
    }
}
