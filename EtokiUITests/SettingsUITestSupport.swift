import XCTest

/// Settings is a short list of pages, so a test names the rows it goes through instead of
/// scrolling one long screen.
extension XCUIApplication {
    /// Shows the Settings root, leaving whichever page an earlier step left open. On an iPad,
    /// `row` names the group to show: only one is on screen at a time.
    func openSettings(showing row: String? = nil, file: StaticString = #filePath, line: UInt = #line) {
        openTab("Settings", file: file, line: line)
        let root = navigationBars["Settings"]
        for _ in 0..<4 where !root.waitForExistence(timeout: 3) {
            navigationBars.buttons.element(boundBy: 0).tap()
        }
        XCTAssertTrue(root.waitForExistence(timeout: 5), "the Settings root did not open", file: file, line: line)
        if let row { showSettingsGroup(of: row) }
    }

    /// A tab, which an iPad's floating bar reports as a plain button.
    func tabButton(_ name: String) -> XCUIElement {
        (UIDevice.current.userInterfaceIdiom == .pad ? buttons[name] : tabBars.buttons[name]).firstMatch
    }

    /// Taps a tab and checks that it is selected. Whether its page then shows the right thing is
    /// for the test to check: a page that opens empty is not a lost tap. Every tab tap goes through
    /// here, because the simulator can lose any of them.
    func openTab(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let tab = tabBars.buttons[name].firstMatch
        if UIDevice.current.userInterfaceIdiom == .pad {
            // An iPad's tab bar is not always reported as one. Then there is no selection to check.
            let button = buttons[name].firstMatch
            // A narrow bar, as on an iPad mini, has pages too, and leaves out the tabs of the other one.
            if !button.waitForExistence(timeout: 5) {
                for arrow in ["Previous Page", "Next Page"] where !button.exists && buttons[arrow].exists {
                    buttons[arrow].tap()
                    _ = button.waitForExistence(timeout: 2)
                }
            }
            XCTAssertTrue(button.waitForExistence(timeout: 15), "no \(name) tab", file: file, line: line)
            if !tab.exists {
                button.tap()
                // At the largest text sizes the bar has pages, and the last tabs start on the second.
                if !button.isSelected, buttons["Next Page"].exists {
                    buttons["Next Page"].tap()
                    button.tap()
                }
                return
            }
        }
        XCTAssertTrue(tab.waitForExistence(timeout: 15), "no \(name) tab", file: file, line: line)
        tab.tap()
        if !isSelected(tab), LostTap.mayRepeat() {
            XCTContext.runActivity(named: "Lost tap: tapping the \(name) tab once more (#519)") { _ in
                tab.tap()
                XCTAssertTrue(isSelected(tab), "the \(name) tab ignored two taps", file: file, line: line)
                // Away, and in again: a tab that always needs two taps is a fault in the app.
                let other = tabBars.buttons[name == "Home" ? "Library" : "Home"].firstMatch
                other.tap()
                XCTAssertTrue(isSelected(other), "the other tab did not open", file: file, line: line)
                tab.tap()
            }
        }
        XCTAssertTrue(isSelected(tab), "the \(name) tab did not open", file: file, line: line)
    }

    private func isSelected(_ tab: XCUIElement) -> Bool {
        if tab.isSelected { return true }
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == true"), object: tab)
        return XCTWaiter.wait(for: [selected], timeout: 5) == .completed
    }

    /// Opens a page by the identifiers of the rows that lead to it from the root.
    func openSettingsPage(_ rows: String..., file: StaticString = #filePath, line: UInt = #line) {
        openSettings(showing: rows.first, file: file, line: line)
        for row in rows where !(row == "settings.sources" && showsSettingsGroups) {
            openRow(row, file: file, line: line)
        }
    }

    /// An iPad lists the groups on the left and shows one of them, at its first page, on the right.
    /// The Sources group is the Sources page itself, so it has no "settings.sources" row.
    var showsSettingsGroups: Bool { staticTexts["settings.group.reading"].exists }

    /// Shows the group that holds a row of the Settings root. Does nothing where all groups share one list.
    func showSettingsGroup(of row: String) {
        guard showsSettingsGroups else { return }
        let group = switch row {
        case "settings.reader": "reading"
        case "settings.sources", "settings.servers", "settings.preferredSource": "sources"
        case "settings.myAnimeList", "settings.aniList": "updates"
        case "settings.privacy", "settings.acknowledgements", "settings.reportProblem": "about"
        default: "library"
        }
        // Another group first: choosing the group already shown keeps the page that is open in it.
        staticTexts["settings.group.\(group == "reading" ? "about" : "reading")"].tap()
        staticTexts["settings.group.\(group)"].tap()
    }

    func openRow(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        let row = buttons[identifier]
        reveal(row, file: file, line: line)
        row.tap()
        if !row.waitForNonExistence(timeout: 5), row.isHittable, LostTap.mayRepeat() {
            XCTContext.runActivity(named: "Lost tap: tapping \(identifier) once more (#519)") { _ in
                row.tap()
                XCTAssertTrue(row.waitForNonExistence(timeout: 5), "\(identifier) ignored two taps", file: file, line: line)
                // Back, and in again: a row that always needs two taps is a fault in the app.
                navigationBars.buttons.element(boundBy: 0).tap()
                reveal(row, file: file, line: line)
                row.tap()
            }
        }
        XCTAssertTrue(row.waitForNonExistence(timeout: 5), "\(identifier) did not open a page", file: file, line: line)
    }

    /// The Library's "More" button, or the "…" button an iPad folds that toolbar into.
    var libraryMenuButton: XCUIElement {
        buttons.matching(NSPredicate(format: "identifier IN {'libraryMoreMenu', 'OverflowBarButtonItem'}")).firstMatch
    }

    /// Opens the Library's "More" menu, which on an iPad can be one level down in the "…" menu.
    func openLibraryMenu(file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(libraryMenuButton.waitForExistence(timeout: 10), "no Library menu", file: file, line: line)
        let isFolded = !buttons["libraryMoreMenu"].exists
        libraryMenuButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        guard isFolded else { return }
        // The folded menu keeps its label but loses its identifier.
        let more = buttons.matching(NSPredicate(format: "label == 'More' AND identifier != 'OverflowBarButtonItem'")).firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "no More menu inside the … menu", file: file, line: line)
        more.tap()
    }

    /// Xcode's accessibility audit, minus what it reports about an iPad's own layout. An iPhone runs
    /// the same checks with nothing left out. `sheet` is the open sheet's scroll view.
    /// - The five tab labels in the system's strip do not follow the text size. The findings go when
    ///   the strip is hidden.
    /// - An iPad sheet leaves the dimmed page in view, and that page's text is rightly hidden from
    ///   VoiceOver. The findings go when the page is hidden.
    /// - Text cut off by the sheet's edge fails the contrast check, and passes once scrolled into view.
    func auditAccessibility(for types: XCUIAccessibilityAuditType = .all, sheet: XCUIElement? = nil,
                            _ isExpected: @escaping (XCUIAccessibilityAuditIssue) throws -> Bool = { _ in false }) throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            return try performAccessibilityAudit(for: types, isExpected)
        }
        let sheetFrame = sheet?.frame
        // One kind at a time: all of them together can run out of time on an iPad.
        let kinds: [XCUIAccessibilityAuditType] = [.contrast, .elementDetection, .hitRegion, .sufficientElementDescription,
                                                   .dynamicType, .textClipped, .trait]
        for kind in kinds where types.contains(kind) {
            var tabLabelsLeft = 5
            try performAccessibilityAudit(for: kind) { issue in
                let element = issue.element
                if element == nil, issue.auditType == .dynamicType, tabLabelsLeft > 0,
                   issue.detailedDescription.contains("UILabel") {
                    tabLabelsLeft -= 1
                    return true
                }
                if let sheetFrame {
                    if element == nil, issue.auditType == .elementDetection { return true }
                    if let element, issue.auditType == .contrast, !sheetFrame.contains(element.frame) { return true }
                }
                return try isExpected(issue)
            }
        }
    }

    /// Adds the fixture repository by address. An accepted repository opens its own page; a
    /// signed one asks for trust first.
    func addFixtureRepository(file: StaticString = #filePath, line: UInt = #line) {
        openSettingsPage("settings.sources", "settings.addRepository", file: file, line: line)
        let field = textFields["repositorySettings.url"]
        reveal(field, file: file, line: line)
        field.tap()
        field.typeText("https://fixture.invalid/index.json")
        let add = buttons["repositorySettings.add"]
        reveal(add, file: file, line: line)
        add.tap()
        // On CI one accessibility query takes about 2s, so a shorter wait saw the keyboard
        // halfway through closing and failed.
        XCTAssertTrue(keyboards.firstMatch.waitForNonExistence(timeout: 10), file: file, line: line)
    }

    /// Scrolls until an element is clear of the bars and the keyboard. A row that is off
    /// screen does not exist yet, because the list only builds the rows it shows. The frame is
    /// checked as well as `isHittable`, which is true for a row under a translucent bar.
    func reveal(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        _ = element.waitForExistence(timeout: 3)
        // Down the list first, then back up in case the element is above.
        for step in 0..<40 {
            if isClear(element) { return }
            let isAbove = element.exists ? element.frame.minY < visibleBand(for: element).lowerBound : step >= 20
            let start = coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: isAbove ? 0.35 : 0.65))
            let end = coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: isAbove ? 0.6 : 0.4))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        XCTAssertTrue(isClear(element), "\(element) could not be scrolled into view", file: file, line: line)
    }

    private func visibleBand(for element: XCUIElement) -> ClosedRange<CGFloat> {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        // Beside the list of groups there are two bars, and only the one over the element counts.
        let bar = isPad && showsSettingsGroups
            ? navigationBars.allElementsBoundByIndex.first { $0.frame.minX...$0.frame.maxX ~= element.frame.midX }
            : navigationBars.firstMatch
        let top = bar.map { $0.exists ? $0.frame.maxY : frame.minY } ?? frame.minY
        let keyboard = keyboards.firstMatch
        // An iPad's tabs are at the top.
        let tabs = tabBars.firstMatch
        let bottom = keyboard.exists ? keyboard.frame.minY : !isPad && tabs.exists ? tabs.frame.minY : frame.maxY
        return top...max(top, bottom)
    }

    private func isClear(_ element: XCUIElement) -> Bool {
        guard element.exists, element.isHittable else { return false }
        let band = visibleBand(for: element)
        // At the largest text size one row can be taller than the space for it.
        if element.frame.height > band.upperBound - band.lowerBound { return true }
        return element.frame.minY >= band.lowerBound && element.frame.maxY <= band.upperBound
    }
}

/// The simulator loses a tap now and then (#519). It adds a touchscreen for every touch, and on CI it
/// sometimes registers one twice: the finger goes down on one copy and up on the other, so the app is
/// sent a cancelled touch. That was 4 of 1,686 touchscreens over three CI runs (3 taps and a scroll
/// drag), or about one a run. So rows, tabs and switches share two repeats per run, and one that needed
/// a repeat must then answer to one tap. If they start ignoring first taps, that check fails.
@MainActor
private enum LostTap {
    private static var repeatsLeft = 2

    static func mayRepeat() -> Bool {
        guard repeatsLeft > 0 else { return false }
        repeatsLeft -= 1
        return true
    }
}

extension XCUIElement {
    /// Taps a list row's switch. The row itself is the element that carries the label, and a
    /// tap in the middle of it lands on the text, which does not move the switch.
    func flip() {
        let control = switches.firstMatch
        if control.exists { control.tap() } else { tap() }
    }

    /// Moves a list row's switch and checks that it moved, so a lost tap is not mistaken for a
    /// switch that did nothing. It shares the repeats that rows and tabs have.
    func turn(on: Bool, file: StaticString = #filePath, line: UInt = #line) {
        guard value as? String != (on ? "1" : "0") else { return }
        flip()
        if !reads(on: on), LostTap.mayRepeat() {
            XCTContext.runActivity(named: "Lost tap: flipping \(identifier) once more (#519)") { _ in
                flip()
                XCTAssertTrue(reads(on: on), "\(identifier) ignored two taps", file: file, line: line)
                // Back, and again: a switch that always needs two taps is a fault in the app.
                flip()
                XCTAssertTrue(reads(on: !on), "\(identifier) did not move back", file: file, line: line)
                flip()
            }
        }
        XCTAssertTrue(reads(on: on), "\(identifier) should be \(on ? "on" : "off")", file: file, line: line)
    }

    private func reads(on: Bool) -> Bool {
        let value = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", on ? "1" : "0"), object: self)
        return XCTWaiter.wait(for: [value], timeout: 5) == .completed
    }
}

extension XCUIElement {
    /// Waits until the element has stopped moving: it looks the same three times in a row. Use this
    /// after a scroll or an animation, not a fixed sleep, which is too short on a slow machine and
    /// too long on a fast one. Something that never rests is left to the caller's own check.
    ///
    /// A fixed sleep is still right when a test gives something wrong the time to happen.
    func waitUntilStill(timeout: TimeInterval = 10) {
        let deadline = Date().addingTimeInterval(timeout)
        var last: Data?
        var repeats = 0
        while Date() < deadline {
            let now = exists ? screenshot().image.pngData() : nil
            repeats = now != nil && now == last ? repeats + 1 : 0
            if repeats == 2 { return }
            last = now
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
    }
}
