import XCTest

final class RepositorySettingsUITests: XCTestCase {
    override func setUpWithError() throws { continueAfterFailure = false }

    func testSignedRepositoryTrustSheetAtLargestTextSize() {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings", "-uitest-repository-signed",
                                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.addFixtureRepository()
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

    /// The system opens the link, as a web page does. It fills in the address and adds nothing.
    func testRepositoryLinkFillsInTheAddressAndWaitsForTheReader() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings"]
        app.launch()
        XCTAssertTrue(app.tabButton("Library").waitForExistence(timeout: 15))
        let fixture = "https://fixture.invalid/index.json"
        try openRepositoryLink("https://other.invalid/index.json")
        XCTAssertTrue(app.waitForRepositoryAddress("https://other.invalid/index.json"))
        // A second link replaces the first while the page is open.
        try openRepositoryLink(fixture)
        XCTAssertTrue(app.waitForRepositoryAddress(fixture))
        XCTAssertFalse(app.buttons["repositorySettings.install.fixture"].exists, "a link must never add by itself")
        app.buttons["repositorySettings.add"].tap()
        XCTAssertTrue(app.buttons["repositorySettings.install.fixture"].waitForExistence(timeout: 10))
    }

    /// The system starts the app without the fixture arguments, so this only checks the address.
    func testRepositoryLinkOpensAClosedApp() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings"]
        app.launch()
        XCTAssertTrue(app.tabButton("Library").waitForExistence(timeout: 15))
        app.terminate()
        try openRepositoryLink("https://fixture.invalid/index.json")
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15))
        XCTAssertTrue(app.waitForRepositoryAddress("https://fixture.invalid/index.json"))
    }

    private func openRepositoryLink(_ address: String) throws {
        var link = try XCTUnwrap(URLComponents(string: "etoki://add-repository"))
        link.queryItems = [URLQueryItem(name: "url", value: address)]
        XCUIDevice.shared.system.open(try XCTUnwrap(link.url))
    }

    func testInvalidRepositoryURLIsExplainedWithoutNetworkAccess() {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings"]
        app.launch()
        app.openSettingsPage("settings.sources", "settings.addRepository")
        let add = app.buttons["repositorySettings.add"]
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        XCTAssertTrue(app.staticTexts["Enter a valid HTTPS repository URL."].waitForExistence(timeout: 3))
    }

    func testRepositoryCanBeAddedAndItsSourceInstalledWithFixtureTransport() {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings"]
        app.launch()
        app.openSettings(showing: "settings.preferredSource")
        app.reveal(app.buttons["settings.preferredSource"])
        XCTAssertFalse(app.switches["Show adult content"].exists)
        app.addFixtureRepository()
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
        app.openRow("settings.source.fixture")
        XCTAssertTrue(app.buttons["Uninstall"].waitForExistence(timeout: 5))
        app.openSettings(showing: "settings.sources")
        let adultToggle = app.switches["Show adult content"]
        app.reveal(adultToggle)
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
        app.addFixtureRepository()
        app.buttons["repositorySettings.install.fixture"].tap()
        XCTAssertTrue(app.buttons["repositorySettings.confirmAge"].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["The install was cancelled. Nothing was added."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["repositorySettings.install.fixture"].exists)
        XCTAssertFalse(app.buttons["settings.source.fixture"].exists)
    }

    /// The ADR-0003 Amendment 10 disclosure: a Source that declares image-load reports is
    /// installed only past a sheet naming what is sent, and Cancel installs nothing.
    func testImageLoadReportsSheetGatesInstall() {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings", "-uitest-repository-reports"]
        app.launch()
        app.addFixtureRepository()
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
        XCTAssertFalse(app.buttons["settings.source.reporting"].exists)

        install.tap()
        let proceed = app.buttons["repositorySettings.continueInstall"]
        XCTAssertTrue(proceed.waitForExistence(timeout: 5))
        XCTAssertEqual(proceed.label, "Install")
        proceed.tap()
        XCTAssertTrue(app.buttons["settings.source.reporting"].waitForExistence(timeout: 5))
    }

    func testUninstallingASourceAsksFirst() {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings"]
        app.launch()
        app.addFixtureRepository()
        let install = app.buttons["repositorySettings.install.fixture"]
        XCTAssertTrue(install.waitForExistence(timeout: 5))
        install.tap()
        let confirmAge = app.buttons["repositorySettings.confirmAge"]
        XCTAssertTrue(confirmAge.waitForExistence(timeout: 5))
        confirmAge.tap()
        app.openRow("settings.source.fixture")
        let uninstall = app.buttons["repositorySettings.uninstall.fixture"]
        app.reveal(uninstall)
        uninstall.tap()
        let alert = app.alerts["Uninstall Fixture Source?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "uninstall-source"
        shot.lifetime = .keepAlways
        add(shot)
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 5))
        XCTAssertTrue(uninstall.exists, "cancelling keeps the Source")
        uninstall.tap()
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["Uninstall"].tap()
        XCTAssertTrue(uninstall.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["settings.source.fixture"].exists)
    }

    func testAddedRepositoryCanBeRemoved() {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings"]
        app.launch()
        app.addFixtureRepository()
        XCTAssertTrue(app.navigationBars["Fixture Repository"].waitForExistence(timeout: 5))
        let remove = app.buttons["repositorySettings.remove"]
        app.reveal(remove)
        remove.tap()
        let alert = app.alerts["Remove Fixture Repository?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 5))
        XCTAssertTrue(remove.exists, "cancelling keeps the repository")
        remove.tap()
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["Remove"].tap()
        XCTAssertTrue(app.navigationBars["Sources"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["settings.addRepository"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["settings.repository.Fixture Repository"].exists)
    }
}

extension RepositorySettingsUITests {
    func testRefererDisclosureNamesWebsiteAndImageHostAndDeclineLeavesSourceUninstalled() {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings", "-uitest-repository-referer"]
        app.launch()
        app.addFixtureRepository()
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
        XCTAssertTrue(app.buttons["settings.source.referer"].waitForExistence(timeout: 5))
    }
}

extension RepositorySettingsUITests {
    func testLongCombinedRefererDisclosureAtAX5CanBeReadDeclinedAndAccepted() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings", "-uitest-repository-referer-long",
                                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        app.addFixtureRepository()
        let install = app.buttons["repositorySettings.install.referer-long"]
        app.reveal(install)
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
        XCTAssertFalse(app.buttons["settings.source.referer-long"].exists)
        app.reveal(install)
        install.tap()
        XCTAssertTrue(accept.waitForExistence(timeout: 5))
        XCTAssertTrue(accept.isHittable)
        accept.tap()
        XCTAssertTrue(install.waitForNonExistence(timeout: 5))
        // The row that went away was the last one, so the list can settle at its bottom, with
        // the installed Source above the rows it has built.
        app.reveal(app.buttons["settings.source.referer-long"])
    }

    private func auditDisclosure(_ app: XCUIApplication, sheet: XCUIElement? = nil) throws {
        let sheet = sheet ?? app.scrollViews["repositorySettings.acknowledgementContent"]
        // Dynamic Type changes scroll geometry. Keep pixel/frame checks on the stable
        // layout, then run Dynamic Type separately, preserving every audit type.
        let stable = XCUIAccessibilityAuditType.all.subtracting(.dynamicType)
        XCTAssertEqual(stable.union(.dynamicType), .all)
        try app.auditAccessibility(for: stable, sheet: sheet) { issue in
            // Only an iPad's audit says a website address is not a readable label. The notice has to name it.
            UIDevice.current.userInterfaceIdiom == .pad && issue.auditType == .sufficientElementDescription
                && issue.element?.identifier.hasPrefix("repositorySettings.refererHost.") == true
        }
        try app.auditAccessibility(for: .dynamicType, sheet: sheet)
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
        app.addFixtureRepository()
    }

    /// ADR-0003 Amendment 18: a Source with nothing further to disclose still asks first, and
    /// its page then offers a report that names it.
    func testOrdinaryInstallShowsTheNoticeAndItsPageOffersAReport() throws {
        let app = XCUIApplication()
        addFixtureRepository(in: app, arguments: ["-uitest-repository-plain"])
        let install = app.buttons["repositorySettings.install.plain"]
        XCTAssertTrue(install.waitForExistence(timeout: 5))
        app.reveal(install)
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
        XCTAssertFalse(app.buttons["settings.source.plain"].exists)

        app.reveal(install)
        install.tap()
        let proceed = app.buttons["repositorySettings.continueInstall"]
        XCTAssertTrue(proceed.waitForExistence(timeout: 5))
        proceed.tap()
        app.openRow("settings.source.plain")
        let report = app.buttons["repositorySettings.report.plain"]
        XCTAssertTrue(report.waitForExistence(timeout: 5))
        XCTAssertEqual(report.label, "Report a problem with Plain Source")
        app.reveal(report)
        XCTAssertGreaterThanOrEqual(report.frame.height, 44)
        attachDisclosure(app, name: "Source page with report link")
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

    /// Advice to add a repository opens that page and closes the sheet it was given in.
    func testAddRepositoryAdviceOpensThePage() {
        let app = XCUIApplication()
        // One Source and one saved title, so neither sheet has another Source to offer.
        app.launchArguments += ["-uitest-updates-state", "refresh-complete"]
        app.launch()

        app.openTab("Library")
        app.openLibraryMenu()
        app.buttons["Migrate Sources…"].tap()
        followAddRepositoryAdvice(app, name: "Migrate Sources without another Source")

        app.openTab("Library")
        app.buttons["libraryCoverCard"].firstMatch.tap()
        let picker = app.buttons["sourcePicker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        picker.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        app.buttons["addSourceMenuItem"].tap()
        followAddRepositoryAdvice(app, name: "Add a Source without another Source")
    }

    private func followAddRepositoryAdvice(_ app: XCUIApplication, name: String) {
        let link = app.buttons["addRepositoryLink"]
        XCTAssertTrue(link.waitForExistence(timeout: 10), name)
        attachDisclosure(app, name: name)
        link.tap()
        XCTAssertTrue(link.waitForNonExistence(timeout: 10), "the sheet closes")
        let address = app.textFields["repositorySettings.url"]
        XCTAssertTrue(address.waitForExistence(timeout: 10), "the button opens the page it names")
        XCTAssertTrue(address.isHittable)
        attachDisclosure(app, name: name + ", after")
        // Back leads to the Sources page, not to the top of Settings.
        if !app.showsSettingsGroups {
            app.navigationBars["Add a repository"].buttons.firstMatch.tap()
            XCTAssertTrue(app.navigationBars["Sources"].waitForExistence(timeout: 5))
        }
    }

    func testInstallNoticeAtLargestTextSize() throws {
        let app = XCUIApplication()
        addFixtureRepository(in: app, arguments: ["-uitest-repository-plain", "-UIPreferredContentSizeCategoryName",
                                                  "UICTContentSizeCategoryAccessibilityXXXL"])
        let install = app.buttons["repositorySettings.install.plain"]
        app.reveal(install)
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
        app.openSettings()
        let report = app.buttons["settings.reportProblem"]
        app.reveal(report)
        attachDisclosure(app, name: "Settings report link AX5")
        report.tap()
        let address = app.staticTexts["reportProblem.address"]
        XCTAssertTrue(address.waitForExistence(timeout: 5))
        XCTAssertEqual(address.label, "Email address: eliasrmagdaleno@gmail.com")
        XCTAssertFalse(app.staticTexts["reportProblem.body"].label.contains("Source ID"))
        attachDisclosure(app, name: "Report address sheet AX5")
        try auditDisclosure(app, sheet: app.scrollViews.containing(.staticText, identifier: "reportProblem.address").firstMatch)
        let done = app.buttons["reportProblem.done"]
        for _ in 0..<20 where !done.isHittable { app.swipeUp() }
        attachDisclosure(app, name: "Report address sheet AX5 end")
        done.tap()
        XCTAssertTrue(address.waitForNonExistence(timeout: 5))
    }
}

private extension XCUIApplication {
    func waitForRepositoryAddress(_ address: String) -> Bool {
        let field = textFields.matching(identifier: "repositorySettings.url")
            .matching(NSPredicate(format: "value == %@", address)).firstMatch
        return field.waitForExistence(timeout: 15)
    }
}
