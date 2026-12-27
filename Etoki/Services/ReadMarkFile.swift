//
//  ReadMarkFile.swift
//  Etoki
//
//  Read marks on disk. They used to sit in `UserDefaults`, but iOS refuses to store more than about
//  4 MB there for the whole app. One large import can pass that, and then the Library stops saving too.
//

import Foundation

struct ReadMarkFile {
    static let name = "read-marks.json"

    let url: URL

    init(directory: URL) { url = directory.appendingPathComponent(Self.name) }

    private struct TitleKey: Hashable { let mangaId: String; let sourceId: String? }

    /// One title's marks. Naming the title once instead of per chapter makes the file a quarter of
    /// the size. `sourceId` keeps its name because the identity migrations look for it.
    private struct Title: Codable {
        let mangaId: String
        let sourceId: String?
        var chapterIds: [String]
        var numbers: [String]
    }

    func read() -> [ReadMark]? { (try? Data(contentsOf: url)).flatMap(Self.decode) }

    func write(_ marks: [ReadMark]) -> Bool {
        guard let data = try? Self.encode(marks) else { return false }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        return (try? data.write(to: url, options: .atomic)) != nil
    }

    static func canRead(_ data: Data) -> Bool { decode(data) != nil }

    static func encode(_ marks: [ReadMark]) throws -> Data {
        var titles: [Title] = []
        var positions: [TitleKey: Int] = [:]
        for mark in marks {
            let key = TitleKey(mangaId: mark.mangaId, sourceId: mark.sourceId)
            if let position = positions[key] {
                titles[position].chapterIds.append(mark.chapterId)
                titles[position].numbers.append(mark.chapterNumber)
            } else {
                positions[key] = titles.count
                titles.append(Title(mangaId: mark.mangaId, sourceId: mark.sourceId,
                                    chapterIds: [mark.chapterId], numbers: [mark.chapterNumber]))
            }
        }
        return try JSONEncoder().encode(titles)
    }

    static func decode(_ data: Data) -> [ReadMark]? {
        guard let titles = try? JSONDecoder().decode([Title].self, from: data),
              titles.allSatisfy({ $0.chapterIds.count == $0.numbers.count }) else { return nil }
        return titles.flatMap { title in
            zip(title.chapterIds, title.numbers).map {
                ReadMark(mangaId: title.mangaId, chapterId: $0, chapterNumber: $1, sourceId: title.sourceId)
            }
        }
    }
}
