import XCTest

final class LibraryToolsUITests: XCTestCase {
    func testSearchSortAndUnreadFilter() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-library-migrate", "-library.sort", "title"]
        app.launch()
        app.tabBars.buttons["Library"].tap()
        let cards = app.buttons.matching(identifier: "libraryCoverCard")
        XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: 15))
        let labels = cards.allElementsBoundByIndex.map(\.label)
        XCTAssertGreaterThan(labels.count, 1)
        attach(app, "library-tools")

        app.buttons["libraryMoreMenu"].tap()
        XCTAssertTrue(app.buttons["Unread only"].waitForExistence(timeout: 5))
        attach(app, "library-menu")
        app.buttons["Unread only"].tap()
        let chip = app.buttons["libraryUnreadOnlyChip"]
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        chip.tap()
        XCTAssertTrue(chip.waitForNonExistence(timeout: 5))

        let field = app.searchFields.firstMatch
        if !field.isHittable { app.swipeDown() }
        field.tap()
        field.typeText("zzzz")
        XCTAssertTrue(app.staticTexts["No matching titles"].waitForExistence(timeout: 5))
        attach(app, "library-none")
        app.buttons["Clear search"].tap()
        XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: 5))
    }

    /// The field stays while the covers scroll, and what it finds is on screen, not left above it.
    func testSearchingAScrolledLibraryShowsTheMatches() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-library-migrate", "-library.sort", "title", "-library.coverSize", "large"]
        app.launch()
        app.buttons["Library"].firstMatch.tap()
        let cards = app.buttons.matching(identifier: "libraryCoverCard")
        XCTAssertTrue(cards.firstMatch.waitForExistence(timeout: 15))
        app.swipeUp()
        app.swipeUp()
        attach(app, "library-scrolled")
        XCTAssertTrue(app.searchControl.isHittable, app.debugDescription)
        app.searchControl.tap()
        app.searchFields.firstMatch.typeText("already")
        let match = cards.matching(NSPredicate(format: "label BEGINSWITH 'Already Title'")).firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 5))
        attach(app, "library-scrolled-search")
        XCTAssertTrue(match.isHittable, app.debugDescription)
        // Its top edge too: a kept scroll position leaves the cover cut off under the filters.
        XCTAssertGreaterThanOrEqual(match.frame.minY, app.navigationBars.firstMatch.frame.maxY, app.debugDescription)
        app.endSearch()
        XCTAssertTrue(cards.element(boundBy: 1).waitForExistence(timeout: 5))
        attach(app, "library-cancelled")
        XCTAssertTrue(app.searchControl.isHittable, app.debugDescription)
        XCTAssertTrue(cards.firstMatch.isHittable, app.debugDescription)
    }

    func testPinningMovesATitleToTheFront() {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-library-migrate", "-library.sort", "title"]
        app.launch()
        app.buttons["Library"].firstMatch.tap()
        let cards = app.buttons.matching(identifier: "libraryCoverCard")
        XCTAssertTrue(cards.element(boundBy: 1).waitForExistence(timeout: 15))
        let title = cards.element(boundBy: 1).label.components(separatedBy: ", ")[0]
        XCTAssertFalse(cards.element(boundBy: 0).label.hasPrefix(title))
        toggle(cards.element(boundBy: 1), "Pin to top", in: app)
        let pinned = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title + ", pinned")).firstMatch
        XCTAssertTrue(pinned.waitForExistence(timeout: 5))
        XCTAssertTrue(cards.element(boundBy: 0).label.hasPrefix(title))
        attach(app, "library-pinned")
        toggle(pinned, "Unpin", in: app)
        XCTAssertTrue(pinned.waitForNonExistence(timeout: 5))
        XCTAssertFalse(cards.element(boundBy: 0).label.hasPrefix(title))
    }

    private func toggle(_ card: XCUIElement, _ action: String, in app: XCUIApplication) {
        card.press(forDuration: 1)
        let button = app.buttons[action]
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
    }

    func testCoverSizeChangesHowManyFitAcross() {
        var widths: [CGFloat] = []
        for size in ["small", "standard", "large"] {
            let app = XCUIApplication()
            app.launchArguments += ["-uitest-library-migrate", "-library.coverSize", size]
            app.launch()
            app.buttons["Library"].firstMatch.tap()
            let card = app.buttons["libraryCoverCard"].firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 15))
            widths.append(card.frame.width)
            attach(app, "library-covers-\(size)")
        }
        XCTAssertLessThan(widths[0], widths[1])
        XCTAssertLessThan(widths[1], widths[2])
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
