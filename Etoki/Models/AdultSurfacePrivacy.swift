import Foundation

/// Shared notification policy. Widget-only evidence rules belong in the builder.
@MainActor
enum AdultSurfacePrivacy {
    static func hidesDetails(for work: Work, registry: SourceRegistry, defaults: UserDefaults) -> Bool {
        guard !defaults.bool(forKey: AdultContentSetting.key) else { return false }
        return work.listings.contains { listing in
            registry.source(id: listing.sourceId).map {
                $0.isNSFW || $0.declaresAdultTitles
            } == true
        }
    }
}
