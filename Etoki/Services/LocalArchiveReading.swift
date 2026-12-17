import Foundation

/// One archive member as the importer sees it. `index` is the archive ordinal, so two members
/// with the same name are never confused with each other.
struct LocalArchiveEntry: Sendable, Equatable {
    let index: Int
    let path: String
    let isDirectory: Bool
    let compressedSize: UInt64
    let uncompressedSize: UInt64
}

struct LocalArchiveChapter: Sendable, Equatable {
    let name: String
    let pages: [LocalArchiveEntry]
}

/// The importer's only view of an image archive. No dependency type crosses it.
protocol LocalArchiveReading: Sendable {
    func entries() throws -> [LocalArchiveEntry]
    func data(for entry: LocalArchiveEntry) throws -> Data
    func chapters() throws -> [LocalArchiveChapter]
}

/// ZIP through the seam. Selection stays the existing `ZipArchiveReader.chapters()` so its
/// prefix sniffing and ordering are unchanged; entries map back by ordinal.
struct ZIPLocalArchiveReader: LocalArchiveReading {
    let reader: ZipArchiveReader
    private let zipEntries: [ZipArchiveReader.Entry]

    init(reader: ZipArchiveReader) {
        self.reader = reader
        self.zipEntries = reader.listEntries()
    }

    init(url: URL, limits: ZipArchiveReader.Limits = ZipArchiveReader.Limits()) throws {
        self.init(reader: try ZipArchiveReader(url: url, limits: limits))
    }

    func entries() -> [LocalArchiveEntry] {
        zipEntries.enumerated().map { Self.entry($0.element, index: $0.offset) }
    }

    func data(for entry: LocalArchiveEntry) throws -> Data {
        guard zipEntries.indices.contains(entry.index), zipEntries[entry.index].name == entry.path else {
            throw ZipArchiveError.corrupt
        }
        return try reader.data(for: zipEntries[entry.index])
    }

    func chapters() throws -> [LocalArchiveChapter] {
        try reader.chapters().map { chapter in
            LocalArchiveChapter(name: chapter.name, pages: try chapter.pages.map { page in
                guard let index = zipEntries.firstIndex(of: page) else { throw ZipArchiveError.corrupt }
                return Self.entry(page, index: index)
            })
        }
    }

    private static func entry(_ entry: ZipArchiveReader.Entry, index: Int) -> LocalArchiveEntry {
        LocalArchiveEntry(index: index, path: entry.name, isDirectory: entry.isDirectory,
                          compressedSize: entry.compressedSize, uncompressedSize: entry.uncompressedSize)
    }
}
