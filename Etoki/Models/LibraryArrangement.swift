import Foundation

enum LibrarySort: String, CaseIterable, Identifiable {
    case added, lastRead, title, unread

    static let storageKey = "library.sort"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .added: return "Recently added"
        case .lastRead: return "Recently read"
        case .title: return "Title"
        case .unread: return "Most unread"
        }
    }
}

/// What the Library shows and in which order. Pure, so it is tested without a view.
struct LibraryArrangement {
    var query = ""
    var sort = LibrarySort.added
    var unreadOnly = false

    /// `items` arrive newest first, which is what `.added` keeps and how ties are settled.
    ///
    /// The closures are asked only for what the arrangement needs: an unread count walks the
    /// whole history, and the usual Library, unfiltered and in saved order, needs none.
    func apply(to items: [LibraryItem], otherTitles: (LibraryItem) -> [String],
               unread: (LibraryItem) -> Int, lastRead: (LibraryItem) -> Date?) -> [LibraryItem] {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        var shown = items
        if !words.isEmpty {
            shown = shown.filter { item in
                ([item.title] + otherTitles(item)).contains { title in
                    words.allSatisfy { title.localizedStandardContains($0) }
                }
            }
        }
        if unreadOnly { shown = shown.filter { unread($0) > 0 } }
        switch sort {
        case .added: break
        case .title: shown.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .unread: shown = Self.descending(shown, by: unread)
        case .lastRead: shown = Self.descending(shown) { lastRead($0) ?? .distantPast }
        }
        return shown.filter(\.isPinned) + shown.filter { !$0.isPinned }
    }

    /// Computes each value once, and keeps the incoming order between equals.
    private static func descending<Value: Comparable>(_ items: [LibraryItem],
                                                      by value: (LibraryItem) -> Value) -> [LibraryItem] {
        let values = items.map(value)
        let order = items.indices.sorted { values[$0] == values[$1] ? $0 < $1 : values[$0] > values[$1] }
        return order.map { items[$0] }
    }
}
