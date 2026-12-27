import XCTest

final class BackupUITests: XCTestCase {
    func testBackupPageOffersSaveAndRestore() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings"]
        app.launch()
        app.openSettingsPage("settings.backup")
        XCTAssertTrue(app.buttons["backup.restore"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["backup.undo"].exists)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "backup-page"
        shot.lifetime = .keepAlways
        add(shot)
        if #available(iOS 17.0, *) { try app.performAccessibilityAudit(for: [.contrast, .hitRegion, .sufficientElementDescription]) }
        app.buttons["backup.save"].tap()
        // The system's own save sheet: reaching it means the backup was made.
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 20) || app.buttons["Move"].exists, app.debugDescription)
        let sheet = XCTAttachment(screenshot: app.screenshot())
        sheet.name = "backup-save-sheet"
        sheet.lifetime = .keepAlways
        add(sheet)
    }
}
