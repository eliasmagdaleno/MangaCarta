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

    @Test func unreadOnlyHidesWhatIsRead() {
        #expect(titles(LibraryArrangement(unreadOnly: true), unread: ["Alpha 10": 1]) == ["Alpha 10"])
    }
}
