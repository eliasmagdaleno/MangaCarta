//
//  CoverChoiceStore.swift
//  Etoki
//
//  Which cover the reader chose for each Work, and the one answer to "what cover does this
//  Work show" that every screen and the widgets use (ADR-0031).
//
//  UserDefaults and the merge rule are `SourcePreferenceStore`'s, for its reasons: small,
//  flat, needed on first paint; a key belongs to the Work it resolves to and the survivor's
//  own entry wins. Reads are pure, because views call them from `body`.
//

import Combine
import Foundation

/// A cover the reader picked, and the Listing whose Source it came from: the image must be
/// loaded under that Source's policy, whichever Listing the screen is showing.
struct ChosenCover: Codable, Equatable {
    let url: URL
    let listing: ListingKey
}

/// One image to try for a cover, with what loading it needs.
struct CoverCandidate: Equatable {
    let url: URL
    let pagePolicy: PageImagePolicy?
}

@MainActor
final class CoverChoiceStore: ObservableObject {
    private static let choicesKey = "covers.workChoices"

    private let defaults: UserDefaults
    private let works: WorkStore
    private let registry: SourceRegistry
    /// A cover looked up for an imported title, which its own file does not know about.
    private let details: LocalDetailsStore?
    private var detailsChanged: AnyCancellable?

    /// Work id → the chosen cover. Keys may be merged-away ids until the next write.
    @Published private var choices: [String: ChosenCover] = [:]

    init(defaults: UserDefaults = .standard, works: WorkStore, registry: SourceRegistry,
         details: LocalDetailsStore? = nil) {
        self.details = details
        self.defaults = defaults
        self.works = works
        self.registry = registry
        if let data = defaults.data(forKey: Self.choicesKey),
           let decoded = try? JSONDecoder().decode([String: ChosenCover].self, from: data) {
            choices = decoded
        }
        detailsChanged = details?.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }
    }

    // MARK: - Reads (pure)

    /// The images to try for a Listing's cover, best first: the one chosen for its Work, then
    /// the Listing's own. Empty when there is no cover at all.
    func candidates(for listing: ListingKey?, ownURL: URL?) -> [CoverCandidate] {
        var result: [CoverCandidate] = []
        // Most libraries have no choices, and this runs for every cover drawn.
        if !choices.isEmpty, let listing, let workID = works.workId(for: listing),
           let chosen = activeChoice(for: workID) {
            result.append(candidate(chosen.url, sourceId: chosen.listing.sourceId))
        }
        if let found = details?.coverURL(for: listing) { result.append(candidate(found, sourceId: nil)) }
        if let ownURL {
            let own = candidate(ownURL, sourceId: listing?.sourceId)
            if result.first != own { result.append(own) }
        }
        return result
    }

    /// The choice in effect. One is kept but not used while its Source is gone or no longer
    /// offers covers, or its Listing has left the Work, so a choice in effect can always be
    /// loaded and changed.
    func activeChoice(for workID: WorkID) -> ChosenCover? {
        guard let chosen = storedChoice(for: workID),
              registry.source(id: chosen.listing.sourceId)?.supportsCovers == true,
              works.work(workID)?.listings.contains(chosen.listing) == true else { return nil }
        return chosen
    }

    private func candidate(_ url: URL, sourceId: String?) -> CoverCandidate {
        CoverCandidate(url: url, pagePolicy: registry.coverImagePolicy(for: sourceId))
    }

    private func storedChoice(for workID: WorkID) -> ChosenCover? {
        guard let target = resolvedKey(workID.raw.uuidString) else { return nil }
        if let own = choices[target] { return own }
        return choices.keys.sorted()
            .first { $0 != target && resolvedKey($0) == target }
            .flatMap { choices[$0] }
    }

    // MARK: - Writes

    func choose(_ url: URL, from listing: ListingKey, for workID: WorkID) {
        var next = rekeyed()
        guard let target = resolvedKey(workID.raw.uuidString) else { return }
        next[target] = ChosenCover(url: url, listing: listing)
        commit(next)
    }

    /// Back to each Listing's own cover.
    func clearChoice(for workID: WorkID) {
        var next = rekeyed()
        guard let target = resolvedKey(workID.raw.uuidString) else { return }
        next[target] = nil
        commit(next)
    }

    // MARK: - Merge resolution

    private func resolvedKey(_ key: String) -> String? {
        guard let uuid = UUID(uuidString: key) else { return nil }
        return works.work(WorkID(raw: uuid))?.id.raw.uuidString
    }

    /// `choices` with every key moved to the Work it resolves to, by the rule the read path
    /// uses; unresolvable keys are dropped.
    private func rekeyed() -> [String: ChosenCover] {
        var result: [String: ChosenCover] = [:]
        for key in choices.keys.sorted() {
            guard let target = resolvedKey(key), let value = choices[key] else { continue }
            if key == target {
                result[target] = value
            } else if result[target] == nil, choices[target] == nil {
                result[target] = value
            }
        }
        return result
    }

    private func commit(_ next: [String: ChosenCover]) {
        choices = next
        guard let data = try? JSONEncoder().encode(next) else { return }
        defaults.set(data, forKey: Self.choicesKey)
    }
}
