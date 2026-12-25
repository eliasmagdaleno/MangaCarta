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
