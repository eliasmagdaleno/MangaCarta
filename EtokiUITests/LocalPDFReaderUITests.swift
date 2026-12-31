import UIKit
import XCTest

final class LocalPDFReaderUITests: XCTestCase {
    private var storageID = ""

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        storageID = UUID().uuidString
    }

    func testPagedZoomKeepsThePageAndTurns() throws {
        let app = launchReader()
        let pageOne = pageElement(1, in: app)
        XCTAssertTrue(pageOne.waitForExistence(timeout: 15))
        selectMode("Left to Right", in: app)
        XCTAssertEqual(pageOne.label, "Page 1 of 6")
        let indicator = app.staticTexts["readerPageIndicator"]
        XCTAssertTrue(indicator.waitForExistence(timeout: 10))
        XCTAssertTrue(waitForLabel(indicator, "Page 1 of 6", timeout: 10))
        attach(app, name: "pdf-paged-page-one")

        // A zoomed page's accessibility frame is clipped to the screen, so zoom is read from pixels.
        let fittedInk = try inkHeight(in: app)
        XCTAssertGreaterThan(fittedInk, 0)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleTap()
        XCTAssertTrue(try waitForInkHeight(in: app, timeout: 8) { $0 > fittedInk * 2 },
                      "a double tap should zoom the page")
        XCTAssertEqual(pageOne.label, "Page 1 of 6")
        XCTAssertTrue(indicator.waitForExistence(timeout: 5))
        attach(app, name: "pdf-paged-zoomed-page-one")

        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleTap()
        XCTAssertTrue(try waitForInkHeight(in: app, timeout: 8) { abs($0 - fittedInk) <= fittedInk / 10 },
                      "a second double tap should fit the page again")
        app.swipeLeft()
        let pageTwo = pageElement(2, in: app)
        XCTAssertTrue(pageTwo.waitForExistence(timeout: 10))
        XCTAssertTrue(waitForLabel(indicator, "Page 2 of 6", timeout: 10))
        attach(app, name: "pdf-paged-page-two")
    }

    func testScreenRotationHoldsOnlyWhileReading() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "iPad windows are not locked")
        let app = launchReader(extraArguments: ["-reader.rotation", "sideways"])
        XCTAssertTrue(pageElement(1, in: app).waitForExistence(timeout: 15))
        XCTAssertTrue(waitForShape(of: app) { $0.width > $0.height }, "an upright phone still shows the reader sideways")
        attach(app, name: "reader-sideways")

        app.buttons["readerModeMenu"].tap()
        XCTAssertTrue(app.buttons["Screen rotation"].firstMatch.waitForExistence(timeout: 5)
                      || app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Screen rotation'"))
                          .firstMatch.exists)
        attach(app, name: "reader-rotation-menu")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.8)).tap()

        app.buttons["Close reader"].firstMatch.tap()
        XCTAssertTrue(waitForShape(of: app) { $0.height > $0.width }, "leaving the reader turns the app back")
        attach(app, name: "after-reader-sideways")
    }

    private func waitForShape(of app: XCUIApplication, _ matches: (CGSize) -> Bool) -> Bool {
        let end = Date().addingTimeInterval(10)
        while Date() < end {
            if matches(app.windows.firstMatch.frame.size) { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return false
    }

    func testSideTapsAndTheSliderTurnPages() throws {
        let app = launchReader(extraArguments: ["-reader.tapSidesToTurn", "YES", "-reader.background", "black"])
        selectMode("Right to Left", in: app)
        let indicator = app.staticTexts["readerPageIndicator"]
        XCTAssertTrue(waitForLabel(indicator, "Page 1 of 6", timeout: 15))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5)).tap()
        XCTAssertTrue(waitForLabel(indicator, "Page 2 of 6", timeout: 10), "the left side goes forward right-to-left")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        XCTAssertTrue(waitForLabel(indicator, "Page 1 of 6", timeout: 10))
        attach(app, name: "reader-controls-black")

        // A hardware keyboard drives the same page turns, through buttons that must stay invisible.
        app.typeKey(.leftArrow, modifierFlags: [])
        XCTAssertTrue(waitForLabel(indicator, "Page 2 of 6", timeout: 10), "left arrow goes forward right-to-left")
        app.typeKey(.rightArrow, modifierFlags: [])
        XCTAssertTrue(waitForLabel(indicator, "Page 1 of 6", timeout: 10))
        let unnamed = app.buttons.matching(NSPredicate(format: "label == ''")).allElementsBoundByIndex
        XCTAssertTrue(unnamed.allSatisfy { $0.frame.width > 0 }, "the keyboard buttons are exposed")

        // Right-to-left mirrors the slider, so its left end is the last page.
        let slider = app.sliders["readerPageSlider"]
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        slider.coordinate(withNormalizedOffset: CGVector(dx: 0.88, dy: 0.5))
            .press(forDuration: 0.2, thenDragTo: slider.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5)))
        XCTAssertTrue(waitForLabel(indicator, "Page 6 of 6", timeout: 10), indicator.label)

        app.buttons["readerChapterListButton"].tap()
        XCTAssertTrue(app.navigationBars["Chapters"].waitForExistence(timeout: 5))
        attach(app, name: "reader-chapter-list")
    }

    func testTwoPagesStandSideBySideInLandscapeAndAlonePortrait() throws {
        let app = launchReader(extraArguments: ["-reader.tapSidesToTurn", "YES", "-reader.twoPages", "YES"])
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        selectMode("Right to Left", in: app)
        let indicator = app.staticTexts["readerPageIndicator"]
        XCTAssertTrue(waitForLabel(indicator, "Page 1 of 6", timeout: 15))
        XCTAssertTrue(turn(app, .landscapeLeft))
        XCTAssertTrue(waitForLabel(indicator, "Page 1 of 6", timeout: 10), "the first page is a cover")
        XCTAssertFalse(app.buttons["Library"].firstMatch.isHittable, "the iPad sidebar stays away from the page")
        attach(app, name: "two-pages-cover")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5)).tap()
        XCTAssertTrue(waitForLabel(indicator, "Pages 2 and 3 of 6", timeout: 10), indicator.label)
        attach(app, name: "two-pages-rtl")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.5)).tap()
        XCTAssertTrue(waitForLabel(indicator, "Pages 4 and 5 of 6", timeout: 10), indicator.label)
        app.typeKey(.rightArrow, modifierFlags: [])
        XCTAssertTrue(waitForLabel(indicator, "Pages 2 and 3 of 6", timeout: 10), indicator.label)
        XCTAssertTrue(turn(app, .portrait))
        XCTAssertTrue(waitForLabel(indicator, "Page 2 of 6", timeout: 10), "turning the device keeps the page")
        attach(app, name: "two-pages-portrait")
    }

    /// A turn sent while a menu is still closing is ignored, so it is sent again until it takes.
    private func turn(_ app: XCUIApplication, _ orientation: UIDeviceOrientation) -> Bool {
        for _ in 0..<4 {
            XCUIDevice.shared.orientation = .faceUp
            XCUIDevice.shared.orientation = orientation
            let deadline = Date().addingTimeInterval(4)
            while Date() < deadline {
                let screen = app.windows.firstMatch.frame
                if (screen.width > screen.height) == orientation.isLandscape { return true }
                RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            }
        }
        return false
    }

    func testWebtoonRowsLabelRestoreAndEnd() throws {
        let app = launchReader()
        selectMode("Webtoon (Vertical)", in: app)
        let pageOne = pageElement(1, in: app)
        XCTAssertTrue(pageOne.waitForExistence(timeout: 15))
        XCTAssertTrue(waitForFrameIntersection(pageOne, app: app, timeout: 10))
        let aspect = pageOne.frame.height / pageOne.frame.width
        XCTAssertEqual(aspect, 1.5, accuracy: 1.5 * 0.03)
        attach(app, name: "pdf-webtoon-page-one-aspect")

        let close = app.buttons["readerCloseButton"]
        XCTAssertTrue(waitForHittable(close, true, timeout: 5))
        pageOne.tap()
        XCTAssertTrue(waitForHittable(close, false, timeout: 5))
        attach(app, name: "pdf-webtoon-chrome-hidden")
        pageOne.tap()
        XCTAssertTrue(waitForHittable(close, true, timeout: 5))
        attach(app, name: "pdf-webtoon-chrome-restored")

        let pageThree = pageElement(3, in: app)
        XCTAssertTrue(scrollToPageThree(app, pageThree: pageThree))
        XCTAssertTrue(pageThree.frame.minY <= app.frame.midY)
        attach(app, name: "pdf-webtoon-page-three-before-close")
        let savedFrames = frames(in: app)
        close.tap()

        let read = readButton(in: app)
        XCTAssertTrue(read.waitForExistence(timeout: 10))
        read.tap()
        XCTAssertTrue(pageThree.waitForExistence(timeout: 10))
        let restored = waitForFrameIntersection(pageThree, app: app, timeout: 15)
        attach(app, name: "pdf-webtoon-restore-result")
        XCTAssertTrue(restored, """
            page 3 is off screen after reopening; screen \(app.frame), pages when closed \(savedFrames), \
            now \(frames(in: app))
            """)
        XCTAssertFalse(waitForFrameIntersection(pageOne, app: app, timeout: 3))
        attach(app, name: "pdf-webtoon-page-three-restored")

        let endMark = app.descendants(matching: .any)["End of chapter. 6 pages"]
        // On screen, not only `exists`: the lazy list can build the mark early and drop it again.
        for _ in 0..<10 where !waitForFrameIntersection(endMark, app: app, timeout: 1) {
            app.swipeUp()
        }
        XCTAssertTrue(waitForFrameIntersection(endMark, app: app, timeout: 10))
        attach(app, name: "pdf-webtoon-end-mark")
    }

    func testRightToLeftOpensOnPageOneAndAdvancesBySwipingRight() throws {
        let app = launchReader()
        selectMode("Right to Left", in: app)
        let indicator = app.staticTexts["readerPageIndicator"]
        XCTAssertTrue(indicator.waitForExistence(timeout: 10))
        XCTAssertTrue(waitForLabel(indicator, "Page 1 of 6", timeout: 10))
        let pageOne = pageElement(1, in: app)
        XCTAssertTrue(pageOne.waitForExistence(timeout: 10))
        attach(app, name: "pdf-rtl-page-one")

        app.swipeRight()

        let pageTwo = pageElement(2, in: app)
        XCTAssertTrue(pageTwo.waitForExistence(timeout: 10))
        XCTAssertTrue(waitForLabel(indicator, "Page 2 of 6", timeout: 10))
        attach(app, name: "pdf-rtl-page-two")
    }

    /// The system opens the sidebar by itself when an iPad is turned to landscape.
    func testTheIPadSidebarStaysOffThePageInLandscape() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "only an iPad has a sidebar")
        let app = launchReader()
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        XCTAssertTrue(app.buttons["readerCloseButton"].waitForExistence(timeout: 10))
        XCUIDevice.shared.orientation = .landscapeLeft
        let screen = app.windows.firstMatch
        let turned = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in screen.frame.width > screen.frame.height }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [turned], timeout: 10), .completed)
        XCTAssertFalse(app.buttons["Library"].firstMatch.waitForExistence(timeout: 3), "the sidebar covers the page")
        app.buttons["readerCloseButton"].tap()
        XCTAssertTrue(app.buttons["Library"].firstMatch.waitForExistence(timeout: 5), "the sidebar comes back")
        attach(app, name: "ipad-sidebar-after-reader")
    }

    private func launchReader(extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-local-import", "-uitest-import-fixture", "local-pdf-reader"] + extraArguments
        app.launchEnvironment["MANGACARTA_UI_TEST_STORAGE_ID"] = storageID
        app.launchEnvironment["MANGACARTA_UI_FIXTURE_BASE64"] = Self.fixtureBase64
        app.launch()
        app.openTab("Library")
        let card = app.buttons["libraryCoverCard"]
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        card.tap()
        let read = readButton(in: app)
        XCTAssertTrue(read.waitForExistence(timeout: 15))
        read.tap()
        XCTAssertTrue(app.buttons["readerModeMenu"].waitForExistence(timeout: 10))
        return app
    }

    private func readButton(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(
            format: "label CONTAINS[c] 'Start Reading' OR label CONTAINS[c] 'Continue'"
        )).firstMatch
    }

    /// The page itself. The page indicator carries the same label, so it is excluded by identifier.
    private func pageElement(_ number: Int, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(
            format: "label == %@ AND identifier != 'readerPageIndicator'", "Page \(number) of 6"
        )).firstMatch
    }

    /// Each realized page's frame, for a failure message.
    private func frames(in app: XCUIApplication) -> String {
        (1...6).compactMap { number in
            let page = pageElement(number, in: app)
            return page.exists ? "\(number): \(page.frame)" : nil
        }.joined(separator: ", ")
    }

    private func selectMode(_ title: String, in app: XCUIApplication) {
        let menu = app.buttons["readerModeMenu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let choice = app.buttons[title]
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        XCTAssertFalse(app.keyboards.firstMatch.exists, "listening for a hardware keyboard shows no keyboard")
        choice.tap()
    }

    private func scrollToPageThree(_ app: XCUIApplication, pageThree: XCUIElement) -> Bool {
        // On an iPad page 3 is only built once the strip has scrolled near it.
        for _ in 0..<10 where !pageThree.exists || pageThree.frame.minY > app.frame.midY {
            app.swipeUp()
            if waitForPageAboveMiddle(pageThree, app: app, timeout: 2) { return true }
        }
        return pageThree.exists && pageThree.frame.minY <= app.frame.midY
    }

    private func waitForPageAboveMiddle(_ page: XCUIElement, app: XCUIApplication,
                                        timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if page.exists && page.frame.minY <= app.frame.midY { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return page.exists && page.frame.minY <= app.frame.midY
    }

    private func waitForFrameIntersection(_ element: XCUIElement, app: XCUIApplication,
                                          timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if element.exists && element.frame.intersects(app.frame) { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return element.exists && element.frame.intersects(app.frame)
    }

    private func waitForLabel(_ element: XCUIElement, _ label: String, timeout: TimeInterval) -> Bool {
        let predicate = NSPredicate(format: "label == %@", label)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    private func waitForInkHeight(in app: XCUIApplication, timeout: TimeInterval,
                                  where matches: (Int) -> Bool) throws -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if matches(try inkHeight(in: app)) { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        return matches(try inkHeight(in: app))
    }

    /// How many pixel rows in the middle of the screen, clear of the chrome, hold the page's black text.
    private func inkHeight(in app: XCUIApplication) throws -> Int {
        let image = try XCTUnwrap(app.screenshot().image.cgImage)
        let width = image.width
        let height = image.height
        let context = try XCTUnwrap(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        let middle = (height / 4)..<(height * 3 / 4)
        return middle.filter { row in
            UnsafeBufferPointer(start: pixels + row * width, count: width).contains { $0 < 60 }
        }.count
    }

    private func waitForHittable(_ element: XCUIElement, _ hittable: Bool, timeout: TimeInterval) -> Bool {
        let predicate = NSPredicate(format: "hittable == %@", NSNumber(value: hittable))
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    private func attach(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private static var fixtureBase64: String {
        let pageBounds = CGRect(x: 0, y: 0, width: 600, height: 900)
        let renderer = UIGraphicsPDFRenderer(bounds: pageBounds)
        let data = renderer.pdfData { context in
            for pageNumber in 1...6 {
                context.beginPage()
                UIColor.white.setFill()
                context.cgContext.fill(pageBounds)
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 150, weight: .bold),
                    .foregroundColor: UIColor.black
                ]
                NSString(string: "PAGE \(pageNumber)").draw(at: CGPoint(x: 90, y: 360), withAttributes: attributes)
            }
        }
        return data.base64EncodedString()
    }
}
