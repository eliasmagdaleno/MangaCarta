import Foundation
import Testing
@testable import Etoki

private struct CapabilitySource: MangaSource {
    let id = "capability"
    let name = "Capability"
    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
    func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
    func mangaDetail(id: String) async throws -> MangaDetail { MangaDetail(description: "", authors: [], tags: [], contentRating: nil) }
    func chapters(mangaId: String) async throws -> [Chapter] { [] }
    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }
}

@Suite("SourceCapabilityTests")
struct SourceCapabilityTests {
    @Test func defaultsAreTrueThroughExistential() {
        let source: any MangaSource = CapabilitySource()
        #expect(source.supportsSearch)
        #expect(source.participatesInExternalMatching)
        #expect(source.isBrowsable)
        #expect(source.participatesInUpdates)
    }

    @Test func overrideIsReachedThroughExistential() {
        let source: any MangaSource = LocalSource()
        #expect(!source.supportsSearch)
        #expect(!source.participatesInExternalMatching)
        #expect(source.isBrowsable == false)
        #expect(source.participatesInUpdates == false)
    }

    /// Before the servers are loaded the registry knows none of them, and must still refuse.
    @MainActor @Test func aServerOrImportedTitleIsRefusedEvenWhenItsSourceIsNotRegistered() {
        let defaults = TestDefaults("ExternalMatchingUnregistered")
        defer { defaults.remove() }
        let registry = SourceRegistry(sources: [], defaults: defaults.defaults)
        #expect(!registry.permitsExternalMatching(sourceID: "server:0b0e6c1e-0000-4000-8000-000000000001"))
        #expect(!registry.permitsExternalMatching(sourceID: LocalSource.sourceID))
        #expect(registry.permitsExternalMatching(sourceID: "mangadex"))
    }
}
