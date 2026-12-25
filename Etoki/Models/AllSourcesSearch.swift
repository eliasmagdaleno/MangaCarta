import Foundation

/// One query put to several Sources at once. Each Source answers in its own section, so a slow or
/// failing one never holds back or hides the others.
@MainActor
final class AllSourcesSearch: ObservableObject {
    enum State: Equatable {
        case loading
        case found([Manga], unreadableRatings: Bool)
        case failed(String)
    }

    struct Section: Identifiable, Equatable {
        let id: String
        let name: String
        var state: State
    }

    @Published private(set) var sections: [Section] = []

    /// A first look, not a list: the section leads to the Source's own full results.
    static let limit = 12

    private var task: Task<Void, Never>?
    private var generation = 0

    var isFinished: Bool { !sections.contains { $0.state == .loading } }

    var foundNothing: Bool {
        isFinished && sections.allSatisfy { if case .found(let items, let withheld) = $0.state { items.isEmpty && !withheld } else { false } }
    }

    func search(_ query: String, in sources: [any MangaSource]) {
        reset()
        generation += 1
        let current = generation
        sections = sources.map { Section(id: $0.id, name: $0.name, state: .loading) }
        task = Task {
            await withTaskGroup(of: Void.self) { group in
                for source in sources {
                    group.addTask { await self.ask(source, query: query, generation: current) }
                }
            }
        }
    }

    func reset() {
        task?.cancel()
        task = nil
        generation += 1
        sections = []
    }

    private func ask(_ source: any MangaSource, query: String, generation asked: Int) async {
        let state: State
        do {
            let page = try await source.listingWindow(operation: "search", query: query, limit: Self.limit, offset: 0)
            // Some Sources repeat a title in one page, which a list keyed by id cannot show.
            var seen = Set<String>()
            state = .found(page.items.filter { seen.insert($0.id).inserted }, unreadableRatings: page.unreadableRatings)
        } catch is CancellationError {
            // Cancelled by a newer search, or the Source gave up on its own. Only the second still
            // has a section to settle.
            state = .failed("This source didn't answer. Try again.")
        } catch {
            state = .failed(error.localizedDescription)
        }
        guard asked == generation, let index = sections.firstIndex(where: { $0.id == source.id }) else { return }
        sections[index].state = state
    }
}
