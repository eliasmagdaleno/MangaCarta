import Foundation

enum EPUBError: Error, Equatable, Sendable {
    case malformed(String)
    case protected
    case notFixedLayout
    case externalPages
    case tooLarge
}

struct EPUBMetadata: Equatable, Sendable {
    var title: String?
    var creators: [String] = []
    var summary: String?
    var series: String?
    var seriesPosition: String?
    var readingMode: ReadingMode?
}

struct EPUBPackage: Equatable, Sendable {
    let metadata: EPUBMetadata
    let pages: [LocalArchiveEntry]
    let cover: LocalArchiveEntry?
    let skippedPageCount: Int
}
