import Foundation
import Testing
@testable import Etoki

struct LocalFolderScanTests {
    // Every decision row in §5.5, with literal expected import paths and missing flags.
    @Test func reconcileTable() {
        let old = entry("a.cbz", item: "copy")
        var failed = entry("a.cbz")
        failed.failure = "Corrupt archive"
        let cases: [ReconcileCase] = [
            .init(old, file("a.cbz"), true, false, ["copy"], [], false),
            .init(old, file("a.cbz"), true, false, [], [], false),
            .init(failed, file("a.cbz"), true, false, [], [], false),
            .init(failed, file("a.cbz"), true, true, [], ["a.cbz"], false),
            .init(nil, file("a.cbz"), true, false, [], ["a.cbz"], false),
            .init(old, file("a.cbz", size: 20), true, false, ["copy"], ["a.cbz"], false),
            .init(old, file("a.cbz", time: 2), true, false, ["copy"], ["a.cbz"], false),
            .init(nil, file("a.cbz", waiting: true), true, false, [], [], false),
            .init(nil, file("a.cbz", waiting: true), true, true, [], ["a.cbz"], false),
            .init(old, nil, true, false, ["copy"], [], true),
            .init(old, nil, false, false, ["copy"], [], false)
        ]
        for row in cases {
            let result = LocalFolderReconciler.reconcile(entries: row.old.map { [$0] } ?? [],
                scan: .init(files: row.found.map { [$0] } ?? [], isComplete: row.complete),
                existingItemIds: row.copies, isReaderScan: row.reader)
            #expect(result.imports.map(\.path) == row.imports)
            #expect((result.entries.first?.isMissing ?? false) == row.missing)
            #expect(result.waitingCount == (row.found?.isWaiting == true ? 1 : 0))
        }
    }

    @Test func missingIsNonDestructive() {
        let result = reconcile([entry("gone.cbz", item: "copy")], [])
        #expect(result.entries.count == 1)
        #expect(result.entries.first?.itemId == "copy")
        #expect(result.entries.first?.isMissing == true)
    }

    @Test func incompleteScanMarksNothingMissing() {
        var missing = entry("already-missing.cbz", item: "older")
        missing.isMissing = true
        let result = LocalFolderReconciler.reconcile(entries: [entry("a.cbz", item: "copy"), missing],
            scan: .init(files: [], isComplete: false), existingItemIds: ["copy", "older"], isReaderScan: false)
        #expect(result.entries.map(\.isMissing) == [false, true])
        var duplicate = entry("old.cbz", item: "same")
        duplicate.isMissing = true
        let partial = LocalFolderReconciler.reconcile(entries: [duplicate, entry("new.cbz", item: "same")],
            scan: .init(files: [file("new.cbz")], isComplete: false), existingItemIds: ["same"], isReaderScan: false)
        #expect(partial.entries.map(\.path) == ["old.cbz", "new.cbz"])
    }

    @Test func deletedCopyIsNotImportedAgain() {
        let result = LocalFolderReconciler.reconcile(entries: [entry("a.cbz", item: "deleted")],
            scan: .init(files: [file("a.cbz")], isComplete: true), existingItemIds: [], isReaderScan: true)
        #expect(result.imports.isEmpty)
        #expect(result.entries.first?.itemId == "deleted")
    }

    @Test func movedFileIsNotMissing() {
        let result = reconcile([entry("old.cbz", item: "same")], [file("new.cbz")])
        let linked = LocalFolderReconciler.recordImport(file("new.cbz"), itemId: "same", entries: result.entries)
        #expect(linked.map(\.path) == ["new.cbz"])
        #expect(linked.first?.isMissing == false)
        // One of two already-linked paths disappears; the other still represents the copy.
        let duplicate = reconcile([entry("old.cbz", item: "same"), entry("new.cbz", item: "same")], [file("new.cbz")])
        #expect(duplicate.entries.map(\.path) == ["new.cbz"])
    }

    @Test func changedFileKeepsOlderIdsAndSameIdDoesNotAddOne() {
        var old = entry("a.cbz", item: "v2")
        old.olderItemIds = ["v1"]
        let changed = file("a.cbz", size: 20)
        let plan = reconcile([old], [changed])
        #expect(plan.entries.first?.size == 10) // fingerprint advances only after the import finishes
        let imported = LocalFolderReconciler.recordImport(changed, itemId: "v3", entries: plan.entries)
        #expect(imported.first?.olderItemIds == ["v1", "v2"])
        #expect(imported.first?.size == 20)
        let same = LocalFolderReconciler.recordImport(changed, itemId: "v2", entries: [old])
        #expect(same.first?.olderItemIds == ["v1"])
        #expect(same.first?.itemId == "v2")
    }

    @Test func recordsFailuresWithoutLosingCopiesAndRetriesOnlyOnRequest() {
        let changed = file("a.cbz", size: 20)
        let failed = LocalFolderReconciler.recordFailure(changed, message: "Bad archive", entries: [entry("a.cbz", item: "v1")])
        #expect(failed.first?.itemId == "v1")
        #expect(failed.first?.failure == "Bad archive")
        #expect(reconcile(failed, [changed]).imports.isEmpty)
        let reader = LocalFolderReconciler.reconcile(entries: failed, scan: .init(files: [changed], isComplete: true),
            existingItemIds: ["v1"], isReaderScan: true)
        #expect(reader.imports.map(\.path) == ["a.cbz"])
    }

    @Test func findsNestedComicsInNaturalOrder() throws {
        try withFolder { root in
            try write(root, "Vol 10/a.CBZ")
            try write(root, "Vol 2/b.epub")
            try write(root, "Vol 2/a.rar")
            try write(root, "root.zip")
            let result = LocalFolderScanner().scan(root)
            #expect(result.isComplete)
            #expect(result.files.map(\.path) == ["root.zip", "Vol 2/a.rar", "Vol 2/b.epub", "Vol 10/a.CBZ"])
            #expect(result.files.allSatisfy { $0.size == 1 && $0.modifiedAt > 0 })
        }
    }

    @Test func backslashNameDoesNotMakeScanIncomplete() throws {
        try withFolder { root in
            try write(root, "a\\book.cbz")
            let scan = LocalFolderScanner().scan(root)
            #expect(scan.isComplete)
            #expect(scan.files.map(\.path) == ["a\\book.cbz"])
        }
    }

    @Test func ignoresHiddenPackagesAndOtherTypes() throws {
        try withFolder { root in
            for path in [".secret.cbz", ".hidden/book.cbz", "__MACOSX/book.cbz", "Book.epub/page.cbz", "Bundle.app/book.cbz", "x.pdf", "x.jpg", "good.cbr"] {
                try write(root, path)
            }
            #expect(LocalFolderScanner().scan(root).files.map(\.path) == ["good.cbr"])
        }
    }

    @Test func symlinksAreNeverFollowed() throws {
        try withFolder { root in
            try withFolder { outside in
                try write(outside, "outside.cbz")
                try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("file.cbz"),
                    withDestinationURL: outside.appendingPathComponent("outside.cbz"))
                try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("folder"), withDestinationURL: outside)
                try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("loop"), withDestinationURL: root)
                let result = LocalFolderScanner().scan(root)
                #expect(result.isComplete)
                #expect(result.files.isEmpty)
            }
        }
    }

    @Test func relativePathsSurviveAResolvedRoot() throws {
        try withFolder { root in
            try write(root, "nested/a.cbz")
            let alias = root.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: alias) }
            try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: root)
            let result = LocalFolderScanner().scan(alias)
            #expect(result.isComplete)
            #expect(result.files.map(\.path) == ["nested/a.cbz"])
            #expect(result.files.first?.url.resolvingSymlinksInPath() == root.appendingPathComponent("nested/a.cbz").resolvingSymlinksInPath())
        }
    }

    @Test func iCloudPlaceholderIsReportedAsWaiting() throws {
        try withFolder { root in
            try write(root, ".Vol 2.cbz.icloud")
            try write(root, ".notes.pdf.icloud")
            let result = LocalFolderScanner().scan(root)
            #expect(result.files.map(\.path) == ["Vol 2.cbz"])
            #expect(result.files.first?.isWaiting == true)
            #expect(result.files.first?.url.lastPathComponent == "Vol 2.cbz")
            #expect(result.isComplete)
            // Providers can expose a normal file name with ubiquitous status instead.
            try write(root, "Cloud.epub")
            let scanner = LocalFolderScanner(metadata: { url in
                var values = try LocalFolderScanner.resourceValues(url)
                if url.lastPathComponent == "Cloud.epub" { values.isWaiting = true }
                return values
            })
            #expect(scanner.scan(root).files.filter(\.isWaiting).count == 2)
        }
    }

    @Test func limitsMakeTheScanIncomplete() throws {
        try withFolder { root in
            try write(root, "a.cbz")
            try write(root, "b.cbz")
            #expect(LocalFolderScanner(limits: .init(maxArchives: 1)).scan(root).isComplete == false)
            #expect(LocalFolderScanner(limits: .init(maxVisited: 1)).scan(root).isComplete == false)
            var path = ""
            for _ in 0..<17 { path += "d/" }
            try write(root, path + "deep.cbz")
            try write(root, String(path.dropLast(2)) + "boundary.cbz")
            let result = LocalFolderScanner().scan(root)
            #expect(result.isComplete == false)
            #expect(result.files.count == 3)
            #expect(result.files.contains { $0.path.hasSuffix("boundary.cbz") })
            #expect(!result.files.contains { $0.path.hasSuffix("deep.cbz") })
        }
    }

    @Test func anyListingOrMetadataErrorMakesScanIncomplete() throws {
        try withFolder { root in
            try write(root, "good.cbz")
            try write(root, "bad/hidden.cbz")
            let scanner = LocalFolderScanner(listDirectory: { url in
                if url.lastPathComponent == "bad" { throw CocoaError(.fileReadNoPermission) }
                return try LocalFolderScanner.contents(url)
            })
            let result = scanner.scan(root)
            #expect(result.isComplete == false)
            #expect(result.files.map(\.path) == ["good.cbz"])
            let metadataFailure = LocalFolderScanner(metadata: { _ in throw CocoaError(.fileReadUnknown) })
            #expect(metadataFailure.scan(root).isComplete == false)
            #expect(LocalFolderScanner().scan(root.appendingPathComponent("absent")).isComplete == false)
        }
    }

    @Test func leaseStopsAccessExactlyOnce() throws {
        for reason in 0..<3 {
            let resource = FolderResourceDouble()
            let access = LocalFolderAccess(resource: resource)
            do {
                let lease = try access.open(Data())
                if reason == 0 { lease.close(); lease.close() }
                if reason == 1 { throw CocoaError(.fileReadUnknown) }
                if reason == 2 { throw CancellationError() }
            } catch { }
            #expect(resource.counts == [1, 1, 0])
        }
    }

    @Test func staleBookmarkIsRenewed() throws {
        let resource = FolderResourceDouble(stale: true)
        let lease = try LocalFolderAccess(resource: resource).open(Data([1]))
        #expect(lease.refreshedBookmark == Data([2]))
        #expect(resource.counts == [1, 0, 1])
        lease.close()
        #expect(resource.counts == [1, 1, 1])
    }

    @Test func revokedBookmarkIsRecoverable() {
        let resource = FolderResourceDouble(allowed: false)
        #expect(throws: LocalFolderAccessError.permissionLost) { try LocalFolderAccess(resource: resource).open(Data()) }
        #expect(resource.counts == [1, 0, 0])
        #expect(throws: LocalFolderAccessError.permissionLost) { try LocalFolderAccess(resource: resource).makeBookmark(for: resource.url) }
    }

    @Test func bookmarkCreationRequiresOpenAccessAndBalancesErrors() throws {
        let resource = FolderResourceDouble()
        #expect(try LocalFolderAccess(resource: resource).makeBookmark(for: resource.url) == Data([2]))
        #expect(resource.counts == [1, 1, 1])
        let failure = FolderResourceDouble(stale: true, bookmarkFails: true)
        #expect(throws: LocalFolderAccessError.unavailable) { try LocalFolderAccess(resource: failure).open(Data()) }
        #expect(failure.counts == [1, 1, 1])
        #expect(throws: LocalFolderAccessError.unavailable) { try LocalFolderAccess(resource: failure).makeBookmark(for: failure.url) }
        #expect(failure.counts == [2, 2, 2])
    }

    private func entry(_ path: String, item: String? = nil) -> LocalFolderEntry {
        .init(path: path, size: 10, modifiedAt: 1, itemId: item)
    }
    private func file(_ path: String, size: Int64 = 10, time: Int64 = 1, waiting: Bool = false) -> LocalFolderFile {
        .init(url: URL(fileURLWithPath: "/temporary/" + path), path: path, size: size, modifiedAt: time, isWaiting: waiting)
    }
    private func reconcile(_ entries: [LocalFolderEntry], _ files: [LocalFolderFile]) -> LocalFolderReconciliation {
        LocalFolderReconciler.reconcile(entries: entries, scan: .init(files: files, isComplete: true),
            existingItemIds: ["copy", "same", "v1", "v2"], isReaderScan: false)
    }
    private func withFolder(_ body: (URL) throws -> Void) throws {
        let root = TestDirectory("LocalFolderScanTests").url
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try body(root)
    }
    private func write(_ root: URL, _ path: String) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data([1]).write(to: url)
    }
}

private final class FolderResourceDouble: LocalFolderResourceAccessing, @unchecked Sendable {
    let url = URL(fileURLWithPath: "/temporary/folder")
    private let lock = NSLock()
    private var starts = 0
    private var stops = 0
    private var bookmarks = 0
    private let stale: Bool
    private let allowed: Bool
    private let bookmarkFails: Bool
    init(stale: Bool = false, allowed: Bool = true, bookmarkFails: Bool = false) {
        self.stale = stale
        self.allowed = allowed
        self.bookmarkFails = bookmarkFails
    }
    var counts: [Int] { lock.withLock { [starts, stops, bookmarks] } }
    func resolve(_ bookmark: Data) throws -> (url: URL, isStale: Bool) { (url, stale) }
    func start(_ url: URL) -> Bool { lock.withLock { starts += 1; return allowed } }
    func stop(_ url: URL) { lock.withLock { stops += 1 } }
    func bookmark(_ url: URL) throws -> Data {
        try lock.withLock {
            bookmarks += 1
            #expect(starts == stops + 1)
            #expect(url == self.url)
            if bookmarkFails { throw CocoaError(.fileWriteUnknown) }
            return Data([2])
        }
    }
}

private struct ReconcileCase {
    let old: LocalFolderEntry?
    let found: LocalFolderFile?
    let complete: Bool
    let reader: Bool
    let copies: Set<String>
    let imports: [String]
    let missing: Bool

    init(_ old: LocalFolderEntry?, _ found: LocalFolderFile?, _ complete: Bool, _ reader: Bool,
         _ copies: Set<String>, _ imports: [String], _ missing: Bool) {
        self.old = old
        self.found = found
        self.complete = complete
        self.reader = reader
        self.copies = copies
        self.imports = imports
        self.missing = missing
    }
}
