import XCTest

/// Importing a MyAnimeList list from start to undo, on a made-up list and Source.
final class LibraryImportUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    func testImportAndUndo() throws {
        let app = open()
        XCTAssertTrue(app.buttons["import.status.reading"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons["import.status.reading"].label, "Reading, 4 titles")
        XCTAssertFalse(app.buttons["import.status.completed"].isSelected)
        keep("1 choose")
        tap(app.buttons["import.find"], in: app)
        XCTAssertTrue(app.staticTexts["4 of 4 checked"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Marks 45 of 120 chapters as read"].exists)
        // Only the two sure matches are chosen. The close one waits for the reader.
        XCTAssertEqual(app.buttons["import.add"].label, "Add 2 titles")
        XCTAssertFalse(app.buttons["import.tick.2"].isSelected)
        keep("2 check")
        app.buttons["import.tick.2"].tap()
        XCTAssertEqual(app.buttons["import.add"].label, "Add 3 titles")
        app.buttons["import.add"].tap()
        XCTAssertTrue(app.staticTexts["import.added"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["import.added"].label, "3 titles added")
        keep("3 done")
        tap(app.buttons["import.undo"], in: app)
        app.buttons["import.undo.confirm"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["import.undone"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["import.undone"].label, "3 titles removed.")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Your library is empty"].waitForExistence(timeout: 10))
    }

    func testWithoutASourceItSaysWhatIsNeeded() throws {
        let app = open("-no-source")
        XCTAssertTrue(app.staticTexts["import.noSource"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["import.find"].exists)
        keep("no source")
    }

    func testAnEmptyListSaysSo() throws {
        let app = open("-empty-list")
        XCTAssertTrue(app.staticTexts["import.emptyList"].waitForExistence(timeout: 10))
        keep("empty list")
    }

    private func open(_ extra: String...) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-library-import"] + extra
        app.launch()
        app.tabBars.buttons["Library"].firstMatch.tap()
        let link = app.buttons["Import your MyAnimeList list"]
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        link.tap()
        return app
    }

    private func tap(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<6 where !(element.exists && element.isHittable) { app.swipeUp() }
        element.tap()
    }

    private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
