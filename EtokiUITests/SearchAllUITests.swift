import XCTest

extension XCUIApplication {
    /// The search field, or the toolbar button that opens it on an iPad.
    var searchControl: XCUIElement {
        let button = navigationBars.buttons["Search"].firstMatch
        return button.exists ? button : searchFields.firstMatch
    }

    /// Taps the button that cancels a search. An iPad may only offer the one that clears the field.
    func endSearch() {
        let cancel = buttons.matching(NSPredicate(format: "label IN {'Cancel', 'Close', 'close'}")).firstMatch
        if cancel.waitForExistence(timeout: 3) { cancel.tap() } else { buttons["Clear text"].firstMatch.tap() }
    }
}

final class SearchAllUITests: XCTestCase {
    func testAllSearchesEverySourceAndAHeadingOpensOne() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-library-migrate"]
        app.launch()
        app.tabBars.buttons["Search"].tap()
        let all = app.buttons["Search all sources"]
        XCTAssertTrue(all.waitForExistence(timeout: 15))
        all.tap()
        let field = app.searchFields.firstMatch
        field.tap()
        field.typeText("Likely Title\n")
        let heading = app.buttons["searchSection.Source B"]
        XCTAssertTrue(heading.waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue(app.buttons["searchSection.Source A"].exists)
        XCTAssertTrue(app.buttons["mangaCoverCard"].firstMatch.waitForExistence(timeout: 10))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "search-all"
        shot.lifetime = .keepAlways
        add(shot)
        heading.tap()
        XCTAssertTrue(heading.waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.buttons["Search Source B"].value as? String, "Selected")
    }

    /// Cancelling a search scrolled far down used to leave the whole screen blank until it was
    /// pulled down: the short idle message sat above a scroll position kept from the results.
    func testCancellingAScrolledSearchShowsTheStartScreen() {
        let app = openSearch(source: "Source B")
        search("many titles", expecting: "Many Titles 1", in: app)
        scrollResults(in: app)

        app.endSearch()

        XCTAssertTrue(app.staticTexts["Search Source B"].waitForExistence(timeout: 5), app.debugDescription)
        attach(app, "search-cancelled")
        assertOnScreen(app.staticTexts["Search Source B"], in: app)
        assertOnScreen(app.buttons["Search Source B"], in: app)
        assertOnScreen(app.searchControl, in: app)
    }

    /// New results start at the top, not at the depth the last ones were scrolled to.
    func testANewSearchAfterScrollingStartsAtTheTop() {
        let app = openSearch(source: "Source B")
        let field = search("many titles", expecting: "Many Titles 1", in: app)
        scrollResults(in: app)

        field.tap()
        app.buttons["Clear text"].firstMatch.tap()
        if !field.exists { app.searchControl.tap() } // An iPad closes a cleared field.
        field.typeText("likely title\n")
        let result = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Likely Title'")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 10), app.debugDescription)
        attach(app, "search-again")
        assertOnScreen(result, in: app)
        assertOnScreen(app.buttons["Search Source B"], in: app)
    }

    /// The field is there on every visit, without pulling the screen down.
    func testFieldIsThereOnEveryVisitAndWhileScrolling() {
        let app = openSearch(source: "Source B")
        assertOnScreen(app.searchControl, in: app)
        app.buttons["Library"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Library"].waitForExistence(timeout: 5))
        assertOnScreen(app.searchControl, in: app)
        attach(app, "library-field")
        app.buttons["Search"].firstMatch.tap()
        assertOnScreen(app.buttons["Search Source B"], in: app)
        assertOnScreen(app.searchControl, in: app)
        app.swipeUp()
        assertOnScreen(app.searchControl, in: app)
        attach(app, "search-field")
    }

    private func openSearch(source: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-library-migrate"]
        app.launch()
        app.buttons["Search"].firstMatch.tap()
        let chip = app.buttons["Search \(source)"]
        XCTAssertTrue(chip.waitForExistence(timeout: 15), app.debugDescription)
        chip.tap()
        return app
    }

    @discardableResult
    private func search(_ text: String, expecting title: String, in app: XCUIApplication) -> XCUIElement {
        app.searchControl.tap()
        let field = app.searchFields.firstMatch
        field.typeText(text + "\n")
        XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 10), app.debugDescription)
        return field
    }

    private func scrollResults(in app: XCUIApplication) {
        for _ in 0..<4 { app.swipeUp(velocity: .fast) }
        XCTAssertFalse(app.buttons["Search Source B"].isHittable, "The results did not scroll")
        attach(app, "search-scrolled")
    }

    private func assertOnScreen(_ element: XCUIElement, in app: XCUIApplication, line: UInt = #line) {
        let visible = expectation(for: NSPredicate(format: "exists == true AND isHittable == true"), evaluatedWith: element)
        XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: 5), .completed, app.debugDescription, line: line)
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
