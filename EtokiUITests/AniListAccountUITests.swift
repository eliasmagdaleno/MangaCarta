import XCTest

final class AniListAccountUITests: XCTestCase {
    private func open(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        app.openSettingsPage("settings.aniList")
        return app
    }

    func testSignedInPageShowsTheAccountAndSignsOut() throws {
        let app = open(["-uitest-anilist"])
        XCTAssertTrue(app.staticTexts["Signed in as Fixture Reader"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.switches["Sync reading progress"].firstMatch.exists)
        add(app.screenshot(named: "anilist-signed-in"))
        try app.performAccessibilityAudit(for: [.contrast, .hitRegion, .sufficientElementDescription, .trait])
        app.buttons["Sign out on this device"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Sign in"].firstMatch.waitForExistence(timeout: 10))
        add(app.screenshot(named: "anilist-signed-out"))
    }

    func testAnEndedSignInAsksAgain() {
        let app = open(["-uitest-anilist", "-uitest-anilist-expired"])
        XCTAssertTrue(app.buttons["Sign in again"].firstMatch.waitForExistence(timeout: 10))
        add(app.screenshot(named: "anilist-expired"))
    }
}

private extension XCUIApplication {
    func screenshot(named name: String) -> XCTAttachment {
        let attachment = XCTAttachment(screenshot: screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        return attachment
    }
}
