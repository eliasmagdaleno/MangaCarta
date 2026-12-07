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
        let retry = app.buttons.matching(NSPredicate(format: "label == %@", "RETRY")).firstMatch
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        let retryLabel = retry.staticTexts["RETRY"]
        XCTAssertTrue(retryLabel.isHittable)
        // In the paged UIKit host the button's reported frame fills the whole page;
        // its center falls in the gap above the label. Tap the visible button label,
        // exercising the production action rather than the background chrome gesture.
        retryLabel.tap()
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
