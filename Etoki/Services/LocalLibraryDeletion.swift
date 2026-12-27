import Foundation

@MainActor
final class LocalLibraryDeletion {
    private let local: LocalLibraryStore
    private let library: LibraryStore
    private let works: WorkStore
    private let details: LocalDetailsStore?

    init(local: LocalLibraryStore, library: LibraryStore, works: WorkStore, details: LocalDetailsStore? = nil) {
        self.details = details
        self.local = local
        self.library = library
        self.works = works
    }

    func delete(itemId: String) async throws {
        do {
            try await local.delete(itemId: itemId)
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            // The staged copy may already have been removed externally; the catalog and
            // Work still need to converge on the user's requested deletion.
            await local.refreshAuthoritativeChapterSnapshot()
        }
        await LocalImportRegistrar(library: library, works: works, readingModes: nil, details: details)
            .refresh(mangaID: itemId, in: local)
    }

    func deleteImportedFile(itemId: String) async throws {
        guard let record = await local.record(itemId: itemId) else { return }
        let mangaID = LocalImportRegistrar.mangaID(for: record)
        do {
            try await local.delete(itemId: itemId)
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            await local.refreshAuthoritativeChapterSnapshot()
        }
        await LocalImportRegistrar(library: library, works: works, readingModes: nil, details: details)
            .refresh(mangaID: mangaID, in: local)
    }
}
