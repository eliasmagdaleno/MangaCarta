import Foundation

enum WidgetPreviewData {
    static func snapshot(count: Int = 3, redacted: Bool = false, longTitle: Bool = false) -> WidgetSnapshot {
        let rows = (0..<count).map { index in
            WidgetWorkRow(workId: UUID(), title: redacted ? nil : longTitle
                          ? "A very long fictional title that stretches over several lines in this widget" : "The Paper Moon \(index + 1)",
                          isRedacted: redacted,
                          progress: redacted ? nil : .inChapter(chapter: "12", page: 8, pageCount: 20),
                          newChapterCount: 2, date: Date(timeIntervalSince1970: 1_800_000_000), coverFile: nil)
        }
        return WidgetSnapshot(version: 1, generatedAt: .now, continueReading: rows,
                              newChapters: rows, newChaptersTotal: count)
    }
}
