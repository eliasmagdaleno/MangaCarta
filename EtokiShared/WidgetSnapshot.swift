import Foundation

struct WidgetSnapshot: Codable, Equatable {
    static let currentVersion = 1
    let version: Int
    let generatedAt: Date
    var continueReading: [WidgetWorkRow]
    var newChapters: [WidgetWorkRow]
    let newChaptersTotal: Int

    static func read(from url: URL) -> WidgetSnapshot? {
        guard let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(Self.self, from: data),
              snapshot.version == currentVersion else { return nil }
        return snapshot
    }

    func hasSameContent(as other: Self) -> Bool {
        version == other.version && continueReading == other.continueReading
            && newChapters == other.newChapters && newChaptersTotal == other.newChaptersTotal
    }
}

struct WidgetWorkRow: Codable, Equatable, Identifiable {
    let workId: UUID
    let title: String?
    let isRedacted: Bool
    let progress: Progress?
    let newChapterCount: Int
    let date: Date
    var coverFile: String?
    var id: UUID { workId }

    enum Progress: Codable, Equatable {
        case inChapter(chapter: String, page: Int, pageCount: Int)
        case finishedChapter(chapter: String, unread: Int)
    }
}
