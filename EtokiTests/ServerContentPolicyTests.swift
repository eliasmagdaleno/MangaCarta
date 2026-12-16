import Testing
@testable import MangaCarta

@Suite struct ServerContentPolicyTests {
    @Test func recordedFixturesRemainUnrated() throws {
        for file in ["komga/search-result.xml", "kavita/library.xml", "suwayomi/library-series.xml"] {
            for entry in try OPDSFixture.feed(file).entries {
                #expect(ServerContentPolicy.opdsEvidenceOnly.rating(for: entry) == nil)
            }
        }
    }
    @Test func serverUnknownOverridePreservesExtensionDefaults() {
        #expect(AdultContentFilter.admits(rating: nil, sourceDeclaresAdultTitles: true,
                                         showAdultContent: false, admitsUnratedTitles: true))
        #expect(!AdultContentFilter.admits(rating: nil, sourceDeclaresAdultTitles: true, showAdultContent: false))
        for rating in ["erotica", "pornographic"] {
            #expect(!AdultContentFilter.admits(rating: rating, sourceDeclaresAdultTitles: true,
                                              showAdultContent: false, admitsUnratedTitles: true))
        }
    }
}
