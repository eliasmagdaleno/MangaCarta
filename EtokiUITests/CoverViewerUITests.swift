import XCTest

/// The rotating cover on the title page, over a local import, so it needs no network.
final class CoverViewerUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    func testOpenTurnFaceForwardAndClose() throws {
        let app = launch()
        attach(app, "1-page")
        let book = open(app)
        XCTAssertEqual(book.value as? String, "Front")
        XCTAssertTrue(book.label.hasPrefix("Cover of "), book.label)
        attach(app, "2-open")

        // A slow, held drag: no flick, so the book stays where the finger leaves it.
        turn(book, by: -0.5)
        try waitForFacing("Side", book)
        attach(app, "3-spine")
        turn(book, by: -0.5)
        try waitForFacing("Back", book)
        attach(app, "4-back")

        book.doubleTap()
        try waitForFacing("Front", book)
        turn(book, by: 0.35)
        attach(app, "5-pages")

        app.buttons["coverCloseButton"].tap()
        XCTAssertTrue(book.waitForNonExistence(timeout: 5))
        let cover = app.buttons["detailCover"]
        XCTAssertTrue(cover.waitForExistence(timeout: 5))
        XCTAssertTrue(cover.isHittable, "the cover is back on the page")
        attach(app, "6-closed")
    }

    /// The book is laid out again for the new size, whole and centered, both ways round.
    func testRotatingTheDeviceKeepsTheBookOnScreen() throws {
        let app = launch()
        let book = open(app)
        turn(book, by: -0.3)
        for (index, orientation) in [UIDeviceOrientation.landscapeLeft, .portrait].enumerated() {
            XCUIDevice.shared.orientation = orientation
            settle()
            let screen = app.windows.firstMatch.frame
            XCTAssertEqual(screen.width > screen.height, orientation.isLandscape, "the app turned: \(screen)")
            XCTAssertTrue(screen.contains(book.frame), "\(book.frame) in \(screen)")
            XCTAssertEqual(book.frame.midX, screen.midX, accuracy: 2)
            XCTAssertTrue(app.buttons["coverCloseButton"].isHittable)
            attach(app, "\(index + 1)-turned")
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        settle()
        app.buttons["coverCloseButton"].tap()
        XCTAssertTrue(book.waitForNonExistence(timeout: 5))
        attach(app, "3-closed")
    }

    func testCoverViewerPassesTheAccessibilityAudit() throws {
        for (index, size) in ["UICTContentSizeCategoryL", "UICTContentSizeCategoryAccessibilityXXXL"].enumerated() {
            let app = launch(["-UIPreferredContentSizeCategoryName", size])
            attach(app, "\(index + 1)a-page")
            _ = open(app)
            attach(app, "\(index + 1)b-open")
            // The two types left out misfire here; see `AccessibilityAuditUITests`.
            try app.performAccessibilityAudit(for: XCUIAccessibilityAuditType.all.subtracting([.contrast, .textClipped])) { issue in
                XCTFail("[\(size)] \(issue.compactDescription): '\(issue.element?.label ?? "no element")'")
                return true
            }
            app.terminate()
        }
    }

    // MARK: - Helpers

    private func launch(_ arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-local-import", "-uitest-import-fixture", "deflated"] + arguments
        app.launchEnvironment["MANGACARTA_UI_TEST_STORAGE_ID"] = UUID().uuidString
        // `TEST_RUNNER_COVER_FIXTURE` swaps in a real cover when a person is judging the look.
        app.launchEnvironment["MANGACARTA_UI_FIXTURE_BASE64"] =
            ProcessInfo.processInfo.environment["COVER_FIXTURE"] ?? LocalImportUITests.fixtureBase64
        app.launch()
        // An iPad's tab bar is not always reported as one.
        let tab = app.tabBars.buttons["Library"]
        (tab.waitForExistence(timeout: 5) ? tab : app.buttons["Library"].firstMatch).tap()
        let card = app.buttons["libraryCoverCard"]
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        card.tap()
        XCTAssertTrue(app.buttons["detailCover"].waitForExistence(timeout: 15))
        settle()
        return app
    }

    private func open(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["detailCover"].tap()
        let book = app.images["coverBook"]
        XCTAssertTrue(book.waitForExistence(timeout: 5))
        settle()
        XCTAssertLessThan(book.frame.width, app.windows.firstMatch.frame.width * 0.8,
                          "VoiceOver outlines the book, not the screen: \(book.frame)")
        return book
    }

    /// Drags sideways by a share of the book's width: 1 is half a turn.
    private func turn(_ book: XCUIElement, by share: CGFloat) {
        let start = book.coordinate(withNormalizedOffset: CGVector(dx: 0.5 - share / 2, dy: 0.5))
        let end = book.coordinate(withNormalizedOffset: CGVector(dx: 0.5 + share / 2, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        settle()
    }

    /// Longer than the lift, and than `CoverTurn.settleDuration`.
    private func settle() { Thread.sleep(forTimeInterval: 1.5) }

    private func waitForFacing(_ side: String, _ book: XCUIElement) throws {
        let facing = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", side), object: book)
        XCTAssertEqual(XCTWaiter.wait(for: [facing], timeout: 5), .completed,
                       "expected \(side), got \(book.value ?? "nothing")")
        settle()
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
