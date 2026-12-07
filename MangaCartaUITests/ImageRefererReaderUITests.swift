import XCTest

final class ImageRefererReaderUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testPagedRetryLoadsWithSameSourceReferer() { verifyRetry(mode: "leftToRight") }
    func testWebtoonRetryLoadsWithSameSourceReferer() { verifyRetry(mode: "vertical") }

    private func verifyRetry(mode: String) {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-image-referer-reader", "-uitest-image-referer-mode", mode]
        app.launch()
        let requests = app.staticTexts["refererFixture.requests"]
        XCTAssertTrue(requests.waitForExistence(timeout: 10))
        expectation(for: NSPredicate(format: "label == %@", "attempts=2;invalid=0;successes=0"), evaluatedWith: requests)
        waitForExpectations(timeout: 10)
        attach(app, name: "Referer-\(mode)-before-retry")
        let page = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Page 1 of 1")).firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 5))
        // The production page intentionally exposes one page accessibility element. Its
        // failed-image placeholder centers the real RETRY Button. A tap on the chrome
        // or a fabricated view recreation cannot produce the third transport request.
        page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        expectation(for: NSPredicate(format: "label == %@", "attempts=3;invalid=0;successes=1"), evaluatedWith: requests)
        waitForExpectations(timeout: 10)
        attach(app, name: "Referer-\(mode)-after-retry")
    }

    private func attach(_ app: XCUIApplication, name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = name + "-tree"
        tree.lifetime = .keepAlways
        add(tree)
    }
}
