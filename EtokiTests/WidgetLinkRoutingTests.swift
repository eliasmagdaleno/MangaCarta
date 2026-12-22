import XCTest
@testable import Etoki

@MainActor
final class WidgetLinkRoutingTests: XCTestCase {
    func testSavedMergedUnsavedAndUnknown() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let suite = "widget-routing-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        let works = WorkStore(directory: directory)
        let library = LibraryStore(defaults: defaults, works: works)
        let navigator = WorkNavigator()
        let manga = Manga(id: "fixture", sourceId: "fixture", title: "Fixture", description: "",
                          status: "ongoing", year: nil, coverURL: nil, malId: nil)
        library.toggle(manga)
        let winner = works.mint(from: manga)
        let alternate = Manga(id: "alternate", sourceId: "fixture", title: "Alternate", description: "",
                              status: "ongoing", year: nil, coverURL: nil, malId: nil)
        let loser = works.mint(from: alternate)
        XCTAssertTrue(works.merge(loser, into: winner))
        var selected = false
        func route(_ link: WidgetDeepLink) {
            XCTAssertTrue(WidgetLinkRouter.route(link.url, works: works, library: library,
                                                 navigator: navigator) { selected = true })
        }
        route(.work(loser.raw))
        XCTAssertEqual(navigator.request?.work, winner)
        XCTAssertEqual(navigator.request?.destination, .detail)
        XCTAssertEqual(navigator.request?.origin, .widget)
        route(.updates(winner.raw))
        XCTAssertEqual(navigator.request?.destination, .updates)
        library.toggle(manga)
        route(.work(winner.raw))
        XCTAssertNil(navigator.request)
        route(.updates(UUID()))
        XCTAssertNil(navigator.request)
        route(.library)
        XCTAssertTrue(selected)
    }
}
