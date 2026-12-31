import XCTest

final class LocalMatchingUITests: XCTestCase {
    private let storageID = UUID().uuidString
    private let combineWarning = "This will combine with Existing provider work in your library. This can't be undone."
    private static let audited = XCUIAccessibilityAuditType.all.subtracting([.contrast, .textClipped])

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    func testConflictingRetainedMALShowsRefusalAndKeepsCurrentMatch() {
        let app = launch()
        openLocalWork(app)
        tapWhenHittable(app, app.buttons["matchLocalTitle"])
        selectCandidate(app, id: 9101)
        app.swipeUp()
        app.buttons["Use this match"].tap()
        app.buttons["localMatchSourceSkip"].tap()
        let combine = app.alerts["Combine these titles?"]
        XCTAssertTrue(combine.waitForExistence(timeout: 5))
        combine.buttons["Combine"].tap()
        XCTAssertTrue(app.staticTexts["Already matched; combined with your existing title."].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Matched to Provider title"].waitForExistence(timeout: 10))

        tapWhenHittable(app, app.buttons["changeLocalMatch"])
        selectCandidate(app, id: 9102)
        app.swipeUp()
        app.buttons["Use this match"].tap()
        attach(app, name: "local-match-retained-mal-refusal-before-scroll")
        app.buttons["localMatchSourceSkip"].tap()
        let refusal = app.staticTexts["localMatchStatus"]
        XCTAssertTrue(refusal.waitForExistence(timeout: 5))
        XCTAssertEqual(refusal.label, "This title already uses a different MyAnimeList entry. Its current match has been kept.")
        let visibleRefusal = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"),
                                                       object: refusal)
        XCTAssertEqual(XCTWaiter.wait(for: [visibleRefusal], timeout: 5), .completed,
                       "the refusal must be visible in the Match sheet without a manual scroll")
        attach(app, name: "local-match-retained-mal-refusal-after-scroll")
        XCTAssertFalse(app.alerts["Combine these titles?"].exists)
        XCTAssertFalse(app.staticTexts["Match confirmed."].exists)
        attach(app, name: "local-match-retained-mal-refusal")
        tapWhenHittable(app, app.buttons["Cancel"])
        XCTAssertTrue(app.staticTexts["Matched to Provider title"].waitForExistence(timeout: 10))
    }

    /// Two entries share the file's name, so nothing is guessed until the reader names the author.
    func testTheReadersAuthorFindsTheDetails() throws {
        let app = launch(extraArguments: ["-uitest-ask-find-details"])
        app.openTab("Library")
        XCTAssertTrue(app.buttons["Find details"].waitForExistence(timeout: 10))
        attach(app, name: "local-details-1-prompt")
        app.buttons["Find details"].tap()
        XCTAssertTrue(app.buttons["Find details"].waitForNonExistence(timeout: 5), "it is asked once")
        openLocalWork(app)
        XCTAssertTrue(app.staticTexts["No clear match was found. Check the title and author, or choose the match yourself."]
            .waitForExistence(timeout: 15))

        tapWhenHittable(app, app.buttons["editLocalDetails"])
        let author = app.descendants(matching: .any)["localDetailsAuthor"].firstMatch
        XCTAssertTrue(author.waitForExistence(timeout: 5))
        // Before the keyboard opens: its own text is not ours to audit.
        // The toolbar's own buttons do not grow; the system shows them large on a long press.
        try audit(app, screen: "local-details-editor", ignoringTextSizeOf: ["Save", "Cancel"])
        author.tap()
        author.typeText("Kato Ren")
        attach(app, name: "local-details-2-editor")
        app.navigationBars.buttons["Save"].tap()

        let found = app.staticTexts["localFoundDetails"]
        XCTAssertTrue(found.waitForExistence(timeout: 15))
        XCTAssertEqual(found.label, "Showing details for Alternate provider by Ren Kato, found on MyAnimeList.")
        XCTAssertTrue(app.staticTexts["The second fixture story."].exists)
        attach(app, name: "local-details-3-found")

        tapWhenHittable(app, app.buttons["confirmFoundDetails"])
        XCTAssertTrue(app.staticTexts["Matched to Alternate provider"].waitForExistence(timeout: 10))
        attach(app, name: "local-details-4-confirmed")
    }

    func testRetainedMALRefusalScrollsIntoViewAutomatically() {
        let app = launch(accessibilitySize: true)
        openLocalWork(app)
        tapWhenHittable(app, app.buttons["matchLocalTitle"])
        selectCandidate(app, id: 9101)
        app.swipeUp()
        app.buttons["Use this match"].tap()
        app.buttons["localMatchSourceSkip"].tap()
        let combine = app.alerts["Combine these titles?"]
        XCTAssertTrue(combine.waitForExistence(timeout: 5))
        combine.buttons["Combine"].tap()
        XCTAssertTrue(app.staticTexts["Already matched; combined with your existing title."]
            .waitForExistence(timeout: 5))
        app.buttons["Done"].tap()

        tapWhenHittable(app, app.buttons["changeLocalMatch"])
        selectCandidate(app, id: 9102)
        app.swipeUp()
        app.buttons["Use this match"].tap()
        app.swipeUp()
        attach(app, name: "local-match-retained-mal-refusal-xl-before-scroll")
        app.buttons["localMatchSourceSkip"].tap()

        let refusal = app.staticTexts["localMatchStatus"]
        XCTAssertTrue(refusal.waitForExistence(timeout: 5))
        XCTAssertEqual(refusal.label, "This title already uses a different MyAnimeList entry. Its current match has been kept.")
        let visibleRefusal = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"),
                                                       object: refusal)
        XCTAssertEqual(XCTWaiter.wait(for: [visibleRefusal], timeout: 5), .completed,
                       "the refusal must be visible in the Match sheet without a manual scroll")
        attach(app, name: "local-match-retained-mal-refusal-xl-after-scroll")
        XCTAssertFalse(app.alerts["Combine these titles?"].exists)
        XCTAssertFalse(app.staticTexts["Match confirmed."].exists)
    }

    func testExistingWorkShowsIrreversibleCombineWarning() throws {
        let app = launch(accessibilitySize: true)
        openLocalWork(app)
        XCTAssertTrue(app.staticTexts["Not matched"].waitForExistence(timeout: 10))

        tapWhenHittable(app, app.buttons["matchLocalTitle"])
        selectCandidate(app, id: 9101)
        app.swipeUp()
        app.buttons["Use this match"].tap()
        app.buttons["localMatchSourceSkip"].tap()
        let warning = app.alerts["Combine these titles?"]
        XCTAssertTrue(warning.waitForExistence(timeout: 5))
        XCTAssertTrue(warning.staticTexts[combineWarning].exists)
        // XCTest reports a non-element Dynamic Type issue for the system-owned alert at XL.
        try audit(app, screen: "local-match-combine-warning", types: Self.audited.subtracting(.dynamicType))
        warning.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["Not matched"].waitForExistence(timeout: 5),
                      "Cancel leaves the detail section unmatched")

        tapWhenHittable(app, app.buttons["matchLocalTitle"])
        selectCandidate(app, id: 9101)
        app.swipeUp()
        app.buttons["Use this match"].tap()
        app.buttons["localMatchSourceSkip"].tap()
        let combine = app.alerts["Combine these titles?"]
        XCTAssertTrue(combine.waitForExistence(timeout: 5))
        XCTAssertTrue(combine.staticTexts[combineWarning].exists)
        combine.buttons["Combine"].tap()
        XCTAssertTrue(app.staticTexts["Already matched; combined with your existing title."]
            .waitForExistence(timeout: 5))
        try audit(app, screen: "local-match-done")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Matched to Provider title"].waitForExistence(timeout: 10))
    }

    func testMatchSheetIsAccessibleAndUnmatchIsExplicit() throws {
        let app = launch(accessibilitySize: true)
        openLocalWork(app)
        let section = app.descendants(matching: .any)["localMetadataSection"]
        XCTAssertTrue(section.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Not matched"].exists)
        let start = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start Reading'")).firstMatch
        XCTAssertTrue(start.isHittable, "reading is offered without scrolling")
        XCTAssertLessThan(start.frame.maxY, chapter(app, containing: "Local fixture chapter").frame.minY)
        let heading = app.staticTexts["Metadata and sync"].firstMatch
        XCTAssertLessThan(chapter(app, containing: "Local fixture chapter").frame.maxY, heading.frame.minY,
                          "matching waits below the chapters")
        let matchButton = app.buttons["matchLocalTitle"]
        scrollBelowBar(app, heading)
        XCTAssertTrue(matchButton.isHittable, "the whole section is on screen")
        attach(app, name: "local-match-detail")
        // Two calls because the page is scrolled (#442). Together they run every check.
        try audit(app, screen: "local-match-detail", types: Self.audited.subtracting(.dynamicType), inSheet: false)
        try audit(app, screen: "local-match-detail", types: .dynamicType, inSheet: false)

        tapWhenHittable(app, matchButton)
        let first = app.buttons["localMatchCandidate-9101"]
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        XCTAssertEqual(first.value as? String, "Not selected")
        XCTAssertTrue(first.label.contains("Provider title, matched spelling Series, More than one possible match"),
                      first.label)
        attach(app, name: "local-match-sheet-accessibility-xl")
        // The Dynamic Type check reports this list's buttons at every size and scroll position, though
        // their text grows. `testMatchSheetButtonsGrowWithTheTextSize` measures it. In the small iPad
        // sheet the list drops those rows during the check, so the reports arrive without an element;
        // with the rows taken out there are none (2026-12-30).
        try audit(app, screen: "local-match-sheet", ignoringTextSizeOf: ["Use this match"])

        first.tap()
        XCTAssertEqual(first.value as? String, "Selected")
        selectCandidate(app, id: 9102)
        app.swipeUp()
        app.buttons["Use this match"].tap()
        app.buttons["localMatchSourceSkip"].tap()
        XCTAssertTrue(app.staticTexts["Match confirmed."].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Matched to Alternate provider"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["localMatchReadOnSource"].exists, "Skip matches metadata without a reading copy")

        tapWhenHittable(app, app.buttons["unmatchLocalTitle"])
        let confirmation = app.buttons.matching(identifier: "unmatchLocalTitleConfirm").firstMatch
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5), "positive control: the explicit Unmatch action is presented")
        XCTAssertTrue(app.staticTexts[
            "Your local chapters and read history stay on this device. This stops future progress sync for this match."
        ].exists)
        confirmation.tap()
        XCTAssertTrue(app.staticTexts["Not matched"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["localMatchReadOnSource"].exists)
    }

    /// Covers what the audit above leaves out: these buttons really follow the text size.
    /// A row is 44 points of button plus padding until its text is taller than that.
    func testMatchSheetButtonsGrowWithTheTextSize() throws {
        var heights: [String: [CGFloat]] = [:]
        for size in ["UICTContentSizeCategoryL", "UICTContentSizeCategoryAccessibilityXXXL"] {
            let app = launch(extraArguments: ["-UIPreferredContentSizeCategoryName", size])
            openLocalWork(app)
            tapWhenHittable(app, app.buttons["matchLocalTitle"])
            XCTAssertTrue(app.buttons["localMatchCandidate-9101"].waitForExistence(timeout: 10))
            for title in ["Use this match", "Search by another title…", "Search again", "Cancel"] {
                let row = title.hasSuffix("…") ? app.staticTexts[title] : app.buttons[title]
                for _ in 0..<6 where !row.exists { app.swipeUp() }
                XCTAssertTrue(row.exists, title)
                heights[title, default: []].append(row.frame.height)
            }
            attach(app, name: "match-sheet-\(size)")
            app.terminate()
        }
        for (title, height) in heights {
            XCTAssertGreaterThan(height[1], height[0] + 10, "'\(title)' grows with the text size")
        }
    }

    func testReadingSourceSelectsSameMALCopyExplicitly() throws {
        let app = launch()
        openLocalWork(app)
        tapWhenHittable(app, app.buttons["matchLocalTitle"])
        selectCandidate(app, id: 9102)
        app.swipeUp()
        app.buttons["Use this match"].tap()

        let copy = app.buttons["localMatchSourceRow-local-matching-fixture-reading-copy-same-9102"]
        XCTAssertTrue(copy.waitForExistence(timeout: 10))
        XCTAssertTrue(copy.label.contains("Alternate provider copy"), copy.label)
        XCTAssertTrue(copy.label.contains("Fixture Source"), copy.label)
        XCTAssertTrue(copy.label.contains("Same MyAnimeList entry"), copy.label)
        XCTAssertEqual(copy.value as? String, "Not selected")
        attach(app, name: "local-match-reading-source-before-audit")
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "local-match-reading-source-accessibility-tree"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
        try audit(app, screen: "local-match-reading-source")

        copy.tap()
        XCTAssertEqual(copy.value as? String, "Selected")
        app.buttons["localMatchSourceUse"].tap()
        XCTAssertTrue(app.staticTexts["Match confirmed."].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Matched to Alternate provider"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Reading source: Fixture Source"].waitForExistence(timeout: 10))
        try assertReadOnOpensSelectedCopy(app)
    }

    func testReadOnPersistsAcrossRelaunchAndUnmatchRemovesRow() throws {
        var app = launch()
        openLocalWork(app)
        XCTAssertFalse(app.buttons["localMatchReadOnSource"].exists)
        confirmReadingCopy(app)
        app.terminate()
        app = launch(extraArguments: ["-uitest-local-matching-reuse"])
        openLocalWork(app)
        XCTAssertTrue(app.staticTexts["Matched to Alternate provider"].waitForExistence(timeout: 10),
                      "Relaunch must load persisted confirmation without reseeding")
        try assertReadOnOpensSelectedCopy(app)
        tapWhenHittable(app, app.buttons["unmatchLocalTitle"])
        let confirmation = app.buttons.matching(identifier: "unmatchLocalTitleConfirm").firstMatch
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.tap()
        XCTAssertTrue(app.staticTexts["Not matched"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["localMatchReadOnSource"].exists)
    }

    func testReadOnDisappearsWhenSourceIsUnregisteredAfterRelaunch() {
        var app = launch()
        openLocalWork(app)
        confirmReadingCopy(app)
        XCTAssertTrue(app.buttons["localMatchReadOnSource"].waitForExistence(timeout: 10))
        app.terminate()
        app = launch(extraArguments: ["-uitest-local-matching-reuse", "-uitest-local-matching-source-unregistered"])
        openLocalWork(app)
        XCTAssertTrue(app.staticTexts["Matched to Alternate provider"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["localMatchReadOnSource"].exists)
    }

    func testReadOnHonorsExactCopyWithCompetingPinAndRemovalUpdatesLocalPage() throws {
        let app = launch(extraArguments: ["-uitest-local-matching-pin"])
        openLocalWork(app)
        assertLocalStamp(app)
        confirmReadingCopy(app)
        try assertReadOnOpensSelectedCopy(app)
        // Read-on did not replace the stored pin: an ordinary remote opening still uses it.
        app.navigationBars.buttons.firstMatch.tap()
        app.openTab("Home")
        let ordinary = app.buttons.matching(identifier: "mangaCoverCard")
            .matching(NSPredicate(format: "label CONTAINS %@", "Ordinary remote opening")).firstMatch
        XCTAssertTrue(ordinary.waitForExistence(timeout: 10))
        ordinary.tap()
        XCTAssertTrue(chapter(app, containing: "Chapter from local-matching-pinned for pinned-other-copy")
            .waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["sourcePicker"].label.contains("Pinned Source"))
        app.navigationBars.buttons.firstMatch.tap()
        openLocalWork(app)
        assertLocalStamp(app)
        tapWhenHittable(app, app.buttons["localMatchReadOnSource"])
        XCTAssertTrue(chapter(app, containing: "Chapter from local-matching-fixture for reading-copy-same-9102")
            .waitForExistence(timeout: 10))
        for _ in 0..<6 where !app.buttons["sourcePicker"].isHittable { app.swipeDown() }
        app.buttons["sourcePicker"].tap()
        app.buttons["removeSourceMenu"].tap()
        app.buttons["removeSourceMenuItem.local-matching-fixture"].tap()
        let removal = app.alerts["Remove Fixture Source from this title?"].buttons
            .matching(identifier: "removeSourceSameTitle").firstMatch
        XCTAssertTrue(removal.waitForExistence(timeout: 5))
        removal.tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Matched to Alternate provider"].waitForExistence(timeout: 10))
        let removed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
                                                object: app.buttons["localMatchReadOnSource"])
        XCTAssertEqual(XCTWaiter.wait(for: [removed], timeout: 5), .completed)
        XCTAssertFalse(app.buttons["localMatchReadOnSource"].exists, "A removed copy cannot be opened from the retained match record")
        assertLocalStamp(app)
    }

    func testFinalReadingSourceScreenAtAX5() throws {
        let app = launch(extraArguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        openLocalWork(app)
        tapWhenHittable(app, app.buttons["matchLocalTitle"])
        selectCandidate(app, id: 9102)
        tapWhenHittable(app, app.buttons["Use this match"])
        XCTAssertTrue(app.buttons["localMatchSourceSkip"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["localMatchSourceRow-local-matching-fixture-reading-copy-same-9102"].exists)
        attach(app, name: "turn3-final-reading-source-ax5")
        attachHierarchy(app, name: "turn3-final-reading-source-ax5-tree")
        try audit(app, screen: "turn3-final-reading-source-ax5")
    }

    private func confirmReadingCopy(_ app: XCUIApplication) {
        tapWhenHittable(app, app.buttons["matchLocalTitle"])
        selectCandidate(app, id: 9102)
        tapWhenHittable(app, app.buttons["Use this match"])
        let copy = app.buttons["localMatchSourceRow-local-matching-fixture-reading-copy-same-9102"]
        XCTAssertTrue(copy.waitForExistence(timeout: 10))
        tapWhenHittable(app, copy)
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Selected"), object: copy)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed,
                       "the tapped reading copy must become selected before Use")
        app.buttons["localMatchSourceUse"].tap()
        XCTAssertTrue(app.staticTexts["Match confirmed."].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Matched to Alternate provider"].waitForExistence(timeout: 10))
    }

    private func assertReadOnOpensSelectedCopy(_ app: XCUIApplication) throws {
        let link = app.buttons["localMatchReadOnSource"]
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        XCTAssertEqual(link.label, "Read on Fixture Source")
        // Subtracting screen positions can leave a 44-point row at 43.9999999.
        XCTAssertGreaterThanOrEqual(link.frame.height, 43.99)
        tapWhenHittable(app, link)
        XCTAssertTrue(chapter(app, containing: "Chapter from local-matching-fixture for reading-copy-same-9102")
            .waitForExistence(timeout: 10),
                      "The destination must fetch the chosen sourceId AND mangaId, despite any Work pin")
        XCTAssertTrue(app.buttons["sourcePicker"].label.contains("Fixture Source"))
        attach(app, name: "turn3-read-on-exact-copy")
        attachHierarchy(app, name: "turn3-read-on-exact-copy-tree")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Matched to Alternate provider"].waitForExistence(timeout: 10))
        assertLocalStamp(app)
        XCTAssertTrue(chapter(app, containing: "Local fixture chapter").waitForExistence(timeout: 10),
                      "Returning keeps the original Local chapter request and default")
        attach(app, name: "turn3-returned-local-default")
        attachHierarchy(app, name: "turn3-returned-local-default-tree")
    }

    private func assertLocalStamp(_ app: XCUIApplication) {
        XCTAssertTrue(app.descendants(matching: .any)["Source: Local"].exists)
        XCTAssertFalse(app.buttons["sourcePicker"].exists, "Local has a plain stamp, never the remote source picker")
    }

    private func chapter(_ app: XCUIApplication, containing title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
    }

    private func attachHierarchy(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(string: app.debugDescription)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func launch(accessibilitySize: Bool = false, extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uitest-local-matching"] + extraArguments
        if accessibilitySize {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
        }
        app.launchEnvironment["MANGACARTA_UI_TEST_STORAGE_ID"] = storageID
        app.launch()
        return app
    }

    private func openLocalWork(_ app: XCUIApplication) {
        app.openTab("Library")
        let localCard = app.buttons.matching(identifier: "libraryCoverCard")
            .matching(NSPredicate(format: "label CONTAINS %@", "Series")).firstMatch
        XCTAssertTrue(localCard.waitForExistence(timeout: 10))
        localCard.tap()
    }

    private func selectCandidate(_ app: XCUIApplication, id: Int) {
        let candidate = app.buttons["localMatchCandidate-\(id)"]
        XCTAssertTrue(candidate.waitForExistence(timeout: 10))
        candidate.tap()
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Selected"),
                                                 object: candidate)
        XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 5), .completed,
                       "the tapped candidate must become selected before continuing")
    }

    private func audit(_ app: XCUIApplication, screen: String,
                       types: XCUIAccessibilityAuditType = audited,
                       ignoringTextSizeOf ignored: Set<String> = [], inSheet: Bool = true) throws {
        let controlIDs = ["matchLocalTitle", "changeLocalMatch", "unmatchLocalTitle",
                          "localMatchCandidate-9101", "localMatchCandidate-9102"]
        for identifier in controlIDs {
            let control = app.buttons[identifier]
            if control.exists {
                XCTAssertFalse(control.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                               "[\(screen)] control \(identifier) needs an accessible label")
            }
        }
        try app.auditAccessibility(for: types, sheet: inSheet ? app.windows.firstMatch : nil) { issue in
            if issue.auditType == .dynamicType, !ignored.isEmpty {
                guard let element = issue.element else { return UIDevice.current.userInterfaceIdiom == .pad }
                if ignored.contains(element.label) { return true }
            }
            let element = issue.element.map { "'\($0.label)' (id '\($0.identifier)')" } ?? "no element"
            XCTFail("[\(screen)] \(issue.compactDescription): \(element)")
            return true
        }
    }

    private func attach(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Puts the element just under the navigation bar, or as near as the end of the page allows.
    /// The audit reports text that is sliding behind the bar's Back button as inaccessible, whatever the text is (2026-12-24: one line
    /// on a 17 Pro Max, another on a 17 Pro), so where a swipe happens to stop decides the result.
    private func scrollBelowBar(_ app: XCUIApplication, _ element: XCUIElement) {
        let top = app.navigationBars.firstMatch.frame.maxY + 8
        // Mid-page: along the right edge, CI's iOS 26.2 never scrolled.
        let middle = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        var last = CGFloat.infinity
        while abs(element.frame.minY - top) > 6, abs(element.frame.minY - last) > 1 {
            last = element.frame.minY
            let distance = min(max(top - element.frame.minY, -300), 300)
            // The first 10 points only start the scroll.
            let drag = distance + (distance < 0 ? -10 : 10)
            middle.press(forDuration: 0.05, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: drag)),
                         withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTAssertGreaterThanOrEqual(element.frame.minY, top - 6, "the section starts below the bar")
    }

    private func tapWhenHittable(_ app: XCUIApplication, _ button: XCUIElement) {
        for _ in 0..<6 where !button.isHittable { app.swipeUp() }
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: button)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 5), .completed)
        button.tap()
    }
}
