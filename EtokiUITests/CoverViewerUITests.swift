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
        XCTAssertFalse(app.buttons["chooseCoverButton"].exists, "a local title's Source has no more covers")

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
            try audit(app, size)
            app.terminate()
        }
    }

    // MARK: - Choosing a cover (ADR-0031)

    /// The fixture's own cover is red and volume 5 is blue.
    func testChosenCoverShowsEverywhereSurvivesARelaunchAndCanBeReset() throws {
        var app = launchWithCovers()
        XCTAssertTrue(try waitForBlue(false, in: homeCard(app)))
        openLibraryTitle(app)
        var book = open(app)
        attach(app, "1-choose-button")
        openPicker(app)
        XCTAssertTrue(app.buttons["usualCover"].isSelected)
        attach(app, "2-picker")
        app.buttons["Volume 5"].tap()
        XCTAssertTrue(app.buttons["Volume 5"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(try waitForBlue(true, in: book), "the book turns into the chosen cover")
        attach(app, "3-chosen")
        close(app, book)
        XCTAssertTrue(try waitForBlue(true, in: app.buttons["detailCover"]))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(try waitForBlue(true, in: libraryCard(app)))

        app.terminate()
        app = launchWithCovers(["-uitest-keep-storage"])
        XCTAssertTrue(try waitForBlue(true, in: homeCard(app)), "Home, after a relaunch")
        attach(app, "4-relaunched-home")
        openLibraryTitle(app)
        attach(app, "5-title-page")
        book = open(app)
        openPicker(app)
        XCTAssertTrue(app.buttons["Volume 5"].isSelected)
        XCTAssertFalse(app.buttons["usualCover"].isSelected)
        attach(app, "6-picker-chosen")
        app.buttons["usualCover"].tap()
        XCTAssertTrue(app.buttons["usualCover"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(try waitForBlue(false, in: book))
        close(app, book)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(try waitForBlue(false, in: libraryCard(app)))
    }

    func testChooseCoverStaysClearOfTheBookWhenTheDeviceTurns() throws {
        let app = launchWithCovers()
        openLibraryTitle(app)
        let book = open(app)
        let choose = app.buttons["chooseCoverButton"]
        XCTAssertTrue(choose.waitForExistence(timeout: 5))
        for (index, orientation) in [UIDeviceOrientation.landscapeLeft, .portrait].enumerated() {
            XCUIDevice.shared.orientation = orientation
            settle()
            attach(app, "\(index + 1)a-viewer")
            let screen = app.windows.firstMatch.frame
            XCTAssertEqual(screen.width > screen.height, orientation.isLandscape, "the app turned: \(screen)")
            XCTAssertFalse(choose.frame.intersects(book.frame), "\(choose.frame) over \(book.frame)")
            openPicker(app)
            attach(app, "\(index + 1)b-picker")
            XCTAssertTrue(app.buttons["usualCover"].isHittable)
            app.buttons["Cancel"].tap()
            XCTAssertTrue(app.buttons["usualCover"].waitForNonExistence(timeout: 5))
        }
    }

    func testCoverPickerPassesTheAccessibilityAudit() throws {
        var heights: [String: [CGFloat]] = [:]
        for (index, size) in ["UICTContentSizeCategoryL", "UICTContentSizeCategoryAccessibilityXXXL"].enumerated() {
            let app = launchWithCovers(["-UIPreferredContentSizeCategoryName", size])
            openLibraryTitle(app)
            _ = open(app)
            let choose = app.buttons["chooseCoverButton"]
            XCTAssertTrue(choose.waitForExistence(timeout: 5))
            heights["Choose cover", default: []].append(choose.frame.height)
            attach(app, "\(index + 1)a-viewer")
            try audit(app, size)
            openPicker(app)
            attach(app, "\(index + 1)b-picker")
            for label in ["Usual cover", "In use", "Volume 1"] {
                let text = app.staticTexts[label].firstMatch
                XCTAssertTrue(text.exists, label)
                heights[label, default: []].append(text.frame.height)
            }
            try audit(app, size)
            app.terminate()
        }
        // Stands in for the Dynamic Type check that `audit` leaves out on an iPad.
        for (label, height) in heights {
            XCTAssertGreaterThan(height[1], height[0] * 1.5, "'\(label)' grows with the text size")
        }
    }

    // MARK: - Helpers

    private func audit(_ app: XCUIApplication, _ size: String) throws {
        // The two types left out misfire here; see `AccessibilityAuditUITests`.
        var types = XCUIAccessibilityAuditType.all.subtracting([.contrast, .textClipped])
        // On an iPad the Dynamic Type check itself can hang the app while the cover is up: it runs
        // through the text sizes, and UIKit's own tab bar (`_UIFloatingTabBar`) under the cover then
        // never finishes its layout (iOS 26.5, 2026-12-24: 8 of 58 checks). Over 1,000 changes of
        // the real setting never did it. The picker test measures the text instead.
        if UIDevice.current.userInterfaceIdiom == .pad { types.remove(.dynamicType) }
        try app.performAccessibilityAudit(for: types) { issue in
            // The system caps the size of a navigation bar's own buttons.
            if issue.auditType == .dynamicType, issue.element?.label == "Cancel" { return true }
            // The check grows the text, which pushes lower rows out of an iPad's sheet mid-check.
            // "Usual cover", in the first row, is the same label in the same font.
            if issue.auditType == .dynamicType, issue.element?.label.hasPrefix("Volume ") == true { return true }
            XCTFail("[\(size)] \(issue.compactDescription): '\(issue.element?.label ?? "no element")'")
            return true
        }
    }

    /// Home and the library hold one title whose Source offers six covers.
    private func launchWithCovers(_ arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-updates-state", "continue-reading", "-uitest-covers"] + arguments
        app.launch()
        XCTAssertTrue(homeCard(app).waitForExistence(timeout: 15))
        return app
    }

    private func homeCard(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["continueReadingCard"].firstMatch
    }

    private func libraryCard(_ app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(identifier: "libraryCoverCard")
            .matching(NSPredicate(format: "label BEGINSWITH 'Half Read Fixture'")).firstMatch
    }

    private func openLibraryTitle(_ app: XCUIApplication) {
        tapLibraryTab(app)
        let card = libraryCard(app)
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        card.tap()
        XCTAssertTrue(app.buttons["detailCover"].waitForExistence(timeout: 15))
        settle()
    }

    private func openPicker(_ app: XCUIApplication) {
        let choose = app.buttons["chooseCoverButton"]
        XCTAssertTrue(choose.waitForExistence(timeout: 5))
        choose.tap()
        XCTAssertTrue(app.buttons["usualCover"].waitForExistence(timeout: 5))
        settle()
    }

    private func close(_ app: XCUIApplication, _ book: XCUIElement) {
        app.buttons["coverCloseButton"].tap()
        XCTAssertTrue(book.waitForNonExistence(timeout: 5))
        settle()
    }

    /// Whether the blue cover fills a good part of the element, given time to load.
    private func waitForBlue(_ expected: Bool, in element: XCUIElement) throws -> Bool {
        XCTAssertTrue(element.waitForExistence(timeout: 10))
        for _ in 0..<10 {
            if try (blueShare(of: element) > 0.1) == expected { return true }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return false
    }

    private func blueShare(of element: XCUIElement) throws -> Double {
        let image = try XCTUnwrap(element.screenshot().image.cgImage)
        let side = 40
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let context = try XCTUnwrap(CGContext(data: &pixels, width: side, height: side, bitsPerComponent: 8,
                                              bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        // Spelled out in steps: CI's older compiler gives up on this as one expression.
        var blue = 0
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let red = Int(pixels[index]), green = Int(pixels[index + 1]), blueness = Int(pixels[index + 2])
            if blueness > red + 40, blueness > green + 40 { blue += 1 }
        }
        return Double(blue) / Double(side * side)
    }

    private func tapLibraryTab(_ app: XCUIApplication) {
        // An iPad's tab bar is not always reported as one.
        if app.tabBars.buttons["Library"].waitForExistence(timeout: 5) {
            app.openTab("Library")
        } else {
            app.buttons["Library"].firstMatch.tap()
        }
    }

    private func launch(_ arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-local-import", "-uitest-import-fixture", "deflated"] + arguments
        app.launchEnvironment["MANGACARTA_UI_TEST_STORAGE_ID"] = UUID().uuidString
        // `TEST_RUNNER_COVER_FIXTURE` swaps in a real cover when a person is judging the look.
        app.launchEnvironment["MANGACARTA_UI_FIXTURE_BASE64"] =
            ProcessInfo.processInfo.environment["COVER_FIXTURE"] ?? LocalImportUITests.fixtureBase64
        app.launch()
        tapLibraryTab(app)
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
