import Foundation
import Testing
@testable import MangaCarta

struct LocalImportBannerTests {
    @Test func accessibilityTextNamesFileFormatAndProgress() {
        let progress = LocalImportProgress(fileName: "Long name.cbr", completed: 12, total: 180, format: .rar)
        #expect(LocalImportBannerText.label(progress) == "Importing Long name.cbr, RAR")
        #expect(LocalImportBannerText.value(progress, completedFiles: 2, totalFiles: 8) == "File 3 of 8, page 12 of 180")
        #expect(LocalImportBannerText.label(nil) == "Preparing import")
        #expect(LocalImportBannerText.label(.init(fileName: "book.cbz", completed: 1, total: 2)) == "Importing book.cbz, ZIP")
    }

    @Test @MainActor func errorsAreAnnouncedOnceAtBatchEndAndCanBeDismissed() async throws {
        let root = TestDirectory("LocalImportBannerTests").url
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = TestDefaults("LocalImportBannerTests")
        defer { suite.remove() }
        let store = LocalLibraryStore(root: root.appendingPathComponent("library"))
        let works = WorkStore(directory: root.appendingPathComponent("works"))
        let library = LibraryStore(defaults: suite.defaults, works: works)
        let registry = SourceRegistry(sources: [LocalSource(store: store)], defaults: suite.defaults)
        var announcements: [String] = []
        let model = LocalImportViewModel(announce: { announcements.append($0) })
        model.configure(registry: registry, library: library, works: works,
                        readingModes: ReadingModeStore(defaults: suite.defaults, works: works))
        let missing = root.appendingPathComponent("missing.cbz")
        await model.importFilesAndWait([missing, missing])
        #expect(model.errors.count == 2)
        #expect(Set(model.messages.map(\.id)).count == 2)
        #expect(announcements.count == 1)
        #expect(announcements.first == model.errors.joined(separator: ". "))
        model.dismissMessages()
        #expect(model.errors.isEmpty)
        #expect(model.messages.isEmpty)
        #expect(announcements.count == 1)
    }
}
