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

    /// The second link arrives while the first title's page is open, as it does after going
    /// Home and tapping another row. The page must change title, not keep the first one's state.
    func testSecondWorkLinkReplacesTheOpenDetail() {
        let app = launch("two-works")
        let first = app.staticTexts["Fixture Update Title"].firstMatch
        XCTAssertTrue(app.staticTexts["Chapters"].waitForExistence(timeout: 15))
        let second = app.staticTexts["Second Fixture Title"].firstMatch
        XCTAssertTrue(first.isHittable)
        XCTAssertFalse(second.exists)
        XCTAssertTrue(second.waitForExistence(timeout: 15))
        XCTAssertFalse(first.isHittable)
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

    private var unknownLink: URL { URL(string: "mangareader://widget/work/\(UUID().uuidString)")! }

    // The system opens the URL, as it does for a widget tap. `XCUIApplication.open` relaunches
    // the app, and on CI (Xcode 16.4, iOS 26.2) that relaunch never delivered the URL.
    func testUnknownLinkOpensLibrary() {
        let app = launch("none")
        XCTAssertTrue(app.tabBars.buttons["Library"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["libraryMoreMenu"].exists)
        XCUIDevice.shared.system.open(unknownLink)
        XCTAssertTrue(app.buttons["libraryMoreMenu"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Fixture Update Title"))
            .firstMatch.waitForExistence(timeout: 10), "URL opening must retain the isolated fixture")
        XCTAssertFalse(app.staticTexts["From your widget"].exists)
    }

    /// The system starts the app without the fixture arguments, so this only checks the route.
    func testUnknownLinkOpensLibraryFromAClosedApp() {
        let app = launch("none")
        XCTAssertTrue(app.tabBars.buttons["Library"].waitForExistence(timeout: 15))
        app.terminate()
        XCUIDevice.shared.system.open(unknownLink)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15))
        XCTAssertTrue(app.buttons["libraryMoreMenu"].waitForExistence(timeout: 15))
    }
}
