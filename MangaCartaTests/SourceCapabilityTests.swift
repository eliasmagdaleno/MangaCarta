import Testing
@testable import MangaCarta

@Suite struct SourceCapabilityTests {
    @Test func capabilitiesDispatchThroughExistential() {
        let local: any MangaSource = LocalSource(store: .shared)
        #expect(!local.supportsSearch)
        #expect(!local.participatesInExternalMatching)
    }
}
