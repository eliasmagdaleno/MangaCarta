import Foundation
import Testing
@testable import Etoki

@MainActor
struct AllSourcesSearchTests {
    private struct Source: MangaSource {
        let id: String
        var name: String { id }
        var isNSFW = false
        var canSearch = true
        var supportsSearch: Bool { canSearch }
        var answer: @Sendable (String) async throws -> [String] = { [$0] }

        func search(title: String, limit: Int, offset: Int) async throws -> [Manga] {
            try await answer(title).map {
                Manga(id: $0, sourceId: id, title: $0, description: "", status: "", year: nil, coverURL: nil, malId: nil)
            }
        }
        func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
        func mangaDetail(id: String) async throws -> MangaDetail { throw SourceError.unsupported("detail") }
        func chapters(mangaId: String) async throws -> [Chapter] { [] }
        func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }
    }

    private func settled(_ search: AllSourcesSearch) async {
        for _ in 0..<400 where !search.isFinished { try? await Task.sleep(for: .milliseconds(5)) }
    }

    private func titles(_ search: AllSourcesSearch, _ id: String) -> [String]? {
        guard case .found(let items, _)? = search.sections.first(where: { $0.id == id })?.state else { return nil }
        return items.map(\.title)
    }

    @Test func aFailingSourceDoesNotHideTheOthers() async {
        let search = AllSourcesSearch()
        search.search("x", in: [Source(id: "bad", answer: { _ in throw URLError(.timedOut) }), Source(id: "good")])
        #expect(search.sections.map(\.state) == [.loading, .loading])
        await settled(search)
        #expect(titles(search, "good") == ["x"])
        guard case .failed = search.sections[0].state else { Issue.record("not failed"); return }
        #expect(!search.foundNothing)
    }

    @Test func aSourceThatCancelsItselfStillSettles() async {
        let search = AllSourcesSearch()
        search.search("x", in: [Source(id: "a", answer: { _ in throw CancellationError() })])
        await settled(search)
        #expect(search.isFinished)
    }

    @Test func aSlowOldSearchNeverReplacesANewOne() async {
        let search = AllSourcesSearch()
        let source = Source(id: "a", answer: { query in
            // Ignores cancellation, as a badly behaved Source may.
            if query == "old" { await Task.detached { try? await Task.sleep(for: .milliseconds(120)) }.value }
            return [query]
        })
        search.search("old", in: [source])
        search.search("new", in: [source])
        await settled(search)
        try? await Task.sleep(for: .milliseconds(200))
        #expect(titles(search, "a") == ["new"])
    }

    @Test func nothingAnywhereSaysSoAndRepeatsAreDropped() async {
        let search = AllSourcesSearch()
        search.search("x", in: [Source(id: "a", answer: { _ in [] })])
        #expect(!search.foundNothing)
        await settled(search)
        #expect(search.foundNothing)
        search.search("x", in: [Source(id: "a", answer: { _ in ["same", "same"] })])
        await settled(search)
        #expect(titles(search, "a") == ["same"])
    }

    @Test func allAsksOnlyVisibleSourcesThatCanSearch() async throws {
        let defaults = try #require(UserDefaults(suiteName: "AllSourcesSearchTests-\(UUID().uuidString)"))
        let registry = SourceRegistry(sources: [Source(id: "a"), Source(id: "adult", isNSFW: true),
                                                Source(id: "mute", canSearch: false), Source(id: "b")], defaults: defaults)
        let vm = SearchViewModel(registry: registry, debounce: .zero)
        var adult = false
        vm.includesAdult = { adult }
        vm.selectAll()
        #expect(vm.all.sections.isEmpty)
        vm.queryChanged("x")
        for _ in 0..<200 where vm.all.sections.isEmpty { try? await Task.sleep(for: .milliseconds(5)) }
        #expect(vm.all.sections.map(\.id) == ["a", "b"])

        adult = true
        vm.adultContentChanged(searchedSourceIsVisible: true, fallbackID: "a")
        #expect(vm.all.sections.map(\.id) == ["a", "adult", "b"])

        vm.selectSource(id: "b")
        #expect(!vm.searchesAll && vm.all.sections.isEmpty && vm.source?.id == "b")
        vm.selectAll()
        vm.queryChanged("")
        #expect(vm.all.sections.isEmpty && !vm.hasSearched)
    }
}
