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
        app.addFixtureRepository()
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
        XCTAssertEqual(app.staticTexts["repositoryTrust.url"].label,
                       "Repository address: https://fixture.invalid/index.json")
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
        XCTAssertTrue(app.staticTexts["Previous: \(fingerprint)"].exists)
        let replacement = "56475aa75463474c0285df5dbf2bcab73da651358839e9b77481b2eab107708c"
        XCTAssertTrue(app.staticTexts["Current: \(replacement)"].exists)
        let dismiss = app.buttons["Dismiss signing key notice"]
        reveal(dismiss, in: app)
        dismiss.tap()
        XCTAssertTrue(app.staticTexts["Signing key changed"].waitForNonExistence(timeout: 5))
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
        XCTAssertTrue(app.staticTexts["The update was cancelled. The installed version was kept."]
            .waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["The install was cancelled. Nothing was added."].exists)
    }

    /// Every action has a row of its own, so none of them is cut off at the largest text size.
    func testRepositoryAndSourceActionsAreReachableAtLargestTextSize() {
        for theme in ["Light", "Dark"] {
            let app = openState("pending", theme: theme)
            for id in ["Review update", "Refresh", "repositorySettings.changeAddress", "repositorySettings.remove"] {
                app.reveal(app.buttons[id].firstMatch)
                attach(app, name: "repository-\(id)-\(theme)-AX5")
            }
            app.openSettingsPage("settings.sources", "settings.source.fixture")
            for id in ["Review update", "repositorySettings.toggle.fixture", "Uninstall"] {
                app.reveal(app.buttons[id].firstMatch)
                attach(app, name: "source-\(id)-\(theme)-AX5")
            }
            app.terminate()
        }
    }

    func testSourceCanBeTurnedOffAndOn() {
        let app = openState("pending")
        app.openSettingsPage("settings.sources", "settings.source.fixture")
        let toggle = app.buttons["repositorySettings.toggle.fixture"]
        app.reveal(toggle)
        XCTAssertTrue(toggle.label.hasPrefix("Turn off"))
        toggle.tap()
        let isOff = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH %@", "Turn on"), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [isOff], timeout: 5), .completed)
        app.openSettingsPage("settings.sources")
        XCTAssertTrue(app.buttons["settings.source.fixture"].label.contains("Off"))
        app.openRow("settings.source.fixture")
        app.reveal(toggle)
        toggle.tap()
        let isOn = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH %@", "Turn off"), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [isOn], timeout: 5), .completed)
    }

    func testChangeAddressStartsFromTheSavedAddress() {
        let app = openState("pending")
        app.openRow("repositorySettings.changeAddress")
        let field = app.textFields["repositorySettings.url"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertEqual(field.value as? String, "https://fixture.invalid/index.json")
        attach(app, name: "change-address")
    }

    func testSignedRepositoryPassesAccessibilityAudit() throws {
        let app = openTrust()
        let sheet = app.scrollViews.containing(.staticText, identifier: "repositoryTrust.fingerprint").firstMatch
        try app.auditAccessibility(sheet: sheet) { issue in
            let diagnostic = "Audit type: \(issue.auditType.rawValue); "
                + "element: \(issue.element?.identifier ?? "<none>"); "
                + "label: \(issue.element?.label ?? "<none>"); \(issue.detailedDescription)"
            print(diagnostic)
            let attachment = XCTAttachment(string: diagnostic)
            attachment.name = "Repository trust audit finding"
            attachment.lifetime = .keepAlways
            self.add(attachment)
            // The visual fingerprint is deliberately abbreviated; its VoiceOver label
            // contains all 64 digits. The audit compares those unequal strings and
            // reports clipping (see the original gate's element screenshot).
            return issue.auditType == .textClipped
                && issue.element?.identifier == "repositoryTrust.fingerprint"
        }
    }

    func testFailedAndUpdatedRowsAreExplained() {
        for (state, label) in [("failed", "Update failed:"), ("updated", "Updated to version 2")] {
            let app = openState(state)
            let text = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
            XCTAssertTrue(text.waitForExistence(timeout: 10))
            reveal(text, in: app)
            app.terminate()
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
        app.openSettingsPage("settings.sources", "settings.repository.Fixture Repository")
        return app
    }
}
