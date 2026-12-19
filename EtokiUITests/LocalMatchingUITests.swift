import XCTest

final class LocalMatchingUITests: XCTestCase {
    private let storageID = UUID().uuidString
    private let combineWarning = "This will combine with Existing provider work in your library. This can't be undone."
    private static let audited = XCUIAccessibilityAuditType.all.subtracting([.contrast, .textClipped])

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    func testDebug519Loop() {
        continueAfterFailure = true
        let env = ProcessInfo.processInfo.environment
        let count = Int(env["DEBUG519_COUNT"] ?? "10") ?? 10
        let reps = Int(env["DEBUG519_REPS"] ?? "5") ?? 5
        var failures = 0, taps = 0
        for index in 0..<count {
            let app = XCUIApplication()
            app.launchArguments = ["-uitest-local-matching", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]
            for (key, value) in env where key.hasPrefix("DEBUG519_") { app.launchEnvironment[key] = value }
            app.launchEnvironment["MANGACARTA_UI_TEST_STORAGE_ID"] = UUID().uuidString
            app.launch()
            app.tabBars.buttons["Library"].tap()
            let card = app.buttons.matching(identifier: "libraryCoverCard")
                .matching(NSPredicate(format: "label CONTAINS %@", "Series")).firstMatch
            for rep in 0..<reps {
                guard card.waitForExistence(timeout: 10) else { print("DEBUG519 iter=\(index).\(rep) nocard"); break }
                card.tap(); taps += 1
                let opened = app.staticTexts["Not matched"].waitForExistence(timeout: 4)
                let menu = app.buttons["Delete from Device"].exists
                print("DEBUG519 iter=\(index).\(rep) opened=\(opened) library=\(card.exists) menu=\(menu)")
                if !opened {
                    failures += 1; attach(app, name: "debug519-fail-\(index)-\(rep)")
                    if menu || !card.exists { break }
                    continue
                }
                app.navigationBars.buttons.firstMatch.tap()
            }
        }
        print("DEBUG519 RESULT \(failures)/\(taps)")
        XCTAssertEqual(failures, 0)
    }

    func testConflictingRetainedMALShowsRefusalAndKeepsCurrentMatch() {
        let app = launch()
        openLocalWork(app)
        tapWhenHittable(app, app.buttons["matchLocalTitle"])
        selectCandidate(app, id: 9101)
        app.swipeUp()
        app.buttons["Use this match"].tap()
        app.buttons["localMatchSourceSkip"].tap()
        let combine = app.alerts["Combine Works?"]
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
        XCTAssertFalse(app.alerts["Combine Works?"].exists)
        XCTAssertFalse(app.staticTexts["Match confirmed."].exists)
        attach(app, name: "local-match-retained-mal-refusal")
        tapWhenHittable(app, app.buttons["Cancel"])
        XCTAssertTrue(app.staticTexts["Matched to Provider title"].waitForExistence(timeout: 10))
    }

    func testRetainedMALRefusalScrollsIntoViewAutomatically() {
        let app = launch(accessibilitySize: true)
        openLocalWork(app)
        tapWhenHittable(app, app.buttons["matchLocalTitle"])
        selectCandidate(app, id: 9101)
        app.swipeUp()
        app.buttons["Use this match"].tap()
        app.buttons["localMatchSourceSkip"].tap()
        let combine = app.alerts["Combine Works?"]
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
        XCTAssertFalse(app.alerts["Combine Works?"].exists)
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
        let warning = app.alerts["Combine Works?"]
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
        let combine = app.alerts["Combine Works?"]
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
        let matchButton = app.buttons["matchLocalTitle"]
        for _ in 0..<6 where !matchButton.isHittable { app.swipeUp() }
        try audit(app, screen: "local-match-detail")

        tapWhenHittable(app, matchButton)
        let first = app.buttons["localMatchCandidate-9101"]
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        XCTAssertEqual(first.value as? String, "Not selected")
        XCTAssertTrue(first.label.contains("MAL, Provider title, matched spelling Series, ID 9101, Ambiguous"),
                      first.label)
        attach(app, name: "local-match-sheet-accessibility-xl")
        try audit(app, screen: "local-match-sheet")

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
        app.tabBars.buttons["Home"].tap()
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
        XCTAssertGreaterThanOrEqual(link.frame.height, 44)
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
        app.tabBars.buttons["Library"].tap()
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
                       types: XCUIAccessibilityAuditType = audited) throws {
        let controlIDs = ["matchLocalTitle", "changeLocalMatch", "unmatchLocalTitle",
                          "localMatchCandidate-9101", "localMatchCandidate-9102"]
        for identifier in controlIDs {
            let control = app.buttons[identifier]
            if control.exists {
                XCTAssertFalse(control.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                               "[\(screen)] control \(identifier) needs an accessible label")
            }
        }
        try app.performAccessibilityAudit(for: types) { issue in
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

    private func tapWhenHittable(_ app: XCUIApplication, _ button: XCUIElement) {
        for _ in 0..<6 where !button.isHittable { app.swipeUp() }
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: button)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 5), .completed)
        button.tap()
    }
}
