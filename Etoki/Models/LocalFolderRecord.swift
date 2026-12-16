import Foundation

struct LocalFolderRecord: Codable, Equatable, Sendable {
    let id: UUID
    var bookmark: Data
    var displayName: String
    var importsConfirmed: Bool
    var lastScanAt: Date? = nil
    var entries: [LocalFolderEntry] = []
}

struct LocalFolderEntry: Codable, Equatable, Sendable {
    var path: String
    var size: Int64
    var modifiedAt: Int64
    var itemId: String? = nil
    var olderItemIds: [String] = []
    var failure: String? = nil
    var isMissing = false

    /// Stored paths are components below the bookmark, never another filesystem authority.
    static func isRelativePath(_ path: String) -> Bool {
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        return !path.isEmpty && !path.contains("\\") && !path.contains("\0")
            && components.allSatisfy { !$0.isEmpty && $0 != "." && $0 != ".." }
    }
}

/// Transient scan metadata; the URL never goes into the bookmark store.
struct LocalFolderFile: Equatable, Sendable {
    let url: URL
    let path: String
    let size: Int64
    let modifiedAt: Int64
    let isWaiting: Bool
}

struct LocalFolderScanResult: Equatable, Sendable {
    let files: [LocalFolderFile]
    let isComplete: Bool
}
