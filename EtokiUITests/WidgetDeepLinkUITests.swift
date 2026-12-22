import XCTest

final class WidgetDeepLinkUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    private func launch(_ destination: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-updates-state", "widget-link", "-uitest-widget-destination", destination]
        app.launch()
        return app
    }

    func testWorkLinkOpensDetail() {
        let app = launch("work")
        XCTAssertTrue(app.staticTexts["Chapters"].waitForExistence(timeout: 15))
    }

    func testUpdatesLinkOpensFocusedUpdates() {
        let app = launch("updates")
        XCTAssertTrue(app.staticTexts["From your widget"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["From your notification"].exists)
    }

    func testLibraryLinkOpensLibrary() {
        let app = launch("library")
        XCTAssertTrue(app.buttons["libraryMoreMenu"].waitForExistence(timeout: 15))
    }

    func testUnknownLinkOpensLibrary() {
        // `open` relaunches with the same arguments, so a fixture link would race this URL.
        let app = launch("none")
        XCTAssertTrue(app.tabBars.buttons["Library"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["libraryMoreMenu"].exists)
        app.open(URL(string: "mangareader://widget/work/\(UUID().uuidString)")!)
        XCTAssertTrue(app.buttons["libraryMoreMenu"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Fixture Update Title"))
            .firstMatch.waitForExistence(timeout: 10), "URL opening must retain the isolated fixture")
        XCTAssertFalse(app.staticTexts["From your widget"].exists)
    }
}
