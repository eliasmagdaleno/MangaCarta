import XCTest
@testable import Etoki

final class WidgetDeepLinkTests: XCTestCase {
    func testRoundTrips() {
        let id = UUID()
        for link in [WidgetDeepLink.work(id), .updates(id), .library] {
            XCTAssertEqual(WidgetDeepLink.parse(link.url), link)
        }
    }

    func testRejectsOtherAndMalformedURLs() {
        let id = UUID().uuidString
        for text in ["mangareader://oauth/mal", "file:///tmp/book.cbz", "https://widget/library",
                     "mangareader://other/library", "mangareader://widget/work/nope",
                     "mangareader://widget/work/\(id)/extra", "mangareader://widget/library/",
                     "mangareader://widget/library?q=1", "mangareader://widget/library#fragment",
                     "mangareader://user@widget/library", "mangareader://widget:80/library"] {
            XCTAssertNil(WidgetDeepLink.parse(URL(string: text)!), text)
        }
    }
}
