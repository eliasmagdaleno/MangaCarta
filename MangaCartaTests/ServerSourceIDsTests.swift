import Foundation
import Testing
@testable import MangaCarta

@Suite struct ServerSourceIDsTests {
    private let serverID = UUID(uuidString: "AAAAAAAA-BBBB-4CCC-8DDD-EEEEEEEEEEEE")!
    private let uuid = "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee"
    private let origin = URL(string: "http://127.0.0.1:25600/opds/v1.2/catalog")!

    private func mangaID(_ href: String, origin: URL? = nil, key: String? = nil) -> ServerMangaID? {
        ServerMangaID(serverID: serverID, href: href, serverOrigin: origin ?? self.origin, pathKey: key)
    }

    // MARK: Series ids

    @Test func mangaIDKeepsQueryAndPipes() throws {
        let path = "/opds/series/a|b?sort=x|y&page=2"
        for href in [path, "http://127.0.0.1:25600" + path, path + "#top"] {
            let id = try #require(mangaID(href))
            #expect(id.rawValue == "\(uuid)|\(path)")
            #expect(ServerMangaID(rawValue: id.rawValue) == id)
        }
    }

    @Test func mangaIDKeepsTheServersSpelling() {
        #expect(mangaID("/opds/a%20b/{x}?q=%7C")?.path == "/opds/a%20b/{x}?q=%7C")
        #expect(mangaID("/opds/go?to=http://elsewhere.example/x")?.path == "/opds/go?to=http://elsewhere.example/x")
    }

    @Test func mangaIDSurvivesAnAddressChange() throws {
        let moved = try #require(URL(string: "https://komga.example.net"))
        #expect(mangaID("http://127.0.0.1:25600/opds/series/1")
            == mangaID("https://KOMGA.example.net:443/opds/series/1", origin: moved))
    }

    @Test(arguments: [
        "http://192.0.2.1:25600/opds/series/1",     // another host
        "http://127.0.0.1:8080/opds/series/1",      // another port
        "http://127.0.0.1/opds/series/1",           // the default port, not ours
        "https://127.0.0.1:25600/opds/series/1",    // another scheme
        "http://127.0.0.1:25600@192.0.2.1/series",  // our address as a user name
        "//192.0.2.1/opds/series/1",                // scheme-relative
        "http://127.0.0.1:25600//192.0.2.1/series", // would become scheme-relative
        "//\u{FE0F}192.0.2.1/x",                    // the second slash hidden by a combining mark
        "/\u{FE0F}/192.0.2.1/x\n",                  // a control character
        "/\\192.0.2.1/x",                          // a backslash some parsers read as a slash
        "/\t/192.0.2.1/x",                         // a tab some parsers drop
    ])
    func mangaIDRefusesOtherOrigins(_ href: String) {
        #expect(mangaID(href) == nil)
    }

    @Test(arguments: ["", "series/1", "?page=2", "http://127.0.0.1:25600", "mailto:a@example.com"])
    func mangaIDRefusesHrefsWithNoPath(_ href: String) {
        #expect(mangaID(href) == nil)
    }

    @Test(arguments: [
        "", "|", "not-a-uuid|/x", "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee", "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee|",
        "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee|x", "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee|//192.0.2.1/x",
        "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee|//\u{FE0F}192.0.2.1/x",
    ])
    func mangaIDRejectsMalformedRaw(_ raw: String) {
        #expect(ServerMangaID(rawValue: raw) == nil)
    }

    @Test func mangaIDHidesAKeyFollowedByACombiningMark() {
        #expect(mangaID("/api/opds/SECRET\u{301}/series/1", key: "SECRET")?.path.unicodeScalars
            .elementsEqual("/api/opds/{key}\u{301}/series/1".unicodeScalars) == true)
    }

    // MARK: Chapter ids

    @Test func chapterIDRejectsBadCounts() {
        for count in [0, -1] {
            #expect(ServerChapterID(count: count, hrefTemplate: "/b/{pageNumber}", serverOrigin: origin, pathKey: nil) == nil)
        }
        for raw in ["0|/b", "-1|/b", "many|/b", "|/b", "3", "3|", "3|b", "3|//192.0.2.1/b", ""] {
            #expect(ServerChapterID(rawValue: raw) == nil, "\(raw)")
        }
        #expect(ServerChapterID(rawValue: "1|/b")?.count == 1)
    }

    @Test func chapterIDRefusesOtherOrigins() {
        #expect(ServerChapterID(count: 3, hrefTemplate: "http://192.0.2.1:25600/b/{pageNumber}",
                                serverOrigin: origin, pathKey: nil) == nil)
    }
}
