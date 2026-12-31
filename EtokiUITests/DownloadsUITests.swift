import XCTest

/// Downloads a chapter, then opens it with no network and no Source (ADR-0034).
final class DownloadsUITests: XCTestCase {
    private let storage = UUID().uuidString

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    func testAChapterDownloadsAndOpensWithTheNetworkOff() throws {
        let app = launch("-uitest-downloads")
        openTitle(app)
        // A saved title keeps neither, so these come from the Source's details.
        XCTAssertTrue(app.staticTexts["Ongoing"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["2026"].exists)
        app.buttons["downloadMenu"].tap()
        attach("menu")
        app.buttons["Next 5 unread"].tap()
        XCTAssertTrue(row(app, "Chapter 8", "Unread").waitForExistence(timeout: 10))
        app.openSettingsPage("settings.downloads")
        XCTAssertTrue(app.buttons["downloads.title.ink-harbor"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts["downloads.status"].waitForNonExistence(timeout: 60))
        attach("downloads page")
        app.terminate()

        let offline = launch("-uitest-downloads-offline")
        openTitle(offline)
        XCTAssertTrue(offline.descendants(matching: .any)["savedChaptersNotice"].waitForExistence(timeout: 10))
        attach("offline title page")
        offline.openSettingsPage("settings.downloads")
        offline.buttons["downloads.title.ink-harbor"].tap()
        let chapter = offline.buttons["downloads.chapter.1"]
        XCTAssertTrue(chapter.waitForExistence(timeout: 10))
        attach("offline chapters")
        chapter.tap()
        XCTAssertTrue(offline.images.firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(offline.staticTexts["This chapter isn't saved on this device, and its source isn't available."].exists)
        attach("offline reader")
    }

    func testDeletingEverythingEmptiesThePage() throws {
        let app = launch("-uitest-downloads")
        openTitle(app)
        app.buttons["downloadMenu"].tap()
        app.buttons["Next 5 unread"].tap()
        app.openSettingsPage("settings.downloads")
        XCTAssertTrue(app.staticTexts["downloads.status"].waitForNonExistence(timeout: 60))
        let delete = app.buttons["downloads.deleteAll"]
        app.reveal(delete)
        delete.tap()
        app.buttons["Delete all"].tap()
        XCTAssertTrue(app.buttons["downloads.title.ink-harbor"].waitForNonExistence(timeout: 10))
    }

    private func launch(_ mode: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [mode]
        app.launchEnvironment["MANGACARTA_UI_TEST_STORAGE_ID"] = storage
        app.launch()
        return app
    }

    private func openTitle(_ app: XCUIApplication) {
        app.openTab("Library")
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Ink Harbor")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        card.tap()
        XCTAssertTrue(app.buttons["downloadMenu"].waitForExistence(timeout: 15))
        app.reveal(app.buttons["downloadMenu"])
    }

    private func row(_ app: XCUIApplication, _ parts: String...) -> XCUIElement {
        app.buttons.matching(NSCompoundPredicate(andPredicateWithSubpredicates: parts.map {
            NSPredicate(format: "label CONTAINS %@", $0)
        })).firstMatch
    }

    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
