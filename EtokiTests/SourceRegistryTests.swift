import Combine
import Foundation
import Testing
@testable import Etoki

@MainActor @Suite("SourceRegistryTests")
struct SourceRegistryTests {
    @Test func emptyServerSourcesDoNotPublish() {
        let suite = TestDefaults("empty-server-publication"); defer { suite.remove() }
        let registry = SourceRegistry(sources: [LocalSource()], defaults: suite.defaults)
        var publications = 0
        let subscription = registry.$sources.dropFirst().sink { _ in publications += 1 }
        defer { subscription.cancel() }
        registry.setServerSources([])
        #expect(publications == 0)
    }

    @Test func knownServerIDsWithEmptySourcesStillPublish() {
        let suite = TestDefaults("known-server-publication"); defer { suite.remove() }
        let registry = SourceRegistry(sources: [StubSource(id: "active")], defaults: suite.defaults)
        var publications = 0
        let subscription = registry.$sources.dropFirst().sink { _ in publications += 1 }
        defer { subscription.cancel() }
        registry.setKnownServerSourceIDs(["server:a"])
        registry.setServerSources([])
        #expect(publications == 1)
    }

    @Test func serverChangesPublishAndReplaceInstances() {
        let suite = TestDefaults("server-publication"); defer { suite.remove() }
        suite.defaults.set("server:a", forKey: "source.activeID")
        let registry = SourceRegistry(sources: [LocalSource()], defaults: suite.defaults)
        var publications = 0
        let subscription = registry.$sources.dropFirst().sink { _ in publications += 1 }
        defer { subscription.cancel() }
        registry.setServerSources([])
        let first = StubSource(id: "server:a")
        registry.setServerSources([first])
        #expect(publications == 1)
        #expect(registry.activeSourceID == "server:a")
        #expect((registry.source(id: first.id) as? StubSource) === first)
        let replacement = StubSource(id: first.id)
        registry.setServerSources([replacement])
        #expect(publications == 2)
        #expect((registry.source(id: first.id) as? StubSource) === replacement)
        registry.setServerSources([])
        #expect(publications == 3)
        #expect(registry.source(id: first.id) == nil)
    }

    @Test func unregisteredNonServerStillParticipatesInExternalMatching() {
        let suite = TestDefaults("unknown-external-matching"); defer { suite.remove() }
        let registry = SourceRegistry(sources: [LocalSource()], defaults: suite.defaults)
        registry.setKnownSourceIDs(["disabled-extension"])
        #expect(registry.permitsExternalMatching(sourceID: "mangadex"))
        #expect(registry.permitsExternalMatching(sourceID: "disabled-extension"))
        #expect(registry.permitsExternalMatching(sourceID: "unknown-legacy"))
        #expect(!registry.permitsExternalMatching(sourceID: "local"))
    }

    @Test func unregisteredKnownServerDoesNotParticipateInExternalMatching() {
        let suite = TestDefaults("removed-server-external-matching"); defer { suite.remove() }
        let registry = SourceRegistry(sources: [LocalSource()], defaults: suite.defaults)
        registry.setKnownServerSourceIDs(["server:removed"])
        registry.setKnownSourceIDs([])
        #expect(!registry.permitsExternalMatching(sourceID: "server:removed"))
    }

    @Test func serverSourcesSurviveInstalledSourceChanges() {
        let suite = TestDefaults("server-segment"); defer { suite.remove() }
        let registry = SourceRegistry(sources: [LocalSource()], defaults: suite.defaults)
        registry.setKnownServerSourceIDs(["server:a", "server:b"])
        registry.setServerSources([StubSource(id: "server:a"), StubSource(id: "server:b")])
        registry.activeSourceID = "server:b"
        registry.setInstalledSources([StubSource(id: "installed")])
        registry.setKnownSourceIDs(["installed"])
        registry.setInstalledSources([])
        #expect(registry.sources.map(\.id) == ["local", "server:a", "server:b"])
        #expect(registry.active?.id == "server:b")
        registry.setServerSources([StubSource(id: "server:a")])
        let removed = Manga(id: "listing", sourceId: "server:b", title: "Private", description: "",
                            status: "unknown", year: nil, coverURL: nil, malId: nil)
        #expect(registry.source(for: removed) == nil)
        registry.setKnownSourceIDs([])
        #expect(registry.source(for: removed) == nil)
        registry.setServerSources([StubSource(id: "server:a"), StubSource(id: "server:b")])
        #expect(registry.active?.id == "server:b")
    }

    @Test func activeChoicePersistsThroughTheInjectedSuite() {
        let suite = TestDefaults("SourceRegistryTests")
        defer { suite.remove() }
        let standardValue = UserDefaults.standard.string(forKey: "source.activeID")
        let sources = [StubSource(id: "first"), StubSource(id: "second")]

        let registry = SourceRegistry(sources: sources, defaults: suite.defaults)
        registry.activeSourceID = "second"
        let relaunched = SourceRegistry(sources: sources, defaults: suite.defaults)

        #expect(relaunched.activeSourceID == "second")
        #expect(UserDefaults.standard.string(forKey: "source.activeID") == standardValue)
    }

    @Test func visibleSourcesNeverIncludesLocal() {
        let suite = TestDefaults("SourceRegistryTests"); defer { suite.remove() }
        let registry = SourceRegistry(sources: [LocalSource(), StubSource(id: "mangadex", isNSFW: false)], defaults: suite.defaults)
        #expect(registry.visibleSources(includeAdult: true).map(\.id) == ["mangadex"])
        #expect(!registry.browsableSourceNames.contains("Local"))
    }

    @Test func localIsResolvableById() {
        let suite = TestDefaults("SourceRegistryTests"); defer { suite.remove() }
        let registry = SourceRegistry(sources: [LocalSource(), StubSource(id: "mangadex", isNSFW: false)], defaults: suite.defaults)
        #expect(registry.source(id: "local")?.id == "local")
    }
    @Test func onlyAnAdultOnlySourceAndSwitchOffMeansNoActiveSource() {
        let suite = TestDefaults("SourceRegistryTests"); defer { suite.remove() }
        let registry = SourceRegistry(sources: [LocalSource(), StubSource(id: "a", isNSFW: true)],
                                      defaults: suite.defaults,
                                      showAdultContent: { false })
        #expect(registry.active == nil)
    }

    @Test func onlyAnAdultOnlySourceAndSwitchOnMakesItActive() {
        let suite = TestDefaults("SourceRegistryTests"); defer { suite.remove() }
        let registry = SourceRegistry(sources: [LocalSource(), StubSource(id: "a", isNSFW: true)],
                                      defaults: suite.defaults,
                                      showAdultContent: { true })
        #expect(registry.active?.id == "a")
    }

    @Test func aStoredAdultOnlyChoiceIsNotHonouredWhileTheSwitchIsOff() {
        let suite = TestDefaults("SourceRegistryTests"); defer { suite.remove() }

        var show = true
        let registry = SourceRegistry(sources: [LocalSource(), StubSource(id: "safe"), StubSource(id: "a", isNSFW: true)],
                                      defaults: suite.defaults,
                                      showAdultContent: { show })
        registry.activeSourceID = "a"
        show = false
        #expect(registry.active?.id == "safe")
    }

    @Test func aMixedSourceIsActiveWithTheSwitchOff() {
        let suite = TestDefaults("SourceRegistryTests"); defer { suite.remove() }
        let registry = SourceRegistry(sources: [LocalSource(), StubSource(id: "m", declaresAdultTitles: true)], defaults: suite.defaults,
                                      showAdultContent: { false })
        #expect(registry.active?.id == "m")
    }

    @Test func fallbackPrefersANonAdultSourceEvenWithTheSwitchOn() {
        let suite = TestDefaults("SourceRegistryTests"); defer { suite.remove() }

        let registry = SourceRegistry(sources: [LocalSource(), StubSource(id: "a", isNSFW: true), StubSource(id: "safe")],
                                      defaults: suite.defaults,
                                      showAdultContent: { true })
        registry.activeSourceID = "gone"
        #expect(registry.active?.id == "safe")
    }

    @Test func discoveryRejectsAdultTitlesAndUnknownOrHiddenSources() {
        let suite = TestDefaults("SourceRegistryTests"); defer { suite.remove() }
        let registry = SourceRegistry(sources: [LocalSource(),
                                                StubSource(id: "m", declaresAdultTitles: true),
                                                StubSource(id: "a", isNSFW: true, declaresAdultTitles: true)], defaults: suite.defaults,
                                      showAdultContent: { false })
        #expect(registry.admitsForDiscovery(manga("1", source: "m", rating: "safe")))
        #expect(!registry.admitsForDiscovery(manga("2", source: "m", rating: "erotica")))
        #expect(!registry.admitsForDiscovery(manga("3", source: "m", rating: nil)))
        #expect(!registry.admitsForDiscovery(manga("4", source: "a", rating: "safe")))
        #expect(!registry.admitsForDiscovery(manga("5", source: "gone", rating: nil)))
        #expect(registry.admitsForDiscovery(manga("6", source: "gone", rating: "safe")))
    }
}

private func manga(_ id: String, source: String, rating: String?) -> Manga {
    var value = Manga(id: id, sourceId: source, title: id, description: "",
                      status: "unknown", year: nil, coverURL: nil, malId: nil)
    value.contentRating = rating
    return value
}

private final class StubSource: MangaSource {
    init(id: String, isNSFW: Bool = false, declaresAdultTitles: Bool = false) {
        self.id = id
        self.isNSFW = isNSFW
        self.declaresAdultTitles = declaresAdultTitles
    }
    let id: String
    var name: String { id }
    var isNSFW = false
    var declaresAdultTitles = false
    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
    func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
    func mangaDetail(id: String) async throws -> MangaDetail {
        MangaDetail(description: "", authors: [], tags: [], contentRating: nil)
    }
    func chapters(mangaId: String) async throws -> [Chapter] { [] }
    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }
}
