import XCTest

final class ServerSourceUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testAddBrowseReadRemove() throws {
        let app = try launch()
        addServer(app)
        attach(app, name: "server-added")
        app.openTab("Home")
        let source = app.buttons["Browse Home Komga"]
        XCTAssertTrue(source.waitForExistence(timeout: 10))
        source.tap()
        attach(app, name: "server-home-picker")
        let series = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Public Domain Series")).firstMatch
        XCTAssertTrue(series.waitForExistence(timeout: 15))
        series.tap()
        XCTAssertTrue(app.buttons["Add to Library"].waitForExistence(timeout: 10))
        app.buttons["Add to Library"].tap()
        let manage = app.buttons["Manage in Library"]
        XCTAssertTrue(manage.waitForExistence(timeout: 5))
        manage.tap()
        let remove = app.buttons["Remove from Library"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5), "tapping a saved title's bookmark opens the menu")
        attach(app, name: "server-library-menu")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        XCTAssertTrue(remove.waitForNonExistence(timeout: 5))
        XCTAssertTrue(manage.waitForExistence(timeout: 5), "the title is still saved")
        attach(app, name: "server-series-detail")
        let start = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Start Reading'")).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        XCTAssertTrue(app.descendants(matching: .any)["Page 1 of 2"].waitForExistence(timeout: 10))
        attach(app, name: "server-page-one")
        app.swipeLeft()
        XCTAssertTrue(app.descendants(matching: .any)["Page 2 of 2"].waitForExistence(timeout: 10))
        attach(app, name: "server-page-end")
        app.buttons["Close reader"].tap()
        let read = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@ AND label ENDSWITH %@", "Chapter 1", ", Read")).firstMatch
        reveal(read, in: app)
        XCTAssertTrue(read.exists)
        attach(app, name: "server-chapter-read")
        app.openSettingsPage("settings.servers", "serverSettings.row.Home Komga")
        attach(app, name: "server-settings-page")
        app.buttons["serverSettings.remove.Home Komga"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.alerts.staticTexts.matching(NSPredicate(format: "label CONTAINS %@",
            "Library entries and reading history are kept.")).firstMatch.exists)
        app.alerts.buttons["Remove"].tap()
        // Removing a server closes its page. On CI (iOS 26.2) a tab tapped while the page was
        // still sliding away was ignored.
        XCTAssertTrue(app.navigationBars["Home Komga"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Your servers"].exists)
        XCTAssertFalse(app.buttons["serverSettings.row.Home Komga"].exists)
        app.openTab("Library")
        let card = app.buttons["libraryCoverCard"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        attach(app, name: "server-removed-library-kept")
        card.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@",
            "No source is available for this title.")).firstMatch.waitForExistence(timeout: 10))
        attach(app, name: "server-removed-unavailable")
        app.openTab("History")
        let entry = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Public Domain Series")).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
        entry.tap()
        let openSettings = app.buttons["Open Settings"]
        XCTAssertTrue(openSettings.waitForExistence(timeout: 10))
        attach(app, name: "source-unavailable")
        openSettings.tap()
        XCTAssertTrue(app.navigationBars["Your servers"].waitForExistence(timeout: 10),
                      "Settings opens, on the page it was left on")
    }

    func testNoOpenSearchHidesSearchFieldAndEditKeepsServer() throws {
        let app = try launch()
        addServer(app)
        app.openRow("serverSettings.row.Home Komga")
        app.buttons["serverSettings.edit.Home Komga"].tap()
        let name = app.textFields["serverSettings.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.press(forDuration: 1)
        if app.menuItems["Select All"].waitForExistence(timeout: 2) { app.menuItems["Select All"].tap() }
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 30) + "Renamed server")
        let save = app.buttons["serverSettings.testAndSave"]
        reveal(save, in: app); save.tap()
        XCTAssertTrue(app.buttons["serverSettings.edit.Renamed server"].waitForExistence(timeout: 10))
        app.openTab("Search")
        XCTAssertFalse(app.searchFields.firstMatch.exists)
    }

    func testUnreadableRatingNoticeKeepsVisibleResults() throws {
        let app = try launch(unreadableRating: true)
        addServer(app)
        app.openTab("Home")
        let source = app.buttons["Browse Home Komga"]
        XCTAssertTrue(source.waitForExistence(timeout: 10)); source.tap()
        let notice = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@", "Some titles are hidden because their age ratings couldn't be checked.")).firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Public Domain Series")).firstMatch.exists)
        attach(app, name: "unreadable-rating-notice-with-results")
    }

    func testSeeAllReturnsToLoadedGrid() throws {
        let app = try launch()
        addServer(app)
        app.openTab("Home")
        let source = app.buttons["Browse Home Komga"]
        XCTAssertTrue(source.waitForExistence(timeout: 10)); source.tap()
        let seeAll = app.buttons["See all"].firstMatch
        XCTAssertTrue(seeAll.waitForExistence(timeout: 15)); seeAll.tap()
        XCTAssertTrue(app.navigationBars["Latest series"].waitForExistence(timeout: 10))
        let title = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Public Domain Series")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10)); title.tap()
        XCTAssertTrue(app.buttons["Add to Library"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Latest series"].waitForExistence(timeout: 10))
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        attach(app, name: "see-all-returned-to-grid")
    }

    private func launch(unreadableRating: Bool = false) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-server-fixture", "komga", "-settings.showAdultSources", "NO"]
        // External overrides reach the runner through TEST_RUNNER_MANGACARTA_UI_SERVER_FIXTURE_BASE64.
        let override = ProcessInfo.processInfo.environment["MANGACARTA_UI_SERVER_FIXTURE_BASE64"]
        app.launchEnvironment["MANGACARTA_UI_SERVER_FIXTURE_BASE64"] = try override ?? fixture(unreadableRating: unreadableRating)
        app.launch()
        return app
    }

    private func addServer(_ app: XCUIApplication) {
        app.openSettingsPage("settings.servers")
        app.buttons["serverSettings.add"].tap()
        let address = app.textFields["serverSettings.address"]
        XCTAssertTrue(address.waitForExistence(timeout: 5))
        address.tap(); address.typeText("http://127.0.0.1:25600/opds/v1.2/catalog")
        app.segmentedControls.buttons["None"].tap()
        let save = app.buttons["serverSettings.testAndSave"]
        reveal(save, in: app)
        attach(app, name: "server-resolved-address")
        save.tap()
        XCTAssertTrue(app.buttons["serverSettings.row.Home Komga"].waitForExistence(timeout: 10))
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<8 {
            if element.exists && element.isHittable { return }
            app.swipeUp()
        }
    }

    private func attach(_ app: XCUIApplication, name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name; screenshot.lifetime = .keepAlways; add(screenshot)
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = name + "-tree"; tree.lifetime = .keepAlways; add(tree)
    }

    private func fixture(unreadableRating: Bool = false) throws -> String {
        let png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
        var paths = [
            "/opds/v1.2/catalog": """
            <feed xmlns="http://www.w3.org/2005/Atom"><title>Home Komga</title>
            <link rel="http://opds-spec.org/sort/new" href="/latest"/></feed>
            """,
            "/latest": """
            <feed xmlns="http://www.w3.org/2005/Atom"><title>Latest series</title>
            <entry><title>Public Domain Series</title><link rel="subsection" href="/series/1"/></entry></feed>
            """,
            "/series/1": """
            <feed xmlns="http://www.w3.org/2005/Atom" xmlns:pse="http://vaemendis.net/opds-pse/ns">
            <title>Public Domain Series</title><entry><id>book1</id><title>Chapter 1</title>
            <link rel="http://vaemendis.net/opds-pse/stream" href="/pages/{pageNumber}" pse:count="2"/>
            </entry></feed>
            """,
            "/pages/0": png, "/pages/1": png
        ]
        if unreadableRating {
            paths["/latest"] = """
            <feed xmlns="http://www.w3.org/2005/Atom"><title>Latest series</title>
            <author><name>Komga</name><uri>https://github.com/gotson/komga</uri></author>
            <entry><title>Public Domain Series</title><link rel="subsection" href="/opds/v1.2/series/1"/></entry>
            <entry><title>Unchecked</title><link rel="subsection" href="/opds/v1.2/series/2"/></entry></feed>
            """
            // Synthetic SeriesDto JSON from the published schema; not a recording.
            paths["/api/v1/series/1"] = "{\"metadata\":{\"ageRating\":17}}"
            paths["/opds/v1.2/series/1"] = paths["/series/1"]
        }
        return try JSONEncoder().encode(paths).base64EncodedString()
    }
}
