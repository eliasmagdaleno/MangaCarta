//
//  UpdatesUITests.swift
//  EtokiUITests
//

import XCTest

/// Device-level evidence for the five update surfaces in ADR-0021. Every launch
/// uses the app's deterministic fixture; these assertions intentionally never
/// infer state from a live source request.
final class UpdatesUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    func testNoSavedWorksExplainsHowToBeginUpdates() throws {
        let app = launch(state: "empty", accessibilitySize: true)

        XCTAssertTrue(app.staticTexts["Keep your library current"].waitForExistence(timeout: 10),
                      "Home should explain the no-saved-Works update state")
        XCTAssertFalse(app.buttons["Browse Titles"].exists,
                       "Home must not offer a button that only opens Home")
        XCTAssertTrue(app.buttons["Search Titles"].exists,
                      "the empty update state should offer a direct search action")
        XCTAssertFalse(app.staticTexts["Not checked yet"].exists,
                       "an empty library must not make a freshness claim")
        attach(app, name: "01-updates-no-saved-works")
    }

    func testSavedWorkWithoutBaselineShowsNotCheckedYet() throws {
        let app = launch(state: "not-checked", accessibilitySize: true)

        XCTAssertTrue(app.staticTexts["Not checked yet"].waitForExistence(timeout: 10),
                      "a saved work without a baseline should say Not checked yet")
        XCTAssertTrue(app.buttons["updatesRefreshButton"].exists,
                      "the foreground refresh action should be available")
        attach(app, name: "02-updates-not-checked-yet")
    }

    func testForegroundRefreshCompletesWithoutUsingALiveSource() throws {
        let app = launch(state: "refresh-complete")

        let refresh = app.buttons["updatesRefreshButton"]
        XCTAssertTrue(refresh.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Not checked yet"].exists)
        refresh.tap()

        XCTAssertTrue(app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "Last checked")
        ).firstMatch.waitForExistence(timeout: 10),
                      "the fixture-backed foreground refresh should finish and expose fresh status")
        XCTAssertTrue(app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "Last checked")
        ).firstMatch.exists,
                      "the refresh control should expose its completed state to VoiceOver")
        attach(app, name: "03-updates-refresh-complete")
    }

    /// Home's "Refresh updates" control is a 44 x 44 point target, and the whole target
    /// works: a tap near its top edge, away from the drawn glyph, still refreshes.
    func testHomeRefreshUpdatesHasFullHitArea() throws {
        let app = launch(state: "refresh-complete")
        let refresh = app.buttons["updatesRefreshButton"]
        XCTAssertTrue(refresh.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Not checked yet"].exists, "positive control: not refreshed yet")
        XCTAssertGreaterThanOrEqual(refresh.frame.width, 44, "Refresh updates is \(refresh.frame)")
        XCTAssertGreaterThanOrEqual(refresh.frame.height, 44, "Refresh updates is \(refresh.frame)")

        refresh.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)).tap()

        XCTAssertTrue(app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "Last checked")
        ).firstMatch.waitForExistence(timeout: 10),
                      "a tap at the top edge of the 44-point target refreshes")
        attach(app, name: "03b-home-refresh-hit-area")
    }

    /// Home's "Try Home Again" is a 44-point-tall target across its row, and a tap near its
    /// top edge, above the text, retries. The fixture fails Home's first feed load only.
    func testHomeTryAgainHasFullHitArea() throws {
        let app = launch(state: "refresh-complete", extraArguments: ["-uitest-home-feed-fails-once"])
        let retry = app.buttons["Try Home Again"]
        XCTAssertTrue(retry.waitForExistence(timeout: 10), "the fixture's first Home load fails")
        XCTAssertGreaterThanOrEqual(retry.frame.width, 44, "Try Home Again is \(retry.frame)")
        XCTAssertGreaterThanOrEqual(retry.frame.height, 44, "Try Home Again is \(retry.frame)")

        retry.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)).tap()

        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: retry)
        waitForExpectations(timeout: 10)
        attach(app, name: "03c-home-try-again-hit-area")
    }

    /// Home's Continue reading card opens the reader at the saved page. Finishing the chapter
    /// takes the card off Home, and must not take the open reader with it.
    func testContinueReadingOpensTheSavedPageAndSurvivesFinishing() throws {
        // Signed out: finishing a chapter must never reach a MyAnimeList account.
        let app = launch(state: "continue-reading", extraArguments: ["-uitest-mal-signed-out"])
        let resume = app.buttons["continueReadingButton"]
        XCTAssertTrue(resume.waitForExistence(timeout: 10))
        XCTAssertEqual(resume.label, "Continue")
        XCTAssertTrue(app.descendants(matching: .any)[
            "Continue reading, Half Read Fixture, Chapter 1, page 2 of 3"].exists)
        attach(app, name: "21-home-continue-reading")

        resume.tap()
        let close = app.buttons["readerCloseButton"]
        XCTAssertTrue(close.waitForExistence(timeout: 10), "Continue opens the reader")
        XCTAssertTrue(app.descendants(matching: .any)["Page 2 of 3"].waitForExistence(timeout: 10),
                      "at the saved page")

        app.swipeRight()   // the default mode reads right to left
        XCTAssertTrue(app.descendants(matching: .any)["Page 3 of 3"].waitForExistence(timeout: 10))
        sleep(2)   // time to close by mistake
        XCTAssertTrue(app.descendants(matching: .any)["Page 3 of 3"].exists, "the reader is still open")
        attach(app, name: "22-reader-after-finishing")

        close.tap()
        XCTAssertTrue(app.navigationBars["Home"].waitForExistence(timeout: 10))
        XCTAssertFalse(resume.exists, "positive control: the chapter counted as finished")
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["Popular"].waitForExistence(timeout: 5), "the Source's section loads")
        attach(app, name: "24-home-source-sections")
    }

    /// The card at the largest text size: its button is reachable and nothing runs off the side.
    func testContinueReadingFitsAtTheLargestTextSize() throws {
        let app = launch(state: "continue-reading", accessibilitySize: true)
        let resume = app.buttons["continueReadingButton"]
        for _ in 0..<4 where !(resume.exists && resume.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(resume.isHittable)
        XCTAssertGreaterThanOrEqual(resume.frame.height, 44)
        XCTAssertLessThanOrEqual(resume.frame.maxX, app.windows.firstMatch.frame.maxX)
        attach(app, name: "23-home-continue-reading-large-text")
    }

    /// Home's For you carousel: it opens on the best pick with covers on both sides, a swipe or a
    /// tap on a side cover changes the title, a tap on the center opens it, and "Not interested"
    /// brings in a neighbor.
    func testForYouCarouselBrowsesOpensAndDismisses() throws {
        let app = launch(state: "continue-reading", extraArguments: ["-uitest-recommendations"])
        let carousel = app.descendants(matching: .any)["recommendationCarousel"].firstMatch
        XCTAssertTrue(carousel.waitForExistence(timeout: 10))
        bringOnScreen(carousel, in: app)
        XCTAssertLessThanOrEqual(carousel.frame.width, app.windows.firstMatch.frame.width)
        XCTAssertEqual(carousel.label, "Best Pick")
        XCTAssertEqual(carousel.value as? String, "Because you read Umbrella, 4 of 7")
        attach(app, name: "25-home-for-you")

        carousel.swipeLeft(velocity: .slow)
        XCTAssertTrue(waitForChange(of: carousel, from: "Best Pick"), "a swipe changes the title")
        carousel.waitUntilStill()   // a tap while the covers are still moving only stops them
        attach(app, name: "26-home-for-you-swiped")

        // The strip a neighbor shows beside the center cover.
        let beforeTap = carousel.label
        carousel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
            .withOffset(CGVector(dx: -105, dy: 0)).tap()
        XCTAssertTrue(waitForChange(of: carousel, from: beforeTap), "a side cover comes to the center")
        sleep(1)   // time to open by mistake
        XCTAssertTrue(carousel.exists, "and is not opened")
        attach(app, name: "27-home-for-you-side-tapped")

        let center = carousel.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
        let dismissed = carousel.label
        center.press(forDuration: 1.2)
        let notInterested = app.buttons["Not interested"]
        XCTAssertTrue(notInterested.waitForExistence(timeout: 5))
        attach(app, name: "28-home-for-you-menu")
        notInterested.tap()
        XCTAssertTrue(waitForChange(of: carousel, from: dismissed), "a neighbor takes its place")
        XCTAssertTrue((carousel.value as? String)?.hasSuffix("of 6") == true)
        attach(app, name: "29-home-for-you-dismissed")

        let opened = carousel.label
        center.tap()
        XCTAssertTrue(app.staticTexts[opened].waitForExistence(timeout: 10))
        XCTAssertTrue(carousel.waitForNonExistence(timeout: 5), "the center cover opens its title")
    }

    /// Accessibility text sizes list the titles in full instead of the carousel.
    func testForYouIsAListAtTheLargestTextSize() throws {
        let app = launch(state: "continue-reading", accessibilitySize: true,
                         extraArguments: ["-uitest-recommendations"])
        let row = app.buttons.matching(identifier: "recommendationRow").firstMatch
        for _ in 0..<8 where !(row.exists && row.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(row.isHittable)
        XCTAssertEqual(row.label, "Best Pick, Because you read Umbrella")
        XCTAssertLessThanOrEqual(row.frame.maxX, app.windows.firstMatch.frame.maxX)
        XCTAssertFalse(app.descendants(matching: .any)["recommendationCarousel"].exists)
        attach(app, name: "30-home-for-you-large-text")
        row.tap()
        XCTAssertTrue(app.staticTexts["Best Pick"].waitForExistence(timeout: 10))
        XCTAssertTrue(row.waitForNonExistence(timeout: 5))
    }

    private func bringOnScreen(_ element: XCUIElement, in app: XCUIApplication) {
        // The tab bar floats over the page's bottom edge.
        let limit = app.windows.firstMatch.frame.maxY - 100
        for _ in 0..<5 where element.frame.maxY > limit { app.swipeUp(velocity: .slow) }
        XCTAssertLessThanOrEqual(element.frame.maxY, limit)
    }

    private func waitForChange(of element: XCUIElement, from label: String) -> Bool {
        let predicate = NSPredicate(format: "exists == true AND label != %@", label)
        return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)],
                              timeout: 5) == .completed
    }

    func testSettingsKeepsTheNotificationSwitchReachableAtAccessibilitySize() throws {
        let app = launch(state: "not-checked", accessibilitySize: true)

        app.openSettings()
        app.reveal(app.switches["Notify about new chapters"])
        XCTAssertFalse(app.buttons["Open System Settings"].exists,
                       "the fixture must not inherit this simulator's authorization state")
        attach(app, name: "05-updates-settings-notifications-large-text")
    }

    /// Notification-actions AC 7: Mute from the Home row, Unmute from the Library card, and
    /// the row says which state it is in. Whether the next release then notifies (and old
    /// ones are not replayed) is `UpdateNotifierTests.unmuteSchedulesNextEventWithoutReplay`.
    func testUnmuteRestoresFutureNotifications() throws {
        let app = launch(state: "updates-filter")
        let row = updateRow(in: app, title: "Fixture Update Title")
        XCTAssertTrue(row.waitForExistence(timeout: 10), "positive control: the fixture's row exists")
        XCTAssertFalse(row.label.contains("Muted"))

        row.press(forDuration: 1.0)
        let mute = app.buttons["Mute notifications"]
        XCTAssertTrue(mute.waitForExistence(timeout: 5))
        mute.tap()
        XCTAssertTrue(waitForLabel(of: row, toContain: "Muted"), "the row must say it is muted")
        attach(app, name: "06-updates-row-muted")

        app.openTab("Library")
        let card = app.buttons.matching(identifier: "libraryCoverCard").firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        XCTAssertEqual(card.value as? String, "Muted", "the card exposes the muted state")
        card.press(forDuration: 1.0)
        let unmute = app.buttons["Unmute notifications"]
        XCTAssertTrue(unmute.waitForExistence(timeout: 5))
        unmute.tap()
        XCTAssertTrue(waitForValue(of: card, toBe: ""), "the card no longer reads as muted")

        app.openTab("Home")
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(waitForLabel(of: row, toLack: "Muted"), "unmuting from Library reaches Home")
        attach(app, name: "07-updates-row-unmuted")
    }

    /// Notification-actions AC 9 (Amendment 1 item 6): a real delivered notification's
    /// "Mark Read", chosen from SpringBoard while the app is in the background, marks the
    /// captured chapter (2) and leaves the later discovery (3) new, without bringing the app
    /// forward. The fixture schedules the request through `UpdateNotifier.schedule`, so the
    /// category and payload are production's.
    func testDeliveredNotificationMarkReadAction() throws {
        let app = launch(state: "notification-actions")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons["Allow"]
        if allow.waitForExistence(timeout: 4) { allow.tap() }

        let row = updateRow(in: app, title: "Notification Action Title")
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(row.label.contains("3 unread chapters"), "precondition: \(row.label)")
        XCTAssertTrue(row.label.contains("2 new chapters"), "precondition: \(row.label)")

        XCUIDevice.shared.press(.home)
        let banner = springboard.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "new chapter of Notification Action Title")
        ).firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 30), "the scheduled notification is delivered")
        if UIDevice.current.userInterfaceIdiom == .pad {
            // An iPad's banner opens when pulled down, and ignores a long press.
            let middle = banner.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            middle.press(forDuration: 0.1, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: 250)))
        } else {
            banner.press(forDuration: 1.5)
        }
        let markRead = springboard.buttons["Mark Read"]
        XCTAssertTrue(markRead.waitForExistence(timeout: 5), "the expanded banner offers Mark Read")
        XCTAssertTrue(springboard.buttons["Mute"].exists, "and Mute")
        attachScreen(springboard, name: "08-notification-actions-expanded")
        markRead.tap()

        // A background action: the app must not be brought to the foreground. Judged by the
        // screen, not `app.state`: once the system wakes the app in the background to run the
        // action, XCUITest reports it `runningForeground` while the home screen is showing.
        sleep(4)
        attachScreen(springboard, name: "09a-after-mark-read")
        // An iPad can show the icon twice: on its page and in the Dock.
        let icons = springboard.icons.matching(identifier: "Etoki").allElementsBoundByIndex
        XCTAssertTrue(icons.contains { $0.isHittable },
                      "the home screen is still in front: Mark Read is a background action")

        app.activate()
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(waitForLabel(of: row, toContain: "2 unread chapters"),
                      "chapter 2 is read: \(row.label)")
        XCTAssertTrue(row.label.contains("1 new chapter"), "chapter 3 is still new: \(row.label)")
        attach(app, name: "10-notification-action-marked-read")
    }

    // MARK: - Updates screen (spec 2026-11-09)
    //
    // Every test reaches the screen through a real entry point: Home's "See all", Library's
    // Updates chip, or a delivered notification.

    /// AC 7: Home's "See all" opens Updates, with day sections, Work groups and chapter rows,
    /// a chapter that reaches the reader, and a discovery with no chapter behind it.
    func testUpdatesDestinationShowsDayWorkAndChapterRows() throws {
        let app = launch(state: "updates-home-link")
        let viewAll = app.buttons["homeViewAllUpdates"]
        for _ in 0..<6 where !(viewAll.exists && viewAll.isHittable) { app.swipeUp() }
        XCTAssertTrue(viewAll.waitForExistence(timeout: 10), "six updated Works are past Home's limit")
        XCTAssertEqual(viewAll.label, "See all 6 updates")
        viewAll.tap()

        XCTAssertTrue(app.navigationBars["Updates"].waitForExistence(timeout: 10))
        XCTAssertTrue(heading(in: app, "Today").exists, "the answering Work was discovered today")
        XCTAssertTrue(heading(in: app, "Yesterday").exists, "the failing Work was discovered yesterday")
        XCTAssertTrue(workHeader(in: app, title: "Fixture Update Title").exists)
        XCTAssertTrue(app.staticTexts["8 new chapters"].exists,
                      "the header counts new chapters (3 + 1 + 4 extras × 1), not unread")

        let chapter3 = chapterLink(in: app, containing: "Fixture Chapter 3")
        XCTAssertTrue(chapter3.waitForExistence(timeout: 10), "chapter metadata loads for an expanded Work")
        XCTAssertTrue(chapterLink(in: app, containing: "Fixture Chapter 2").exists)
        XCTAssertFalse(chapterLink(in: app, containing: "Fixture Chapter 1").exists,
                       "a chapter that was not newly discovered is not listed")
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "updatesChapterUnresolved")
            .matching(NSPredicate(format: "label CONTAINS %@", "Chapter 4")).firstMatch.exists,
                      "a discovery the Source no longer lists stays visible")
        XCTAssertTrue(app.buttons["updatesViewChapterList"].firstMatch.exists,
                      "and offers the chapter list instead")
        attach(app, name: "11-updates-screen")

        chapter3.tap()
        XCTAssertTrue(app.buttons["readerCloseButton"].waitForExistence(timeout: 10),
                      "a chapter row opens the reader")
    }

    /// AC 8: Library's Updates chip opens the same screen. It is not a filter any more, so the
    /// cover grid is never what it leaves on screen.
    func testLibraryUpdatesEntryOpensDedicatedDestination() throws {
        let app = launch(state: "updates-screen")
        app.openTab("Library")
        let entry = app.buttons["libraryUpdatesEntry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
        XCTAssertEqual(entry.label, "Updates, 2 titles", "the chip counts Works with new chapters")
        XCTAssertTrue(app.buttons.matching(identifier: "libraryCoverCard").firstMatch.exists,
                      "positive control: Library's grid is showing before the tap")
        // Rounded: subtracting screen positions can leave 43.99999999999997.
        XCTAssertGreaterThanOrEqual(entry.frame.height.rounded(), 44, "the chip is a 44-point target")

        // Near the top edge, outside the drawn capsule: the 44 points must be tappable, not
        // only laid out.
        entry.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)).tap()

        XCTAssertTrue(app.navigationBars["Updates"].waitForExistence(timeout: 10))
        XCTAssertTrue(workHeader(in: app, title: "Fixture Update Title").exists)
        XCTAssertTrue(workHeader(in: app, title: "Second Fixture Title").exists)
        XCTAssertFalse(app.buttons.matching(identifier: "libraryCoverCard").firstMatch.exists,
                       "Updates replaces the grid; it does not filter it")
        attach(app, name: "16-updates-from-library")
    }

    /// AC 10: tapping a delivered notification selects Library, pushes Updates and focuses the
    /// notified Work: scrolled to, outlined, and labelled. It opens no chapter and no detail
    /// page (ADR-0021; owner decision 2). The notification is production's, scheduled by
    /// `UpdateNotifier.schedule` when the app goes to the background.
    func testNotificationTapRoutesToFocusedUpdatesWork() throws {
        let app = launch(state: "notification-tap")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.alerts.buttons["Allow"]
        if allow.waitForExistence(timeout: 4) { allow.tap() }
        XCTAssertTrue(app.tabButton("Home").waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabButton("Home").isSelected, "precondition: the app opens on Home")

        XCUIDevice.shared.press(.home)
        let banner = springboard.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@", "new chapter of Extra Fixture Title 4")
        ).firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 30), "the scheduled notification is delivered")
        banner.tap()

        XCTAssertTrue(app.navigationBars["Updates"].waitForExistence(timeout: 15),
                      "a notification tap lands on Updates")
        XCTAssertTrue(app.tabButton("Library").isSelected, "from the Library tab")
        let focused = workHeader(in: app, title: "Extra Fixture Title 4")
        XCTAssertTrue(focused.waitForExistence(timeout: 5))
        XCTAssertEqual(focused.value as? String, "From your notification",
                       "the focus is spoken, not only outlined")
        XCTAssertTrue(focused.isHittable, "the notified Work, last in the inbox, is scrolled into view")
        XCTAssertTrue(app.staticTexts["From your notification"].exists, "and labelled on screen")
        XCTAssertEqual(app.buttons.matching(identifier: "updatesWorkHeader")
            .matching(NSPredicate(format: "value == %@", "From your notification")).count, 1,
                       "only the notified Work is focused")
        XCTAssertFalse(app.buttons["readerCloseButton"].exists, "no chapter is opened")
        assertRestsBelowNavigationBar(focused, in: app, name: "17-updates-notification-focus")
        // The last Work in the list: its rows must clear the tab bar too, not only its title.
        let rows = app.buttons.matching(identifier: "updatesChapterLink")
        let lastRow = rows.element(boundBy: rows.count - 1).frame
        XCTAssertGreaterThan(lastRow.minY, focused.frame.maxY, "the last row belongs to the focused Work")
        XCTAssertLessThanOrEqual(lastRow.maxY, contentBottom(of: app))
    }

    /// The same focus on a cold start: the link is routed at launch, so Updates is pushed and
    /// scrolled before anything has settled.
    func testColdStartLinkFocusesWorkBelowNavigationBar() throws {
        let app = launch(state: "widget-link", extraArguments: ["-uitest-widget-destination", "updates"])
        let focused = workHeader(in: app, title: "Fixture Update Title")
        XCTAssertTrue(focused.waitForExistence(timeout: 15))
        XCTAssertEqual(focused.value as? String, "From your widget")
        assertRestsBelowNavigationBar(focused, in: app, name: "19-updates-cold-start-focus")
    }

    /// The focus is for opening the screen. Coming back from a title's page keeps the place the
    /// reader scrolled to, rather than returning to the focused Work.
    func testReturningFromDetailKeepsScrollPosition() throws {
        let app = launch(state: "widget-link", extraArguments: ["-uitest-widget-destination", "updates"])
        let focused = workHeader(in: app, title: "Fixture Update Title")
        XCTAssertTrue(focused.waitForExistence(timeout: 15))
        app.waitUntilStill()
        let opened = workHeader(in: app, title: "Extra Fixture Title 3")
        for _ in 0..<4 where !(opened.exists && opened.isHittable) { app.swipeUp() }
        app.waitUntilStill()
        XCTAssertTrue(opened.isHittable)
        // Opening a title marks it seen, so it leaves the list: its neighbour above is measured.
        let neighbour = workHeader(in: app, title: "Extra Fixture Title 2")
        XCTAssertTrue(neighbour.isHittable)
        let before = neighbour.frame
        let card = opened.frame.minY - before.minY
        XCTAssertGreaterThan(card, 0, "precondition: the opened title is the next card down")
        attach(app, name: "20a-updates-before-detail")

        opened.tap()
        XCTAssertTrue(app.staticTexts["Chapters"].waitForExistence(timeout: 10), "the title's page opens")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Updates"].waitForExistence(timeout: 10))
        app.waitUntilStill()
        attach(app, name: "20b-updates-after-detail")

        XCTAssertTrue(neighbour.exists && neighbour.isHittable, "still at the place the reader left")
        // The list is one card shorter, so near its end it may settle by up to a card's height.
        XCTAssertEqual(neighbour.frame.minY, before.minY, accuracy: card + 4)
    }

    /// Notification-actions Amendment 1 item 4: the Work row's trailing menu mutes and unmutes,
    /// through the same store the Library card reads.
    func testWorkMenuMutesAndUnmutes() throws {
        let app = launchUpdatesScreen(state: "updates-screen")
        let header = workHeader(in: app, title: "Second Fixture Title")
        XCTAssertTrue(header.waitForExistence(timeout: 10))
        XCTAssertFalse(header.label.contains("Muted"), "precondition: \(header.label)")

        let menu = app.buttons["Actions for Second Fixture Title"]
        menu.tap()
        let mute = app.buttons["Mute notifications"]
        XCTAssertTrue(mute.waitForExistence(timeout: 5), "the menu offers Mute beside Mark seen")
        XCTAssertTrue(app.buttons["Mark seen"].exists)
        mute.tap()
        XCTAssertTrue(waitForLabel(of: header, toContain: "Muted"), "the row says it is muted")
        XCTAssertTrue(header.exists, "muting is not marking seen: the Work stays listed")
        attach(app, name: "18-updates-work-muted")

        menu.tap()
        let unmute = app.buttons["Unmute notifications"]
        XCTAssertTrue(unmute.waitForExistence(timeout: 5), "a muted Work offers Unmute")
        unmute.tap()
        XCTAssertTrue(waitForLabel(of: header, toLack: "Muted"), "the row is unmuted again")
    }

    /// AC 9: Mark all seen empties the inbox and leaves every chapter unread.
    func testMarkAllSeenAnnouncesAndPreservesUnread() throws {
        let app = launchUpdatesScreen(state: "updates-screen")
        let markAll = app.buttons["updatesMarkAllSeenButton"]
        XCTAssertTrue(markAll.waitForExistence(timeout: 10))
        XCTAssertTrue(markAll.isEnabled)
        let chapter2 = chapterLink(in: app, containing: "Fixture Chapter 2")
        XCTAssertTrue(chapter2.waitForExistence(timeout: 10))
        XCTAssertTrue(chapter2.label.contains("Unread"), "precondition: \(chapter2.label)")
        XCTAssertTrue(chapter2.label.localizedCaseInsensitiveContains("new"), "new is spoken, not only stamped: \(chapter2.label)")

        markAll.tap()

        XCTAssertTrue(app.descendants(matching: .any)["updatesUpToDate"].waitForExistence(timeout: 5))
        XCTAssertFalse(workHeader(in: app, title: "Fixture Update Title").exists)
        XCTAssertTrue(markAll.exists, "the control stays where focus was")
        XCTAssertFalse(markAll.isEnabled, "and has nothing left to do")
        attach(app, name: "12-updates-all-seen")

        // Seen is not read: the same chapter is still unread on the detail page.
        app.openTab("Library")
        let card = app.buttons.matching(identifier: "libraryCoverCard")
            .matching(NSPredicate(format: "label CONTAINS %@", "Fixture Update Title")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.tap()
        let detailRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Fixture Chapter 2")).firstMatch
        for _ in 0..<4 where !detailRow.exists { app.swipeUp() }
        XCTAssertTrue(detailRow.waitForExistence(timeout: 10))
        XCTAssertTrue(detailRow.label.contains("Unread"), "seen is not read: \(detailRow.label)")
    }

    /// The per-Work "Mark seen" in the Work row's trailing menu clears that Work alone.
    func testPerWorkMarkSeenFromTrailingMenu() throws {
        let app = launchUpdatesScreen(state: "updates-screen")
        let menu = app.buttons["Actions for Second Fixture Title"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))

        menu.tap()
        let markSeen = app.buttons["Mark seen"]
        XCTAssertTrue(markSeen.waitForExistence(timeout: 5))
        markSeen.tap()

        XCTAssertTrue(waitForAbsence(of: workHeader(in: app, title: "Second Fixture Title")))
        XCTAssertFalse(heading(in: app, "Yesterday").exists, "its day section goes with it")
        XCTAssertTrue(workHeader(in: app, title: "Fixture Update Title").exists, "the other Work stays")
        XCTAssertTrue(app.staticTexts["3 new chapters"].exists)
    }

    /// AC 12: the up-to-date state, a load failure that keeps its rows, and a refresh failure
    /// that names its Source without erasing known rows. The no-saved-Works state is not
    /// launched here: with nothing saved, neither Home's link nor Library's chip is shown, so
    /// a reader only meets it by unsaving everything while Updates is open.
    func testUpdatesEmptyStateAndRefreshFailure() throws {
        var app = launchUpdatesScreen(state: "refresh-complete")
        let checkNow = app.buttons["updatesCheckNow"]
        XCTAssertTrue(checkNow.waitForExistence(timeout: 10), "nothing was checked yet, so the page offers a check")
        XCTAssertFalse(app.staticTexts["You’re up to date"].exists, "and does not claim to be up to date")
        attach(app, name: "12-updates-not-checked")
        checkNow.tap()
        XCTAssertTrue(app.descendants(matching: .any)["updatesUpToDate"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["You’re up to date"].exists)
        XCTAssertTrue(app.buttons["updatesScreenRefreshButton"].exists, "refresh stays available")
        XCTAssertFalse(app.buttons["updatesMarkAllSeenButton"].isEnabled)
        attach(app, name: "13-updates-up-to-date")
        app.terminate()

        app = launchUpdatesScreen(state: "updates-screen")
        let failing = workHeader(in: app, title: "Second Fixture Title")
        XCTAssertTrue(failing.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["updatesChaptersRetry"].waitForExistence(timeout: 10),
                      "a Source that fails to list chapters offers Try Again")
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "updatesChapterUnresolved")
            .matching(NSPredicate(format: "label CONTAINS %@", "Chapter 2")).firstMatch.exists,
                      "and keeps the discovered chapter's row")

        app.buttons["updatesScreenRefreshButton"].tap()
        let notice = app.descendants(matching: .any)["updatesRecoveryNotice"]
        XCTAssertTrue(notice.waitForExistence(timeout: 15), "a failed check is named after refresh")
        XCTAssertTrue(notice.label.contains("Failing Fixture"), notice.label)
        XCTAssertTrue(failing.exists, "failed data is unknown, not a vanished chapter")
        XCTAssertTrue(workHeader(in: app, title: "Fixture Update Title").exists)
        attach(app, name: "14-updates-refresh-failure")
    }

    /// AC 11's reachability half: at the largest accessibility size the controls and a
    /// chapter link are still there and hittable.
    func testUpdatesAccessibilityAtLargeText() throws {
        let app = launchUpdatesScreen(state: "updates-screen", accessibilitySize: true)
        XCTAssertTrue(app.buttons["updatesMarkAllSeenButton"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["updatesMarkAllSeenButton"].isHittable)
        XCTAssertTrue(app.buttons["updatesScreenRefreshButton"].isHittable)
        XCTAssertTrue(heading(in: app, "Today").exists)

        // No horizontal clipping: the controls and the Work header fit the window's width.
        let width = app.windows.firstMatch.frame.maxX
        for element in [app.buttons["updatesMarkAllSeenButton"], app.buttons["updatesScreenRefreshButton"],
                        workHeader(in: app, title: "Fixture Update Title")] {
            XCTAssertLessThanOrEqual(element.frame.maxX, width, "\(element.identifier) fits the width")
            XCTAssertGreaterThanOrEqual(element.frame.minX, 0, "\(element.identifier) fits the width")
        }

        let chapter = chapterLink(in: app, containing: "Fixture Chapter 3")
        for _ in 0..<6 where !(chapter.exists && chapter.isHittable) { app.swipeUp() }
        XCTAssertTrue(chapter.isHittable, "a chapter link is reachable at accessibility sizes")
        XCTAssertLessThanOrEqual(chapter.frame.maxX, width, "the chapter link fits the width")
        attach(app, name: "15-updates-large-text")
    }

    /// Opens Updates the way a reader does from Library: the Updates chip.
    private func launchUpdatesScreen(state: String, accessibilitySize: Bool = false) -> XCUIApplication {
        let app = launch(state: state, accessibilitySize: accessibilitySize)
        app.openTab("Library")
        let entry = app.buttons["libraryUpdatesEntry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "Library shows its Updates entry")
        entry.tap()
        XCTAssertTrue(app.navigationBars["Updates"].waitForExistence(timeout: 10))
        return app
    }

    /// Judged once the push, the scroll and the chapter loads have settled: the header carries
    /// the focus label and the title, and neither may sit under the bar.
    private func assertRestsBelowNavigationBar(_ header: XCUIElement, in app: XCUIApplication, name: String) {
        app.waitUntilStill()
        attach(app, name: name)
        let bar = app.navigationBars["Updates"].frame
        XCTAssertGreaterThanOrEqual(header.frame.minY, bar.maxY,
                                    "the focused header \(header.frame) is clear of the bar \(bar)")
        XCTAssertLessThan(header.frame.maxY, contentBottom(of: app), "and above the tab bar")
    }

    /// The tab bar's top edge, or the window's bottom on an iPad, whose tabs are at the top.
    private func contentBottom(of app: XCUIApplication) -> CGFloat {
        UIDevice.current.userInterfaceIdiom == .pad
            ? app.windows.firstMatch.frame.maxY : app.tabBars.firstMatch.frame.minY
    }

    private func heading(in app: XCUIApplication, _ title: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "updatesDayHeading")
            .matching(NSPredicate(format: "label == %@", title)).firstMatch
    }

    private func workHeader(in app: XCUIApplication, title: String) -> XCUIElement {
        app.buttons.matching(identifier: "updatesWorkHeader")
            .matching(NSPredicate(format: "label BEGINSWITH %@", title + ",")).firstMatch
    }

    private func chapterLink(in app: XCUIApplication, containing text: String) -> XCUIElement {
        app.buttons.matching(identifier: "updatesChapterLink")
            .matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func waitForAbsence(of element: XCUIElement) -> Bool {
        let predicate = NSPredicate(format: "exists == false")
        return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)],
                              timeout: 5) == .completed
    }

    private func updateRow(in app: XCUIApplication, title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title + ",")).firstMatch
    }

    private func waitForLabel(of element: XCUIElement, toContain text: String) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)],
                              timeout: 5) == .completed
    }

    private func waitForLabel(of element: XCUIElement, toLack text: String) -> Bool {
        let predicate = NSPredicate(format: "NOT (label CONTAINS %@)", text)
        return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)],
                              timeout: 5) == .completed
    }

    private func waitForValue(of element: XCUIElement, toBe value: String) -> Bool {
        let predicate = NSPredicate(format: "value == %@", value)
        return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)],
                              timeout: 5) == .completed
    }

    private func attachScreen(_ springboard: XCUIApplication, name: String) {
        let shot = XCTAttachment(screenshot: springboard.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func launch(state: String, accessibilitySize: Bool = false,
                        extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-updates-state", state] + extraArguments
        if accessibilitySize {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName",
                                    "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
        return app
    }

    private func attach(_ app: XCUIApplication, name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
