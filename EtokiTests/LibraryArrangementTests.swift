import Foundation
import Testing
@testable import Etoki

struct LibraryArrangementTests {
    private let items = ["Délicieux", "Alpha 10", "Alpha 2"].map { LibraryItem(id: $0, title: $0, coverURL: nil) }

    private func titles(_ arrangement: LibraryArrangement, other: [String: [String]] = [:],
                        unread: [String: Int] = [:], read: [String: Double] = [:]) -> [String] {
        arrangement.apply(to: items, otherTitles: { other[$0.id] ?? [] }, unread: { unread[$0.id] ?? 0 },
                          lastRead: { read[$0.id].map(Date.init(timeIntervalSince1970:)) }).map(\.title)
    }

    @Test func theDefaultKeepsSavedOrderAndCountsNothing() {
        let shown = LibraryArrangement().apply(to: items, otherTitles: { _ in Issue.record("asked"); return [] },
                                               unread: { _ in Issue.record("asked"); return 0 },
                                               lastRead: { _ in Issue.record("asked"); return nil })
        #expect(shown.map(\.title) == items.map(\.title))
    }

    @Test(arguments: ["delicieux", "DÉLI", "  délicieux "])
    func searchIgnoresCaseAccentsAndSpaces(query: String) {
        #expect(titles(LibraryArrangement(query: query)) == ["Délicieux"])
    }

    @Test func searchNeedsEveryWordInOneTitle() {
        #expect(titles(LibraryArrangement(query: "2 alpha")) == ["Alpha 2"])
        #expect(titles(LibraryArrangement(query: "alpha tasty"), other: ["Alpha 2": ["Tasty"]]).isEmpty)
        #expect(titles(LibraryArrangement(query: "   ")).count == 3)
    }

    @Test func searchFindsATitleByItsOtherName() {
        #expect(titles(LibraryArrangement(query: "tasty"), other: ["Délicieux": ["Tasty"]]) == ["Délicieux"])
    }

    @Test func titlesSortTheWayFilesDo() {
        #expect(titles(LibraryArrangement(sort: .title)) == ["Alpha 2", "Alpha 10", "Délicieux"])
    }

    @Test func unreadAndLastReadSortDownAndKeepSavedOrderBetweenEquals() {
        #expect(titles(LibraryArrangement(sort: .unread), unread: ["Alpha 2": 4]) == ["Alpha 2", "Délicieux", "Alpha 10"])
        #expect(titles(LibraryArrangement(sort: .lastRead), read: ["Alpha 10": 5, "Alpha 2": 9])
            == ["Alpha 2", "Alpha 10", "Délicieux"])
    }

    @Test(arguments: LibrarySort.allCases)
    func pinnedTitlesComeFirstInEverySort(sort: LibrarySort) {
        var pinned = items
        pinned[1].isPinned = true // "Alpha 10" is first in none of the sorts by itself.
        let shown = LibraryArrangement(sort: sort).apply(
            to: pinned, otherTitles: { _ in [] }, unread: { $0.id == "Alpha 2" ? 3 : 0 },
            lastRead: { $0.id == "Alpha 2" ? .now : nil })
        #expect(shown.first?.title == "Alpha 10")
        #expect(shown.dropFirst().map(\.title) == (sort == .added ? ["Délicieux", "Alpha 2"] : ["Alpha 2", "Délicieux"]))
    }

    @Test func aPinIsSavedAndAnOlderLibraryHasNone() throws {
        var item = items[0]
        #expect(try !String(decoding: JSONEncoder().encode(item), as: UTF8.self).contains("isPinned"))
        item.isPinned = true
        #expect(try JSONDecoder().decode(LibraryItem.self, from: JSONEncoder().encode(item)).isPinned)
        #expect(try !JSONDecoder().decode(LibraryItem.self, from: Data(#"{"id":"a","title":"A"}"#.utf8)).isPinned)
    }

    /// Moving a title to another Source, or replacing an imported file, makes a new saved item.
    @MainActor
    @Test func aPinSurvivesTheWaysATitleIsReplaced() throws {
        let suite = "LibraryPin-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = LibraryStore(defaults: defaults)
        func manga(_ id: String) -> Manga {
            Manga(id: id, sourceId: "a", title: id, description: "", status: "", year: nil, coverURL: nil, malId: nil)
        }
        func isPinned(_ id: String) -> Bool { store.item(for: id)?.isPinned == true }
        store.toggle(manga("one"))
        store.toggle(manga("two"))
        store.setPinned(true, for: try #require(store.item(for: "one")))
        #expect(isPinned("one") && !isPinned("two"))
        #expect(LibraryStore(defaults: defaults).item(for: "one")?.isPinned == true)

        store.updateLocalItem(id: "one", title: "One", coverURL: nil, chapterNumbers: ["1"])
        #expect(isPinned("one"))
        store.moveItem(from: "one", to: "three", title: "Three", coverURL: nil, chapterNumbers: ["1"])
        #expect(isPinned("three"))
        store.repointItem(from: ListingKey(sourceId: "a", mangaId: "three"), to: ListingKey(sourceId: "b", mangaId: "four"))
        #expect(isPinned("four"))
        store.mergeItems(from: ListingKey(sourceId: "b", mangaId: "four"), into: ListingKey(sourceId: "a", mangaId: "two"))
        #expect(isPinned("two") && store.items.count == 1)
    }

    @Test func unreadOnlyHidesWhatIsRead() {
        #expect(titles(LibraryArrangement(unreadOnly: true), unread: ["Alpha 10": 1]) == ["Alpha 10"])
    }
}
