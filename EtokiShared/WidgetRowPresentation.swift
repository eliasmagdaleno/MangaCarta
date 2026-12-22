import Foundation

enum WidgetKind {
    case reading
    case updates

    var title: String { self == .reading ? "Continue Reading" : "New Chapters" }
    var empty: String {
        self == .reading ? "Nothing in progress — open a saved title to see it here" : "No new chapters yet"
    }
    var description: String {
        self == .reading ? "Continue reading your saved titles." : "New chapters from your saved titles."
    }
}

struct WidgetRowPresentation {
    let row: WidgetWorkRow
    let kind: WidgetKind
    static let hint = "Opens in Etoki"

    var title: String {
        if row.isRedacted {
            return kind == .reading ? "A followed title" : "A followed title has new chapters"
        }
        return row.title ?? "A followed title"
    }

    var metadata: String {
        guard !row.isRedacted else { return "" }
        if kind == .updates { return "\(row.newChapterCount) new chapter\(row.newChapterCount == 1 ? "" : "s")" }
        switch row.progress {
        case .inChapter(let chapter, let page, let count):
            return "Ch. \(chapter)" + (count > 0 ? " · p. \(page)/\(count)" : "")
        case .finishedChapter(let chapter, let unread):
            return "Ch. \(chapter) read · " + (unread > 0 ? "\(unread) unread" : "caught up")
        case nil: return ""
        }
    }

    /// The small widget's narrow column has no room for "2 new chapters",
    /// and wraps progress mid-number unless the break is where the dot was.
    var shortMetadata: String {
        !row.isRedacted && kind == .updates ? "\(row.newChapterCount) new"
            : metadata.replacingOccurrences(of: " · ", with: "\n")
    }

    /// Relative time stays in a self-updating Text, never a frozen spoken string.
    var label: String {
        guard !row.isRedacted else { return title }
        if kind == .updates { return "\(title), \(metadata)" }
        switch row.progress {
        case .inChapter(let chapter, let page, let count):
            return "\(title), chapter \(chapter)" + (count > 0 ? ", page \(page) of \(count)" : "")
        case .finishedChapter(let chapter, let unread):
            return "\(title), chapter \(chapter) read, " + (unread > 0 ? "\(unread) unread" : "caught up")
        case nil: return title
        }
    }

    var link: URL { (kind == .reading ? WidgetDeepLink.work(row.id) : .updates(row.id)).url }
    static func more(total: Int) -> String { "+\(max(0, total - 1)) more" }
    static func footer(total: Int) -> String {
        "\(total) title\(total == 1 ? " has" : "s have") new chapters"
    }
}
