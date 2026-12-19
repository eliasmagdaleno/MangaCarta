import XCTest

final class LocalFolderUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    func testConfirmScanAndRead() {
        let app = launch("asking")
        tap(app, "localFolderConfirm")
        XCTAssertTrue(app.buttons["localFolderScan"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Library"].tap()
        let card = app.buttons["libraryCoverCard"]
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        card.tap()
        let start = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Start Reading'")).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        XCTAssertTrue(app.descendants(matching: .any)["Page 1 of 2"].waitForExistence(timeout: 10))
    }

    func testMissingFileKeepsCopyUntilDeleted() {
        let app = launch("missing")
        tap(app, "localFolderFiles")
        XCTAssertTrue(app.staticTexts["Removed from watched folder"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Import again, Book.cbz"].exists)
        let delete = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Delete imported copy of'")).firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        delete.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.alerts.staticTexts["Your reading history is kept."].exists)
        app.alerts.buttons["Delete imported copy"].tap()
        XCTAssertTrue(app.staticTexts["No files need your attention."].waitForExistence(timeout: 10))
        app.tabBars.buttons["Library"].tap()
        XCTAssertTrue(app.staticTexts["Your library is empty"].waitForExistence(timeout: 10))
    }

    func testLostFolderOffersChooseAgainAtLargestText() {
        let app = launch("lost", largest: true)
        let status = app.staticTexts["localFolderStatus"]
        XCTAssertTrue(status.waitForExistence(timeout: 10))
        XCTAssertTrue(status.label.contains("Your imported comics are still here"))
        tap(app, "localFolderChoose")
        XCTAssertTrue(app.buttons["localFolderConfirm"].waitForExistence(timeout: 10)
            || app.buttons["localFolderScan"].waitForExistence(timeout: 10))
    }

    func testFolderScreensPassAccessibilityAudit() throws {
        continueAfterFailure = true
        for appearance in ["light", "dark"] {
            for state in ["none", "asking", "idle", "waiting", "scanning", "lost"] {
                let app = launch(state, largest: true, appearance: appearance)
                let status = app.staticTexts["localFolderStatus"]
                XCTAssertTrue(status.waitForExistence(timeout: 10))
                for _ in 0..<6 where !status.isHittable { app.swipeUp() }
                let capture = XCTAttachment(screenshot: app.screenshot())
                capture.name = "watched-folder-\(state)-\(appearance)-largest"
                capture.lifetime = .keepAlways
                add(capture)
                do {
                    try app.performAccessibilityAudit(for: .all.subtracting([.contrast, .textClipped]))
                } catch {
                    XCTFail("Accessibility audit failed for \(state), \(appearance): \(error)")
                }
                app.terminate()
            }
        }
    }

    private func launch(_ state: String, largest: Bool = false, appearance: String = "light") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-local-folder", "-appearanceMode", appearance]
        if largest {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launchEnvironment["MANGACARTA_UI_TEST_STORAGE_ID"] = UUID().uuidString
        app.launchEnvironment["MANGACARTA_UI_FIXTURE_BASE64"] = LocalImportUITests.fixtureBase64
        app.launchEnvironment["ETOKI_FOLDER_STATE"] = state
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Settings"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Settings"].tap()
        let status = app.staticTexts["localFolderStatus"]
        for _ in 0..<8 where !status.isHittable { app.swipeUp() }
        let expected: String
        switch state {
        case "asking": expected = "Copy "
        case "scanning": expected = "Copying "
        case "lost": expected = "Etoki can't open"
        case "none": expected = "Watched folder."
        default: expected = "Checked "
        }
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", expected), object: status)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 15), .completed)
        if state == "waiting" {
            XCTAssertTrue(app.staticTexts["1 file is still in iCloud"].waitForExistence(timeout: 10))
        }
        return app
    }

    private func tap(_ app: XCUIApplication, _ id: String) {
        let button = app.buttons[id]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        for _ in 0..<8 where !button.isHittable { app.swipeUp() }
        button.tap()
    }
}
