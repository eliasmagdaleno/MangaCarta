import XCTest

final class RepositoryTrustUITests: XCTestCase {
    private let fingerprint = "24f6ed6acbfe1009c030d7ca567c33ca4830911498236b5561a6c82abec5de28"

    override func setUpWithError() throws { continueAfterFailure = false }

    private func openTrust(largest: Bool = false, theme: String = "Light") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings", "-uitest-repository-signed", "-AppleInterfaceStyle", theme,
                                "-appearanceMode", theme.lowercased()]
        if largest {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        let field = app.textFields["repositorySettings.url"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        reveal(field, in: app)
        field.tap()
        field.typeText("https://fixture.invalid/index.json")
        reveal(app.buttons["repositorySettings.add"], in: app)
        app.buttons["repositorySettings.add"].tap()
        XCTAssertTrue(app.staticTexts["repositoryTrust.fingerprint"].waitForExistence(timeout: 5))
        return app
    }

    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<12 {
            if element.isHittable { break }
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(element.isHittable)
    }

    func testTrustSheetLabelsCopyAndDecline() {
        let app = openTrust()
        XCTAssertTrue(app.staticTexts["repositoryTrust.fingerprint"].label.contains(fingerprint))
        XCTAssertEqual(app.staticTexts["repositoryTrust.url"].label, "https://fixture.invalid/index.json")
        let copy = app.buttons["repositoryTrust.copy"]
        reveal(copy, in: app)
        XCTAssertGreaterThanOrEqual(copy.frame.height, 44)
        copy.tap()
        let cancel = app.buttons["repositoryTrust.cancel"]
        reveal(cancel, in: app)
        cancel.tap()
        XCTAssertTrue(app.staticTexts["repositoryTrust.fingerprint"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["repositorySettings.install.fixture"].exists)
    }

    func testTrustSheetAtLargestTextSizeScrollsAndAccepts() {
        for theme in ["Light", "Dark"] {
            let app = openTrust(largest: true, theme: theme)
            attach(app, name: "trust-top-\(theme)-AX5")
            let accept = app.buttons["repositoryTrust.accept"]
            reveal(accept, in: app)
            XCTAssertGreaterThanOrEqual(accept.frame.height, 44)
            attach(app, name: "trust-actions-\(theme)-AX5")
            accept.tap()
            XCTAssertTrue(app.buttons["repositorySettings.install.fixture"].waitForExistence(timeout: 5))
            app.terminate()
        }
    }

    private func attach(_ app: XCUIApplication, name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testRotationNoticeNamesBothKeysAndDismisses() {
        let app = openState("rotation")
        XCTAssertTrue(app.staticTexts["Signing key changed"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Previous: ")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Current: ")).firstMatch.exists)
        let dismiss = app.buttons["Dismiss signing key notice"]
        reveal(dismiss, in: app)
        dismiss.tap()
        XCTAssertTrue(app.staticTexts["Signing key changed"].waitForNonExistence(timeout: 5))
        captureStates()
    }

    func testPendingUpdateOpensTheDisclosureSheet() {
        let app = openState("pending")
        XCTAssertTrue(app.staticTexts["Update needs your approval"].waitForExistence(timeout: 10))
        let review = app.buttons["Review update"]
        reveal(review, in: app)
        review.tap()
        XCTAssertTrue(app.buttons["repositorySettings.confirmAge"].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["Update needs your approval — declined"].waitForExistence(timeout: 5))
    }

    func testSignedRepositoryPassesAccessibilityAudit() throws {
        let app = openTrust()
        try app.performAccessibilityAudit { issue in
            // The visual fingerprint is deliberately abbreviated; its VoiceOver label
            // contains all 64 digits. The audit compares those unequal strings and
            // reports clipping (see the original gate's element screenshot).
            issue.auditType == .textClipped
                && issue.element?.identifier == "repositoryTrust.fingerprint"
        }
    }

    private func captureStates() {
        for theme in ["Light", "Dark"] {
            for (state, label) in [("pending", "Update needs your approval"),
                                   ("failed", "Update failed:"), ("updated", "Updated to version 2"),
                                   ("rotation", "Signing key changed")] {
                let app = openState(state, theme: theme)
                let text = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
                XCTAssertTrue(text.waitForExistence(timeout: 10))
                reveal(text, in: app)
                let shot = XCTAttachment(screenshot: app.screenshot())
                shot.name = "\(state)-\(theme)-AX5"
                shot.lifetime = .keepAlways
                add(shot)
                app.terminate()
            }
        }
    }

    private func openState(_ state: String, theme: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings", "-uitest-repository-signed", "-uitest-repository-state", state]
        if let theme {
            app.launchArguments += ["-AppleInterfaceStyle", theme, "-appearanceMode", theme.lowercased(),
                                    "-UIPreferredContentSizeCategoryName",
                                    "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        return app
    }
}
