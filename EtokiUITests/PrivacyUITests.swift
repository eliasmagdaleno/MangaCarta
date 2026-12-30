import XCTest

final class PrivacyUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testTheLockCoversTheAppUntilUnlocked() {
        let app = launch(["-uitest-app-lock"])
        let unlock = app.buttons["appLock.unlock"]
        XCTAssertTrue(unlock.waitForExistence(timeout: 15))
        attach(app, "lock-screen")
        unlock.tap()
        XCTAssertTrue(unlock.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.tabButton("Settings").isHittable)

        // Over a sheet too: that is why the lock has its own window.
        app.openTab("Library")
        app.openLibraryMenu()
        app.buttons["Manage Collections"].tap()
        XCTAssertTrue(app.navigationBars.element(boundBy: 0).waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(unlock.waitForExistence(timeout: 10))
        XCTAssertTrue(unlock.isHittable, "the sheet is above the lock")
        attach(app, "lock-over-sheet")
        unlock.tap()
        XCTAssertTrue(unlock.waitForNonExistence(timeout: 5))
    }

    func testPrivateReadingShowsInHistoryAndTurnsOffThere() {
        let app = launch([])
        app.openSettings()
        // An iPad shows one group at a time beside the list of groups.
        let group = app.staticTexts["settings.group.library"]
        if group.exists { group.tap() }
        attach(app, "privacy-settings")
        let toggle = app.switches["settings.privateReading"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        for _ in 0..<4 where !toggle.isHittable { app.swipeUp() }
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        app.openTab("History")
        let off = app.buttons["history.private.off"]
        XCTAssertTrue(off.waitForExistence(timeout: 5))
        attach(app, "private-history")
        XCTAssertTrue(app.staticTexts["Chapters you read now are not added here."].exists)
        off.tap()
        XCTAssertTrue(off.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Open a chapter and it will appear here so you can continue later."].exists)
    }

    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings"] + arguments
        app.launch()
        return app
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
