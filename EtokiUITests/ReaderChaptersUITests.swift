import XCTest

/// Moving between chapters in the reader, on a made-up comic with two chapters of two pages.
final class ReaderChaptersUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        super.tearDown()
    }

    func testSideTapsCrossTheChapterCards() throws {
        let app = launchReader(["-reader.tapSidesToTurn", "YES"])
        selectMode("Left to Right", in: app)
        expect("Page 1 of 2", chapter: 1, in: app)
        tapSide(right: true, in: app)
        expect("Page 2 of 2", chapter: 1, in: app)
        tapSide(right: true, in: app)
        let card = nextCard(in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        attach(app, name: "chapter-card")
        tapSide(right: false, in: app)
        expect("Page 2 of 2", chapter: 1, in: app)
        tapSide(right: true, in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        tapSide(right: true, in: app)
        expect("Page 1 of 2", chapter: 2, in: app)
    }

    /// The strip loads the next chapter once per chapter. Going back has to allow it again.
    func testTheStripRunsOnAgainAfterGoingBack() throws {
        let app = launchReader()
        selectMode("Webtoon (Vertical)", in: app)
        XCTAssertTrue(scrollIntoChapterTwo(app), "the strip runs into the next chapter")
        showControls(app)
        app.buttons["readerPreviousChapter"].tap()
        XCTAssertTrue(waitForChapter(1, in: app))
        XCTAssertFalse(app.buttons["readerPreviousChapter"].waitForExistence(timeout: 3), "it stays until scrolled")
        XCTAssertTrue(scrollIntoChapterTwo(app), "it runs on again after going back")
    }

    /// Not just the right page: the same place on it.
    func testTheStripReopensPartWayDownAPage() throws {
        let app = launchReader()
        selectMode("Webtoon (Vertical)", in: app)
        let page = app.descendants(matching: .any)["Page 1 of 2"]
        XCTAssertTrue(page.waitForExistence(timeout: 10))
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -330)),
                    withVelocity: .slow, thenHoldForDuration: 0.5)
        let left = page.frame.minY
        XCTAssertLessThan(left, -100, "part of page 1 is above the screen")
        attach(app, name: "strip-before-closing")
        app.buttons["readerCloseButton"].tap()
        let read = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Continue'")).firstMatch
        XCTAssertTrue(read.waitForExistence(timeout: 15))
        read.tap()
        XCTAssertTrue(page.waitForExistence(timeout: 10))
        let settled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            page.exists && abs(page.frame.minY - left) < 40
        }, object: nil)
        let result = XCTWaiter.wait(for: [settled], timeout: 8)
        attach(app, name: "strip-reopened")
        XCTAssertEqual(result, .completed, "left at \(left), came back at \(page.frame.minY)")
    }

    func testZoomEndsWithTheChapter() throws {
        let app = launchReader()
        selectMode("Left to Right", in: app)
        expect("Page 1 of 2", chapter: 1, in: app)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleTap()
        attach(app, name: "chapter-one-zoomed")
        app.buttons["readerNextChapter"].tap()
        expect("Page 1 of 2", chapter: 2, in: app)
        attach(app, name: "chapter-two-fitted")
        // Zoomed in, the edge of the page is not the edge of the screen, so a swipe pans instead.
        app.swipeLeft()
        expect("Page 2 of 2", chapter: 2, in: app)
    }

    /// Both pages show at once and the pager never moves, so opening it is reading it.
    func testAChapterShownAsOnePairIsRead() throws {
        let app = launchReader(["-reader.twoPages", "YES", "-reader.firstPageAlone", "NO", "-readingMode", "leftToRight"], beforeReading: {
            XCUIDevice.shared.orientation = .landscapeLeft
        })
        expect("Page 1 of 2", chapter: 1, in: app, orPair: true)
        attach(app, name: "one-pair")
        app.buttons["readerCloseButton"].tap()
        func row(_ chapter: Int, _ state: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(
                format: "label BEGINSWITH %@ AND label ENDSWITH %@", "Chapter \(chapter), ", ", \(state)")).firstMatch
        }
        let first = row(1, "Read"), second = row(2, "Unread")
        for _ in 0..<4 where !(first.waitForExistence(timeout: 3) && second.exists) { app.swipeUp() }
        attach(app, name: "pair-is-read")
        XCTAssertTrue(first.exists, "the chapter counts as read")
        XCTAssertTrue(second.exists, "the next one does not")
    }

    /// The lock hides the reader, so a keyboard must not reach it either.
    func testArrowKeysDoNotTurnPagesBehindTheLock() throws {
        let app = XCUIApplication()
        let unlock = app.buttons["appLock.unlock"]
        _ = launchReader(["-uitest-app-lock"], afterLaunch: {
            XCTAssertTrue(unlock.waitForExistence(timeout: 15))
            unlock.tap()
        })
        selectMode("Left to Right", in: app)
        expect("Page 1 of 2", chapter: 1, in: app)
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(unlock.waitForExistence(timeout: 10))
        app.typeKey(.rightArrow, modifierFlags: [])
        unlock.tap()
        XCTAssertTrue(unlock.waitForNonExistence(timeout: 5))
        expect("Page 1 of 2", chapter: 1, in: app)
        app.typeKey(.rightArrow, modifierFlags: [])
        expect("Page 2 of 2", chapter: 1, in: app)
    }

    // MARK: - Helpers

    private func launchReader(_ arguments: [String] = [], afterLaunch: () -> Void = {},
                              beforeReading: () -> Void = {}) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-local-import", "-uitest-import-fixture", "two-chapters"] + arguments
        app.launchEnvironment["MANGACARTA_UI_TEST_STORAGE_ID"] = UUID().uuidString
        app.launchEnvironment["MANGACARTA_UI_FIXTURE_BASE64"] = Self.fixture
        app.launch()
        afterLaunch()
        let library = app.buttons["Library"].firstMatch
        XCTAssertTrue(library.waitForExistence(timeout: 15))
        library.tap()
        let card = app.buttons["libraryCoverCard"]
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        card.tap()
        let read = app.buttons.matching(NSPredicate(
            format: "label CONTAINS[c] 'Start Reading' OR label CONTAINS[c] 'Continue'")).firstMatch
        XCTAssertTrue(read.waitForExistence(timeout: 15))
        beforeReading()
        for _ in 0..<3 where !read.isHittable { app.swipeUp() }
        read.tap()
        XCTAssertTrue(app.buttons["readerModeMenu"].waitForExistence(timeout: 10))
        return app
    }

    private func selectMode(_ title: String, in app: XCUIApplication) {
        app.buttons["readerModeMenu"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let choice = app.buttons[title]
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
    }

    private func tapSide(right: Bool, in app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: right ? 0.93 : 0.07, dy: 0.5)).tap()
    }

    private func nextCard(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Next chapter, Chapter'")).firstMatch
    }

    private func showControls(_ app: XCUIApplication) {
        let list = app.buttons["readerChapterListButton"]
        if !list.waitForExistence(timeout: 2) {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            XCTAssertTrue(list.waitForExistence(timeout: 5))
        }
    }

    /// The first chapter has no previous one, and the last has no next one.
    private func waitForChapter(_ number: Int, in app: XCUIApplication, timeout: TimeInterval = 10) -> Bool {
        app.buttons[number == 1 ? "readerNextChapter" : "readerPreviousChapter"].waitForExistence(timeout: timeout)
            && app.buttons[number == 1 ? "readerPreviousChapter" : "readerNextChapter"].waitForNonExistence(timeout: 5)
    }

    private func expect(_ page: String, chapter: Int, in app: XCUIApplication, orPair: Bool = false,
                        line: UInt = #line) {
        let indicator = app.staticTexts["readerPageIndicator"]
        let format = orPair ? "label BEGINSWITH 'Page'" : "label == %@"
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate(format: format, page), object: indicator)
        XCTAssertEqual(XCTWaiter.wait(for: [shown], timeout: 10), .completed, "wanted \(page)", line: line)
        XCTAssertTrue(waitForChapter(chapter, in: app), "wanted chapter \(chapter)", line: line)
    }

    private func scrollIntoChapterTwo(_ app: XCUIApplication) -> Bool {
        for _ in 0..<8 {
            app.swipeUp()
            if app.buttons["readerPreviousChapter"].waitForExistence(timeout: 1.5) { return true }
        }
        return false
    }

    private func attach(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// A zip with "Chapter 1" and "Chapter 2", each holding two small drawn pages.
    private static let fixture = """
        UEsDBBQAAAAIACWzmF02oZDqtAAAAFsEAAARAAAAQ2hhcHRlciAxLzAwMS5wbmfrDPBz5+WS4mJgYOD19HAJAtInGBgYdTiYgayNKjw9DAzMDA\
        E+Ia5fPzzT0NBgGAWjYESC1GzJ+cCMIebp4hhScevtVUu+Awo8ro6//033E9RkXSm87+KeU7xHN3RoeU5S8ZxkssyPn0WFQehvg6MDzcAihfO3\
        8ssem3uE6x++sfrqesYU6ydx710cHP68UaA1cHdcxMx4k2ci0K8qmXninh952ReYaKaAQsrT1c9lnVNCEwBQSwMEFAAAAAgAJbOYXRTV6MW7AA\
        AAZwQAABEAAABDaGFwdGVyIDEvMDAyLnBuZ+sM8HPn5ZLiYmBg4PX0cAkC0icYGBh1OJiBrI0qPD0MDMwMAT4hrl8/PNPQ0GAYBaNgRILUbMn5\
        wIyh5OniGFJx6+1Va74GBRHXg+Xf92dyL57KKfpJoViLS6PNf8UkFU8guj3lXWODScOWugMKtANrFd7fstz9UVplanrAzd9ZT5NZNkkUrfefW6\
        i00lgBiGZ+kf4p4OhAa9BWHM3OtElCCeTvS/tile7wcjOefp0ICjVPVz+XdU4JTQBQSwMEFAAAAAgAJbOYXZviCYrBAAAAaQQAABEAAABDaGFw\
        dGVyIDIvMDAxLnBuZ+sM8HPn5ZLiYmBg4PX0cAkC0icYGBh1OJiBrI0qPD0MDMwMAT4hrg9ff9XQ0GAYBaNgRAIz+VXPgRlDxdPFMaTi1tu7hl\
        wNBgKuB//8jo/i0BDKMd1t1N+QGdSTsrGEx3OSiuekK8tC+FmWMCz5wtDcQDMwpSkm/X6l9HxHo+t3lvy+euoTy02ek5ZyZxUrb5jKfot3eFe/\
        uINfiYPW4ISYx0sHBzNnFZDPX91mVGbg5dZyY2kBhZunq5/LOqeEJgBQSwMEFAAAAAgAJbOYXWc3IKbIAAAAcAQAABEAAABDaGFwdGVyIDIvMD\
        AyLnBuZ+sM8HPn5ZLiYmBg4PX0cAkC0icYGBh1OJiBrI0qPD0MDMwMAT4hrg9ff9XQ0GAYBaNgRAIz+VXPgRlD29PFMaTi1tu7hlwNBjwOF5/9\
        my7G0v3gwRSTxu+FLx592LIw+fokFU8gSu5619hg0rBFLkGAZmBC2IS/eeeuazQf+btHvHh7WI2Ygrvixx53HvlvZ/4HWr+Z2Wd0Yl+v0iQ/ZX\
        YlDlqDE/9lleYyM1ryTAT5PzNP/PcdXn7+M/UTQMHn6ernss4poQkAUEsBAhQDFAAAAAgAJbOYXTahkOq0AAAAWwQAABEAAAAAAAAAAAAAAIAB\
        AAAAAENoYXB0ZXIgMS8wMDEucG5nUEsBAhQDFAAAAAgAJbOYXRTV6MW7AAAAZwQAABEAAAAAAAAAAAAAAIAB4wAAAENoYXB0ZXIgMS8wMDIucG\
        5nUEsBAhQDFAAAAAgAJbOYXZviCYrBAAAAaQQAABEAAAAAAAAAAAAAAIABzQEAAENoYXB0ZXIgMi8wMDEucG5nUEsBAhQDFAAAAAgAJbOYXWc3\
        IKbIAAAAcAQAABEAAAAAAAAAAAAAAIABvQIAAENoYXB0ZXIgMi8wMDIucG5nUEsFBgAAAAAEAAQA/AAAALQDAAAAAA==
        """
}
