import XCTest

final class RepositorySettingsUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testSignedRepositoryTrustSheetAtLargestTextSize() {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings", "-uitest-repository-signed",
                                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        let field = app.textFields["repositorySettings.url"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("https://fixture.invalid/index.json")
        app.buttons["repositorySettings.add"].tap()
        let fingerprint = app.staticTexts["repositoryTrust.fingerprint"]
        XCTAssertTrue(fingerprint.waitForExistence(timeout: 5))
        XCTAssertTrue(fingerprint.label.contains("24f6ed6acbfe1009c030d7ca567c33ca4830911498236b5561a6c82abec5de28"))
        let copy = app.buttons["repositoryTrust.copy"]
        for _ in 0..<8 where !copy.isHittable { app.swipeUp() }
        XCTAssertTrue(copy.isHittable)
        XCTAssertGreaterThanOrEqual(copy.frame.height, 44)
        copy.tap()
        let accept = app.buttons["repositoryTrust.accept"]
        for _ in 0..<8 where !accept.isHittable { app.swipeUp() }
        XCTAssertTrue(accept.isHittable)
        XCTAssertGreaterThanOrEqual(accept.frame.height, 44)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Repository trust at largest text size"
        shot.lifetime = .keepAlways
        add(shot)
        accept.tap()
        XCTAssertTrue(fingerprint.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["repositorySettings.install.fixture"].waitForExistence(timeout: 5))
    }

    func testInvalidRepositoryURLIsExplainedWithoutNetworkAccess() {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings"]
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        let add = app.buttons["repositorySettings.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        XCTAssertTrue(app.staticTexts["Enter a valid HTTPS repository URL."].waitForExistence(timeout: 3))
    }

    func testRepositoryCanBeAddedAndItsSourceInstalledWithFixtureTransport() {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings"]
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        let field = app.textFields["repositorySettings.url"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertFalse(app.switches["Show adult content"].exists)
        field.tap()
        field.typeText("https://fixture.invalid/index.json")
        app.buttons["repositorySettings.add"].tap()
        // Add's result renders below the field; a keyboard left up would hide it. On CI one
        // accessibility query takes ~2s, so a 3s wait saw the keyboard mid-dismissal and failed.
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10))
        let install = app.buttons["repositorySettings.install.fixture"]
        XCTAssertTrue(install.waitForExistence(timeout: 5))
        install.tap()
        let ageCopy = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "18 or over")).firstMatch
        XCTAssertTrue(ageCopy.waitForExistence(timeout: 5))
        XCTAssertTrue(ageCopy.label.contains("Fixture Source"))
        XCTAssertTrue(app.staticTexts["repositorySettings.installNotice"].exists,
                      "the notice shares the age sheet, so there are never two prompts")
        XCTAssertTrue(ageCopy.label.contains("Fixture Repository"))
        XCTAssertFalse(ageCopy.label.localizedCaseInsensitiveContains("moderated"))
        app.buttons["repositorySettings.confirmAge"].tap()
        XCTAssertTrue(app.buttons["Uninstall"].waitForExistence(timeout: 5))
        let adultToggle = app.switches["Show adult content"]
        XCTAssertTrue(adultToggle.waitForExistence(timeout: 5))
        // Depending on the device, the navigation bar or the keyboard left up by the URL field
        // covers the toggle after the scroll to Uninstall, and `isHittable` still reports true
        // under either, so bring it into the uncovered band by its frame instead.
        let top = app.navigationBars.firstMatch.frame.maxY
        func bottom() -> CGFloat {
            let keyboard = app.keyboards.firstMatch
            return keyboard.exists ? keyboard.frame.minY : app.tabBars.firstMatch.frame.minY
        }
        for _ in 0..<5 {
            if adultToggle.frame.minY < top {
                app.swipeDown(velocity: .slow)
            } else if adultToggle.frame.maxY > bottom() {
                app.swipeUp(velocity: .slow)
            } else {
                break
            }
        }
        let adultSwitch = adultToggle.switches.firstMatch
        XCTAssertTrue(adultSwitch.waitForExistence(timeout: 2))
        adultSwitch.tap()
        let enabled = NSPredicate(format: "value == %@", "1")
        expectation(for: enabled, evaluatedWith: adultSwitch)
        waitForExpectations(timeout: 5)
        XCTAssertEqual(adultSwitch.value as? String, "1")
        adultSwitch.tap()
        XCTAssertTrue(adultToggle.waitForNonExistence(timeout: 5))
    }

    func testDecliningAgeGateLeavesSourceUninstalled() {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings"]
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        let field = app.textFields["repositorySettings.url"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("https://fixture.invalid/index.json")
        app.buttons["repositorySettings.add"].tap()
        app.buttons["repositorySettings.install.fixture"].tap()
        XCTAssertTrue(app.buttons["repositorySettings.confirmAge"].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["The install was cancelled. Nothing was added."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["repositorySettings.install.fixture"].exists)
        XCTAssertFalse(app.buttons["Uninstall"].exists)
    }

    /// The ADR-0003 Amendment 10 disclosure: a Source that declares image-load reports is
    /// installed only past a sheet naming what is sent, and Cancel installs nothing.
    func testImageLoadReportsSheetGatesInstall() {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings", "-uitest-repository-reports"]
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        let field = app.textFields["repositorySettings.url"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("https://fixture.invalid/index.json")
        app.buttons["repositorySettings.add"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10))
        let install = app.buttons["repositorySettings.install.reporting"]
        XCTAssertTrue(install.waitForExistence(timeout: 5))

        install.tap()
        XCTAssertTrue(app.staticTexts["Image-load reports"].waitForExistence(timeout: 5))
        let copy = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@",
                                                        "page-loading statistics")).firstMatch
        XCTAssertTrue(copy.label.hasPrefix("Reporting Source may have Etoki send"))
        XCTAssertTrue(app.staticTexts["repositorySettings.installNotice"].exists)
        XCTAssertTrue(copy.label.contains("No cookies or identifiers are sent."))
        XCTAssertFalse(copy.label.contains("18 or over"), "a general-content Source asks no age")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Image-load reports sheet"
        shot.lifetime = .keepAlways
        add(shot)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["The Source was not installed or updated."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Uninstall"].exists)

        install.tap()
        let proceed = app.buttons["repositorySettings.continueInstall"]
        XCTAssertTrue(proceed.waitForExistence(timeout: 5))
        XCTAssertEqual(proceed.label, "Install")
        proceed.tap()
        XCTAssertTrue(app.buttons["Uninstall"].waitForExistence(timeout: 5))
    }

    func testAddedRepositoryCanBeRemoved() {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings"]
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        let field = app.textFields["repositorySettings.url"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("https://fixture.invalid/index.json")
        app.buttons["repositorySettings.add"].tap()
        let repositoryName = app.staticTexts["Fixture Repository"].firstMatch
        XCTAssertTrue(repositoryName.waitForExistence(timeout: 5))
        let remove = app.buttons["Remove"].firstMatch
        XCTAssertTrue(remove.waitForExistence(timeout: 5))
        remove.tap()
        XCTAssertTrue(repositoryName.waitForNonExistence(timeout: 5))
    }
}

extension RepositorySettingsUITests {
    func testRefererDisclosureNamesWebsiteAndImageHostAndDeclineLeavesSourceUninstalled() {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings", "-uitest-repository-referer"]
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        let field = app.textFields["repositorySettings.url"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("https://fixture.invalid/index.json")
        app.buttons["repositorySettings.add"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10))
        let install = app.buttons["repositorySettings.install.referer"]
        XCTAssertTrue(install.waitForExistence(timeout: 5))
        install.tap()
        XCTAssertTrue(app.staticTexts["Image Referer"].waitForExistence(timeout: 5))
        let disclosure = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "No chapter address or cookies")).firstMatch
        XCTAssertTrue(disclosure.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Website address: https://fixture.invalid/."].exists)
        XCTAssertTrue(app.staticTexts["https://images.fixture.invalid"].exists)
        XCTAssertFalse(app.buttons["repositorySettings.confirmAge"].exists)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Image Referer install disclosure"
        attachment.lifetime = .keepAlways
        add(attachment)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["The Source was not installed or updated."].waitForExistence(timeout: 5))
        XCTAssertTrue(install.exists)
        install.tap()
        XCTAssertTrue(app.buttons["repositorySettings.continueInstall"].waitForExistence(timeout: 5))
        app.buttons["repositorySettings.continueInstall"].tap()
        XCTAssertTrue(app.buttons["Uninstall"].waitForExistence(timeout: 5))
    }
}

extension RepositorySettingsUITests {
    func testLongCombinedRefererDisclosureAtAX5CanBeReadDeclinedAndAccepted() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings", "-uitest-repository-referer-long",
                                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        let field = app.textFields["repositorySettings.url"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        revealSettingsControl(field, in: app)
        field.tap()
        field.typeText("https://fixture.invalid/index.json")
        let addRepository = app.buttons["repositorySettings.add"]
        revealSettingsControl(addRepository, in: app)
        addRepository.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10))
        let install = app.buttons["repositorySettings.install.referer-long"]
        revealSettingsControl(install, in: app)
        install.tap()
        let accept = app.buttons["repositorySettings.confirmAge"]
        XCTAssertTrue(accept.waitForExistence(timeout: 5))
        XCTAssertTrue(accept.isHittable)
        let content = app.scrollViews["repositorySettings.acknowledgementContent"]
        XCTAssertTrue(content.waitForExistence(timeout: 5))
        let first = app.staticTexts["repositorySettings.refererHost.https://img01.fixture.invalid"]
        let last = app.staticTexts["repositorySettings.refererHost.https://img32.fixture.invalid"]
        revealHost(first, in: content)
        XCTAssertEqual(first.label, "https://img01.fixture.invalid")
        attachDisclosure(app, name: "Referer-combined-AX5-first-host")
        try auditDisclosure(app)
        revealHost(last, in: content)
        XCTAssertEqual(last.label, "https://img32.fixture.invalid")
        XCTAssertTrue(accept.isHittable)
        XCTAssertTrue(app.buttons["Cancel"].isHittable)
        attachDisclosure(app, name: "Referer-combined-AX5-last-host")
        try auditDisclosure(app)
        XCTAssertTrue(app.buttons["Cancel"].isHittable)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(content.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["The install was cancelled. Nothing was added."].waitForExistence(timeout: 5))
        XCTAssertTrue(install.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Uninstall"].exists)
        revealSettingsControl(install, in: app)
        install.tap()
        XCTAssertTrue(accept.waitForExistence(timeout: 5))
        XCTAssertTrue(accept.isHittable)
        accept.tap()
        XCTAssertTrue(install.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Uninstall"].waitForExistence(timeout: 5))
    }

    private func auditDisclosure(_ app: XCUIApplication) throws {
        // Dynamic Type changes scroll geometry. Keep pixel/frame checks on the stable
        // layout, then run Dynamic Type separately, preserving every audit type.
        let stable = XCUIAccessibilityAuditType.all.subtracting(.dynamicType)
        XCTAssertEqual(stable.union(.dynamicType), .all)
        try app.performAccessibilityAudit(for: stable)
        try app.performAccessibilityAudit(for: .dynamicType)
    }

    /// Small, direction-aware drags avoid overshooting AX5 controls and then swiping
    /// forever at the bottom of Settings before the disclosure is ever opened.
    private func revealSettingsControl(_ control: XCUIElement, in app: XCUIApplication) {
        func visible() -> Bool {
            control.exists && control.isHittable
                && control.frame.minY >= app.navigationBars.firstMatch.frame.maxY
                && control.frame.maxY <= app.tabBars.firstMatch.frame.minY
        }
        for _ in 0..<60 {
            // `break`, not `where`: a `where` clause keeps evaluating the predicate for all 60
            // rounds after it is met, which cost this suite about four minutes on CI.
            if visible() { break }
            let needsDown = control.frame.minY < app.navigationBars.firstMatch.frame.maxY
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: needsDown ? 0.4 : 0.7))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: needsDown ? 0.65 : 0.45))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        XCTAssertTrue(visible(), "The Settings control must be fully exposed before disclosure setup continues")
    }

    private func revealHost(_ host: XCUIElement, in scroll: XCUIElement) {
        func contained() -> Bool {
            host.exists && host.isHittable && host.frame.minY >= scroll.frame.minY && host.frame.maxY <= scroll.frame.maxY
        }
        for _ in 0..<60 {
            if contained() { break }
            let above = host.frame.minY < scroll.frame.minY
            let fraction = min(0.7, max(0.22, abs(host.frame.midY - scroll.frame.midY) / scroll.frame.height))
            let startY = above ? 0.15 : 0.85
            let endY = startY + (above ? fraction : -fraction)
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: startY))
            let end = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: endY))
            start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        XCTAssertTrue(contained(), "The exact destination must be readable within the disclosure viewport")
    }

    private func attachDisclosure(_ app: XCUIApplication, name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = name + "-tree"
        tree.lifetime = .keepAlways
        add(tree)
    }
}

extension RepositorySettingsUITests {
    private func addFixtureRepository(in app: XCUIApplication, arguments: [String]) {
        app.launchArguments += ["-uitest-repository-settings"] + arguments
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        let field = app.textFields["repositorySettings.url"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        revealSettingsControl(field, in: app)
        field.tap()
        field.typeText("https://fixture.invalid/index.json")
        let add = app.buttons["repositorySettings.add"]
        revealSettingsControl(add, in: app)
        add.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10))
    }

    /// ADR-0003 Amendment 18: a Source with nothing further to disclose still asks first, and
    /// its row then offers a report that names it.
    func testOrdinaryInstallShowsTheNoticeAndItsRowOffersAReport() throws {
        let app = XCUIApplication()
        addFixtureRepository(in: app, arguments: ["-uitest-repository-plain"])
        let install = app.buttons["repositorySettings.install.plain"]
        XCTAssertTrue(install.waitForExistence(timeout: 5))
        revealSettingsControl(install, in: app)
        install.tap()
        let notice = app.staticTexts["repositorySettings.installNotice"]
        XCTAssertTrue(notice.waitForExistence(timeout: 5))
        XCTAssertTrue(notice.label.hasPrefix("Plain Source will receive your searches"))
        XCTAssertTrue(app.staticTexts["Install this Source?"].exists)
        XCTAssertFalse(app.buttons["repositorySettings.confirmAge"].exists)
        attachDisclosure(app, name: "Install notice")
        try auditDisclosure(app)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["The install was cancelled. Nothing was added."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Uninstall"].exists)

        revealSettingsControl(install, in: app)
        install.tap()
        let proceed = app.buttons["repositorySettings.continueInstall"]
        XCTAssertTrue(proceed.waitForExistence(timeout: 5))
        proceed.tap()
        let report = app.buttons["repositorySettings.report.plain"]
        XCTAssertTrue(report.waitForExistence(timeout: 5))
        XCTAssertEqual(report.label, "Report a problem with Plain Source")
        revealSettingsControl(report, in: app)
        XCTAssertGreaterThanOrEqual(report.frame.height, 44)
        attachDisclosure(app, name: "Source row with report link")
        // A simulator has no mail account, so this always takes the address sheet.
        report.tap()
        let body = app.staticTexts["reportProblem.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        XCTAssertTrue(body.label.contains("Source: Plain Source"))
        XCTAssertTrue(body.label.contains("Source ID: plain"))
        XCTAssertTrue(body.label.contains("Source version: 1"))
        app.buttons["reportProblem.copyAddress"].tap()
        XCTAssertTrue(app.staticTexts["Address copied"].waitForExistence(timeout: 5))
        attachDisclosure(app, name: "Report address sheet")
    }

    func testInstallNoticeAtLargestTextSize() throws {
        let app = XCUIApplication()
        addFixtureRepository(in: app, arguments: ["-uitest-repository-plain", "-UIPreferredContentSizeCategoryName",
                                                  "UICTContentSizeCategoryAccessibilityXXXL"])
        let install = app.buttons["repositorySettings.install.plain"]
        revealSettingsControl(install, in: app)
        install.tap()
        XCTAssertTrue(app.staticTexts["repositorySettings.installNotice"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["repositorySettings.continueInstall"].isHittable)
        XCTAssertTrue(app.buttons["Cancel"].isHittable)
        attachDisclosure(app, name: "Install notice AX5")
        try auditDisclosure(app)
    }

    func testSettingsReportLinkAtLargestTextSizeNamesNoSource() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings", "-UIPreferredContentSizeCategoryName",
                                "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.tabBars.buttons["Settings"].tap()
        let report = app.buttons["settings.reportProblem"]
        XCTAssertTrue(report.waitForExistence(timeout: 10))
        for _ in 0..<20 where !report.isHittable { app.swipeUp() }
        attachDisclosure(app, name: "Settings report link AX5")
        report.tap()
        let address = app.staticTexts["reportProblem.address"]
        XCTAssertTrue(address.waitForExistence(timeout: 5))
        XCTAssertEqual(address.label, "Email address: eliasrmagdaleno@gmail.com")
        XCTAssertFalse(app.staticTexts["reportProblem.body"].label.contains("Source ID"))
        attachDisclosure(app, name: "Report address sheet AX5")
        try auditDisclosure(app)
        let done = app.buttons["reportProblem.done"]
        for _ in 0..<20 where !done.isHittable { app.swipeUp() }
        attachDisclosure(app, name: "Report address sheet AX5 end")
        done.tap()
        XCTAssertTrue(address.waitForNonExistence(timeout: 5))
    }
}
