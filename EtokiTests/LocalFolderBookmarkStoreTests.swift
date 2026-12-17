import Foundation
import Testing
@testable import Etoki

@MainActor
struct LocalFolderBookmarkStoreTests {
    @Test func roundTripsBookmark() throws {
        let root = TestDirectory("LocalFolderBookmarkStoreTests").url
        defer { try? FileManager.default.removeItem(at: root) }
        let record = LocalFolderRecord(id: UUID(), bookmark: Data([1, 2]), displayName: "Comics", importsConfirmed: true,
            lastScanAt: Date(timeIntervalSince1970: 123), entries: [
                .init(path: "nested/Vol 2.cbz", size: 99, modifiedAt: 100, itemId: "copy", olderItemIds: ["old"], failure: "bad", isMissing: true)
            ])
        let store = LocalFolderBookmarkStore(directory: root)
        try store.save([record])
        #expect(LocalFolderBookmarkStore(directory: root).folders == [record])
        let json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: root.appendingPathComponent("local-folder.json"))) as? [String: Any])
        #expect(json["version"] as? Int == 1)
        try store.save([])
        #expect(LocalFolderBookmarkStore(directory: root).folders.isEmpty)
    }

    @Test func unreadableOrNewerFileIsMovedAside() throws {
        for bytes in [Data("broken".utf8), Data("{\"version\":2,\"folders\":[]}".utf8)] {
            let root = TestDirectory("LocalFolderBookmarkStoreTests").url
            defer { try? FileManager.default.removeItem(at: root) }
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let file = root.appendingPathComponent("local-folder.json")
            try bytes.write(to: file)
            let store = LocalFolderBookmarkStore(directory: root)
            #expect(store.folders.isEmpty)
            #expect(!FileManager.default.fileExists(atPath: file.path))
            let quarantined = try #require(try FileManager.default.contentsOfDirectory(at: root,
                includingPropertiesForKeys: nil).first { $0.lastPathComponent.hasPrefix("local-folder.json.corrupt-") })
            #expect(try Data(contentsOf: quarantined) == bytes)
            // The same store can remember a newly chosen folder after quarantine.
            try store.save([])
            #expect(try Data(contentsOf: quarantined) == bytes)
        }
    }

    @Test func noAbsolutePathIsStored() throws {
        let root = TestDirectory("LocalFolderBookmarkStoreTests").url
        defer { try? FileManager.default.removeItem(at: root) }
        let store = LocalFolderBookmarkStore(directory: root)
        for path in ["/private/folder/book.cbz", "../book.cbz", "a/../../book.cbz", "a//book.cbz", ".", "a/./book.cbz", ""] {
            let record = LocalFolderRecord(id: UUID(), bookmark: Data([1]), displayName: "Comics", importsConfirmed: false,
                entries: [.init(path: path, size: 1, modifiedAt: 1)])
            #expect(throws: LocalFolderBookmarkStore.StoreError.invalidPath) { try store.save([record]) }
            #expect(store.folders.isEmpty)
        }
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("local-folder.json").path))
    }

    @Test func failedQuarantineKeepsBlockingWrites() throws {
        let root = TestDirectory("LocalFolderBookmarkStoreTests").url
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("local-folder.json")
        let original = Data("broken".utf8)
        try original.write(to: file)
        let store = LocalFolderBookmarkStore(directory: root, moveAside: { _, _ in
            throw CocoaError(.fileWriteNoPermission)
        })
        #expect(throws: LocalFolderBookmarkStore.StoreError.unreadable) { try store.save([]) }
        #expect(try Data(contentsOf: file) == original)
    }

    @Test func backslashNameRoundTrips() throws {
        let root = TestDirectory("LocalFolderBookmarkStoreTests").url
        defer { try? FileManager.default.removeItem(at: root) }
        let record = LocalFolderRecord(id: UUID(), bookmark: Data(), displayName: "Comics", importsConfirmed: false,
            entries: [.init(path: "a\\book.cbz", size: 1, modifiedAt: 1)])
        let store = LocalFolderBookmarkStore(directory: root)
        try store.save([record])
        #expect(LocalFolderBookmarkStore(directory: root).folders == [record])
    }

    @Test func failedWriteDoesNotPublishNewState() throws {
        let root = TestDirectory("LocalFolderBookmarkStoreTests").url
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let store = LocalFolderBookmarkStore(directory: root)
        try store.save([])
        try FileManager.default.removeItem(at: root)
        try Data([1]).write(to: root)
        let record = LocalFolderRecord(id: UUID(), bookmark: Data(), displayName: "Comics", importsConfirmed: false)
        #expect(throws: LocalFolderBookmarkStore.StoreError.self) { try store.save([record]) }
        #expect(store.folders.isEmpty)
    }
}
