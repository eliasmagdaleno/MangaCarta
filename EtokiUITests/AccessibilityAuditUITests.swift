import XCTest

/// Xcode's automated accessibility audit over the screens #90's VoiceOver pass walks — Home,
/// Library, detail, reader and Settings — using a local import, so it needs no network or
/// repository. It catches missing descriptions, undersized hit regions and Dynamic Type gaps
/// before a person spends a device session on them. It does **not** replace that pass:
/// traversal order, announcements and focus restoration still need a human with VoiceOver on.
///
/// Two audit types are left out because they misfire here (checked 2026-10-01 against
/// screenshots of each finding):
/// - `.contrast` flags text scrolled under the translucent tab bar, which it samples through
///   the blur. Real contrast failures still need an eye; the one it found (Library chip
///   counts at 60% opacity) was fixed alongside this test.
/// - `.textClipped` flags single-line titles and labels that render whole.
final class AccessibilityAuditUITests: XCTestCase {
    private let storageID = UUID().uuidString
    private static let audited = XCUIAccessibilityAuditType.all.subtracting([.contrast, .textClipped])
    /// Whether this test has scrolled its screen; see `audit`. A fresh test case instance
    /// runs each test method, so it starts false every time.
    private var hasScrolled = false

    override func setUpWithError() throws {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
    }

    func testCoreScreensPassTheAccessibilityAudit() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-local-import", "-uitest-import-fixture", "deflated"]
        app.launchEnvironment["MANGACARTA_UI_TEST_STORAGE_ID"] = storageID
        app.launchEnvironment["MANGACARTA_UI_FIXTURE_BASE64"] = LocalImportUITests.fixtureBase64
        app.launch()

        XCTAssertTrue(app.tabButton("Library").waitForExistence(timeout: 10))
        try audit(app, screen: "home")

        app.openTab("Library")
        let card = app.buttons["libraryCoverCard"]
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        try audit(app, screen: "library")

        card.tap()
        let read = app.buttons.matching(NSPredicate(
            format: "label CONTAINS[c] 'Start Reading' OR label CONTAINS[c] 'Continue'")).firstMatch
        XCTAssertTrue(read.waitForExistence(timeout: 15))
        try audit(app, screen: "detail")

        read.tap()
        XCTAssertTrue(app.buttons["Close reader"].waitForExistence(timeout: 10))
        try audit(app, screen: "reader")
        app.buttons["Close reader"].tap()

        app.openSettings(showing: "settings.collections")
        XCTAssertTrue(app.buttons["settings.collections"].waitForExistence(timeout: 10))
        // Without the Dynamic Type check: it reports the link rows as "partially unsupported",
        // though they do grow at every size (screenshots, 2026-12-22). It may be counting rows that
        // growth pushes off screen; not proven. `testSettingsRowsGrowWithTheTextSize` measures them.
        try audit(app, screen: "settings", types: Self.audited.subtracting(.dynamicType))
        app.openSettingsPage("settings.reader")
        try audit(app, screen: "settings-reader", types: Self.audited.subtracting(.dynamicType))
        app.openSettingsPage("settings.files")
        try audit(app, screen: "settings-files")
    }

    /// The Settings page's headers, rows and values are taller at the largest text size, wherever
    /// they sit. "Sources" is left out: a header and a row share that label.
    func testSettingsRowsGrowWithTheTextSize() throws {
        let titles = ["Reading", "Appearance", "Default reading mode", "Library", "Collections",
                      "Files on this device", "Watched folder", "Your servers", "Preferred source",
                      "Best available", "Updates and accounts", "Notify about new chapters", "MyAnimeList"]
        let standard = try settingsTextHeights(titles, size: "UICTContentSizeCategoryL")
        let largest = try settingsTextHeights(titles, size: "UICTContentSizeCategoryAccessibilityXXXL")
        for title in titles {
            let before = try XCTUnwrap(standard[title]), after = try XCTUnwrap(largest[title])
            XCTAssertGreaterThan(after, before * 1.5, "'\(title)' grows with the text size")
        }
    }

    /// Library's question about finding details. The Dynamic Type check is left out: the question
    /// grows until it pushes the covers off screen, and the check reports whatever left as unable
    /// to grow. This measures the text instead.
    func testTheFindDetailsQuestionIsAccessibleAndGrows() throws {
        var heights: [[String: CGFloat]] = []
        for size in ["UICTContentSizeCategoryL", "UICTContentSizeCategoryAccessibilityXXXL"] {
            let app = XCUIApplication()
            app.launchArguments += ["-uitest-local-import", "-uitest-import-fixture", "deflated",
                                    "-uitest-ask-find-details", "-UIPreferredContentSizeCategoryName", size]
            app.launchEnvironment["MANGACARTA_UI_TEST_STORAGE_ID"] = storageID
            app.launchEnvironment["MANGACARTA_UI_FIXTURE_BASE64"] = LocalImportUITests.fixtureBase64
            app.launch()
            app.openTab("Library")
            XCTAssertTrue(app.staticTexts["Find covers and details for your files?"].waitForExistence(timeout: 15))
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "find-details-\(size)"
            shot.lifetime = .keepAlways
            add(shot)
            if heights.isEmpty {
                try audit(app, screen: "library-question", types: Self.audited.subtracting(.dynamicType))
            }
            var sizes: [String: CGFloat] = [:]
            sizes["question"] = app.staticTexts["Find covers and details for your files?"].frame.height
            for title in ["Find details", "Not now"] {
                for _ in 0..<4 where !app.buttons[title].isHittable { app.swipeUp(velocity: .slow) }
                XCTAssertTrue(app.buttons[title].isHittable, "'\(title)' can be reached")
                sizes[title] = app.buttons[title].staticTexts.firstMatch.exists
                    ? app.buttons[title].staticTexts.firstMatch.frame.height : app.buttons[title].frame.height
            }
            heights.append(sizes)
            app.terminate()
        }
        for (title, before) in heights[0] {
            XCTAssertGreaterThan(try XCTUnwrap(heights[1][title]), before * 1.15, "'\(title)' grows with the text size")
        }
    }

    /// A row in the same group as each title, for an iPad, which shows one group at a time.
    private static let rowBeside = [
        "Reading": "settings.reader", "Appearance": "settings.reader", "Default reading mode": "settings.reader",
        "Your servers": "settings.servers", "Preferred source": "settings.servers", "Best available": "settings.servers",
        "Updates and accounts": "settings.myAnimeList", "Notify about new chapters": "settings.myAnimeList",
        "MyAnimeList": "settings.myAnimeList"
    ]

    private func settingsTextHeights(_ titles: [String], size: String) throws -> [String: CGFloat] {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-repository-settings", "-UIPreferredContentSizeCategoryName", size]
        app.launch()
        app.openSettings()
        var heights: [String: CGFloat] = [:]
        for title in titles {
            app.showSettingsGroup(of: Self.rowBeside[title] ?? "settings.collections")
            let text = app.staticTexts[title].firstMatch
            for _ in 0..<8 where !text.exists { app.swipeUp(velocity: .slow) }
            XCTAssertTrue(text.exists, "'\(title)' is on the Settings page")
            heights[title] = text.frame.height
        }
        app.terminate()
        return heights
    }

    /// Notification-actions AC 10: the muted state is spoken, the unmute control is a named
    /// native control reachable without sight, and Home with a muted row passes the audit.
    func testNotificationMuteControlsAreAccessible() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-updates-state", "updates-filter"]
        app.launch()
        let row = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Fixture Update Title,")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "positive control: the update row exists")
        XCTAssertFalse(row.label.contains("Muted"))

        row.press(forDuration: 1.0)
        let mute = app.buttons["Mute notifications"]
        XCTAssertTrue(mute.waitForExistence(timeout: 5))
        mute.tap()   // closes the menu by its own entry (CI's iOS 26.2 quirk)
        XCTAssertTrue(XCTWaiter.wait(for: [XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "Muted"), object: row)],
                                     timeout: 5) == .completed,
                      "VoiceOver hears the muted state in the row: \(row.label)")

        row.press(forDuration: 1.0)
        let unmute = app.buttons["Unmute notifications"]
        XCTAssertTrue(unmute.waitForExistence(timeout: 5), "the unmute control is named, not an icon")
        // Close the menu by tapping its entry; unmuting is not under test here, so mute again.
        unmute.tap()
        row.press(forDuration: 1.0)
        XCTAssertTrue(mute.waitForExistence(timeout: 5))
        mute.tap()
        XCTAssertTrue(row.label.contains("Muted"))

        // Scoped to the row and its control: Home's other controls have their own audit in
        // testCoreScreensPassTheAccessibilityAudit, and their findings are not this feature's.
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "a11y-home-muted-update-row"
        shot.lifetime = .keepAlways
        add(shot)
        var rowAudited = false
        try app.performAccessibilityAudit(for: Self.audited) { issue in
            guard let element = issue.element else { return true }
            let isRow = element.label.hasPrefix("Fixture Update Title,")
                || element.identifier == "workMuteToggle"
            if isRow {
                rowAudited = true
                XCTFail("[home-muted-update-row] \(issue.compactDescription): '\(element.label)'")
            }
            return true
        }
        XCTAssertFalse(rowAudited, "the muted row and its control pass the audit")
    }

    /// Updates spec, Accessibility: the Updates screen, reached from Library's Updates chip,
    /// passes the audit with its chapter rows loaded and a Work's trailing menu in reach.
    func testUpdatesScreenPassesTheAccessibilityAudit() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-updates-state", "updates-screen"]
        app.launch()
        app.openTab("Library")
        let entry = app.buttons["libraryUpdatesEntry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "positive control: the Updates entry exists")
        try audit(app, screen: "library-updates-entry")

        entry.tap()
        XCTAssertTrue(app.navigationBars["Updates"].waitForExistence(timeout: 10))
        let chapter = app.buttons.matching(identifier: "updatesChapterLink").firstMatch
        XCTAssertTrue(chapter.waitForExistence(timeout: 10), "positive control: chapter rows loaded")
        // Audit both terminal fixture states; loading has its own held-request audit.
        XCTAssertTrue(app.buttons["updatesChaptersRetry"].waitForExistence(timeout: 10),
                      "positive control: the second Work finished loading")
        XCTAssertTrue(app.buttons["Actions for Fixture Update Title"].exists)
        // Without the Dynamic Type check at first: it flags "Yesterday" when that heading sits
        // just above the tab bar, and not when the same heading is scrolled to mid-screen
        // (checked 2026-11-26). "Today", the same component, passes. The audits below
        // together run every check over both sections.
        try audit(app, screen: "updates", types: Self.audited.subtracting(.dynamicType))
        // The Dynamic Type check grows the text during the audit, and a section it pushes off
        // screen is reported as "partially unsupported" whatever its font (2026-12-22: "Yesterday"
        // and "Try Again" failed when only the fonts above them changed). So check one section
        // at a time, unscrolled, with the other one collapsed. Between them every row is covered.
        let first = expandButton(in: app, title: "Fixture Update Title")
        let second = expandButton(in: app, title: "Second Fixture Title")
        first.tap()
        XCTAssertTrue(app.buttons["updatesChaptersRetry"].isHittable, "the second section is in view")
        try audit(app, screen: "updates-second-dynamic-type", types: .dynamicType)
        first.tap()
        second.tap()
        XCTAssertTrue(chapter.waitForExistence(timeout: 5))
        XCTAssertTrue(chapter.isHittable, "the first section is in view")
        // "Yesterday" sits at the bottom edge here; the audit above covered it in view.
        try audit(app, screen: "updates-first-dynamic-type", types: .dynamicType, ignoring: ["Yesterday"])
        second.tap()
        scrollUp(app)
        try audit(app, screen: "updates-scrolled", types: Self.audited.subtracting(.dynamicType))
    }

    /// Home's For you carousel is one control, with nothing on the covers left to stumble over.
    func testForYouCarouselPassesTheAccessibilityAudit() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-updates-state", "continue-reading", "-uitest-recommendations"]
        app.launch()
        let carousel = app.descendants(matching: .any)["recommendationCarousel"].firstMatch
        XCTAssertTrue(carousel.waitForExistence(timeout: 10))
        let limit = app.windows.firstMatch.frame.maxY - 100
        for _ in 0..<5 where carousel.frame.maxY > limit { app.swipeUp(velocity: .slow) }
        XCTAssertLessThanOrEqual(carousel.frame.maxY, limit)
        // Not the Dynamic Type check: the screen is scrolled (#442), and the carousel itself gives way
        // to a list at the sizes it tries. UpdatesUITests covers that list at the largest size.
        try audit(app, screen: "home-for-you", types: Self.audited.subtracting(.dynamicType))
    }

    /// A slow Source keeps visible placeholders on screen. They belong to the same
    /// accessible loading element as the progress row, rather than becoming hidden text.
    func testUpdatesLoadingChaptersAreAccessible() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-updates-state", "updates-screen", "-uitest-hold-update-chapters"]
        app.launch()
        app.openTab("Library")
        let entry = app.buttons["libraryUpdatesEntry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
        entry.tap()
        XCTAssertTrue(app.buttons.matching(identifier: "updatesChapterLink").firstMatch.waitForExistence(timeout: 10))
        let loading = app.descendants(matching: .any).matching(identifier: "updatesChaptersLoading").firstMatch
        XCTAssertTrue(loading.waitForExistence(timeout: 10))
        scrollUp(app)
        XCTAssertTrue(loading.isHittable)
        XCTAssertEqual(loading.label, "Loading 1 new chapter for Second Fixture Title")
        XCTAssertGreaterThan(loading.frame.height, 44,
                             "The loading element covers the placeholder as well as the progress row")
        try audit(app, screen: "updates-loading", types: .elementDetection)
    }

    private func expandButton(in app: XCUIApplication, title: String) -> XCUIElement {
        app.buttons.matching(identifier: "updatesWorkExpand")
            .matching(NSPredicate(format: "value == %@", title)).firstMatch
    }

    /// Scrolls up and records it, so `audit` can apply the scrolled-screen rule.
    private func scrollUp(_ app: XCUIApplication) {
        app.swipeUp()
        hasScrolled = true
    }

    /// Fails once per finding, naming the screen and element, and attaches the screen so a
    /// failure can be judged without re-running.
    /// `ignoring` holds exact labels that another audit in the same test covers.
    private func audit(_ app: XCUIApplication, screen: String,
                       types: XCUIAccessibilityAuditType = audited, ignoring: Set<String> = []) throws {
        // #442: on a scrolled screen, the Dynamic Type check changes the scroll offset in the
        // middle of an audit (100% before, 75% at the finding), so element detection compares
        // one layout's pixels with another's accessibility frames and reports text with no
        // element. It fails only some of the time, so a combined audit can pass and prove
        // nothing. Refuse it outright: once scrolled, the two checks need separate calls.
        if hasScrolled, types.contains(.dynamicType), types.contains(.elementDetection) {
            XCTFail("[\(screen)] audit Dynamic Type and element detection in separate calls "
                    + "on a scrolled screen (#442)")
            return
        }
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "a11y-\(screen)"
        shot.lifetime = .keepAlways
        add(shot)
        try app.auditAccessibility(for: types) { issue in
            if let label = issue.element?.label, ignoring.contains(label) { return true }
            let element = issue.element.map { "'\($0.label)' (id '\($0.identifier)')" } ?? "no element"
            let diagnostics = XCTAttachment(string: """
                Audit type: \(issue.auditType.rawValue)
                \(issue.detailedDescription)
                \(app.debugDescription)
                """)
            diagnostics.name = "a11y-\(screen)-finding"
            diagnostics.lifetime = .keepAlways
            self.add(diagnostics)
            XCTFail("[\(screen)] \(issue.compactDescription): \(element). \(issue.detailedDescription)")
            return false
        }
    }
}
