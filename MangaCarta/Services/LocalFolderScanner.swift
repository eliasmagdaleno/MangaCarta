import Foundation

struct LocalFolderScanner: Sendable {
    struct Limits: Sendable {
        var maxArchives = 10_000
        var maxVisited = 100_000
        var maxDepth = 16
    }

    struct Metadata: Sendable {
        var isDirectory: Bool
        var isRegularFile: Bool
        var isSymbolicLink: Bool
        var isHidden: Bool
        var isPackage: Bool
        var size: Int64
        var modifiedAt: Int64
        var isWaiting: Bool
    }

    private let limits: Limits
    private let listDirectory: @Sendable (URL) throws -> [URL]
    private let metadata: @Sendable (URL) throws -> Metadata

    init(limits: Limits = .init(),
         listDirectory: @escaping @Sendable (URL) throws -> [URL] = LocalFolderScanner.contents,
         metadata: @escaping @Sendable (URL) throws -> Metadata = LocalFolderScanner.resourceValues) {
        self.limits = limits
        self.listDirectory = listDirectory
        self.metadata = metadata
    }

    static func contents(_ url: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: Array(keys))
    }

    static func resourceValues(_ url: URL) throws -> Metadata {
        let values = try url.resourceValues(forKeys: keys)
        return Metadata(isDirectory: values.isDirectory == true, isRegularFile: values.isRegularFile == true,
            isSymbolicLink: values.isSymbolicLink == true, isHidden: values.isHidden == true,
            isPackage: values.isPackage == true, size: Int64(values.fileSize ?? 0),
            modifiedAt: Int64(values.contentModificationDate?.timeIntervalSince1970 ?? 0),
            isWaiting: values.ubiquitousItemDownloadingStatus == .notDownloaded)
    }

    private static let keys: Set<URLResourceKey> = [
        .isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .isHiddenKey, .isPackageKey,
        .fileSizeKey, .contentModificationDateKey, .ubiquitousItemDownloadingStatusKey
    ]
    private static let extensions: Set<String> = ["cbz", "zip", "cbr", "rar", "epub"]

    func scan(_ root: URL) -> LocalFolderScanResult {
        // Canonicalize the selected root once, not each descendant (which could follow a link).
        let root = root.resolvingSymlinksInPath().standardizedFileURL
        var files: [LocalFolderFile] = []
        var complete = true
        var visited = 0

        func walk(_ directory: URL, depth: Int) {
            let children: [URL]
            do { children = try listDirectory(directory) } catch { complete = false; return }
            for url in children.sorted(by: { Self.naturalLess($0.path, $1.path) }) {
                guard visited < limits.maxVisited else { complete = false; return }
                visited += 1
                if Task.isCancelled { complete = false; return }
                do {
                    let values = try metadata(url)
                    guard values.isSymbolicLink != true else { continue }
                    let name = url.lastPathComponent
                    let placeholder = Self.placeholderName(name)
                    guard name != "__MACOSX",
                          placeholder != nil || (!name.hasPrefix(".") && values.isHidden != true) else { continue }
                    if values.isDirectory == true {
                        // A directory named like an archive is never an archive to copy.
                        guard values.isPackage != true, !Self.extensions.contains(url.pathExtension.lowercased()) else { continue }
                        guard depth < limits.maxDepth else { complete = false; continue }
                        walk(url, depth: depth + 1)
                        continue
                    }
                    guard values.isRegularFile == true else { continue }
                    let logicalURL = placeholder.map { url.deletingLastPathComponent().appendingPathComponent($0) } ?? url
                    guard Self.extensions.contains(logicalURL.pathExtension.lowercased()) else { continue }
                    let rootParts = root.pathComponents
                    let parts = logicalURL.standardizedFileURL.pathComponents
                    guard parts.starts(with: rootParts), parts.count > rootParts.count else { complete = false; continue }
                    let path = parts.dropFirst(rootParts.count).joined(separator: "/")
                    guard LocalFolderEntry.isRelativePath(path) else { complete = false; continue }
                    guard files.count < limits.maxArchives else { complete = false; return }
                    files.append(.init(url: logicalURL, path: path, size: values.size,
                        modifiedAt: values.modifiedAt,
                        isWaiting: placeholder != nil || values.isWaiting))
                } catch { complete = false }
            }
        }
        walk(root, depth: 0)
        return .init(files: files.sorted { Self.naturalLess($0.path, $1.path) }, isComplete: complete)
    }

    private static func placeholderName(_ name: String) -> String? {
        guard name.hasPrefix("."), name.hasSuffix(".icloud") else { return nil }
        let original = String(name.dropFirst().dropLast(".icloud".count))
        guard !original.hasPrefix("."), extensions.contains((original as NSString).pathExtension.lowercased()) else { return nil }
        return original
    }

    private static func naturalLess(_ lhs: String, _ rhs: String) -> Bool {
        let order = lhs.compare(rhs, options: [.numeric, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
        return order == .orderedSame ? lhs < rhs : order == .orderedAscending
    }
}
