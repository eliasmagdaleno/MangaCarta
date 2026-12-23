//
//  SourcePreferenceUITests.swift
//  EtokiUITests
//
//  Device-level evidence for the fulfillment preference (ADR-0004 Amendment 1). There is no
//  tap tool in this project, so the wiring — store in the environment, writes surviving a
//  scroll, a real route back to automatic — is only ever verified here.
//

import XCTest

final class SourcePreferenceUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    /// The preference exists and starts unset. "Best available" being a visible selected row
    /// rather than an absent one is the whole point: without it there is no way to tell the
    /// default from a deliberate choice, and no way back.
    func testPreferredSourceStartsWithNoPreference() throws {
        let app = launch()
        app.openSettingsPage("settings.preferredSource")

        let automatic = app.buttons["preferredSource.No preference"]
        XCTAssertTrue(automatic.waitForExistence(timeout: 5),
                      "there must be a visible route back to automatic behaviour")
        XCTAssertTrue(automatic.isSelected, "nothing has been chosen yet")
        attach(app, name: "01-preferred-source-unset")
    }

    /// Which source is being browsed is carried by a checkmark image on the source's page, so
    /// it must also reach assistive tech as the selected trait, and by a word in the list.
    func testTheSourcePageSaysWhichSourceIsActive() throws {
        let app = launch()
        app.openSettingsPage("settings.sources")

        let source = Self.firstRow(in: app, namespace: "settings.source")
        XCTAssertTrue(source.waitForExistence(timeout: 5),
                      "Sources should list the registered source — hierarchy:\n\(app.debugDescription)")
        let name = String(source.identifier.dropFirst("settings.source.".count))
        source.tap()

        let browse = app.buttons["browseSource.\(name)"]
        XCTAssertTrue(browse.waitForExistence(timeout: 5))
        browse.tap()
        XCTAssertTrue(browse.isSelected,
                      "the active browse source should report itself selected to assistive tech")
        attach(app, name: "05-browse-source-active")

        app.openSettingsPage("settings.sources")
        XCTAssertTrue(app.buttons["settings.source.\(name)"].label.contains("Browsing"))

        // Same source name, different question.
        app.openSettingsPage("settings.preferredSource")
        XCTAssertFalse(app.buttons["preferredSource.\(name)"].isSelected,
                       "choosing a browse source must not move the fulfillment preference")
    }

    /// Choosing one moves the selection, and the row that opened the page names it.
    func testChoosingAPreferredSourceMovesTheSelection() throws {
        let app = launch()
        app.openSettingsPage("settings.preferredSource")

        let row = Self.firstRow(in: app, namespace: "preferredSource", excluding: "No preference")
        XCTAssertTrue(row.waitForExistence(timeout: 5),
                      "the preferred-source list should offer at least one registered source "
                      + "— hierarchy:\n\(app.debugDescription)")
        let name = String(row.identifier.dropFirst("preferredSource.".count))
        row.tap()

        XCTAssertTrue(row.isSelected,
                      "the chosen source should report itself selected to assistive tech")
        XCTAssertFalse(app.buttons["preferredSource.No preference"].isSelected,
                       "choosing a source should clear the automatic selection")
        attach(app, name: "02-preferred-source-chosen")

        app.openSettings()
        XCTAssertTrue(app.buttons["settings.preferredSource"].label.contains(name))
    }

    /// The detail-page picker, on a Work that genuinely has two Listings. Until this
    /// fixture existed the picker had no device-level evidence at all: its logic was unit
    /// tested and the wiring compiled, but nothing had ever drawn the menu.
    func testDetailPageOffersTheWorksOtherListing() throws {
        let app = launch(state: "two-listings")

        app.tabBars.buttons["Library"].tap()
        let title = app.staticTexts["Fixture Update Title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10),
                      "the two-listing fixture should be saved to the library")
        title.tap()

        let picker = app.buttons["sourcePicker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 10),
                      "a Work with two Listings should offer a source picker")
        attach(app, name: "03-detail-source-picker")
    }

    /// Opening the menu shows both Listings and says what each carries. The counts are the
    /// whole reason the picker is worth opening — they are what the ranking decided on.
    func testThePickerNamesBothSourcesAndTheirChapterCounts() throws {
        let app = launch(state: "two-listings")

        app.tabBars.buttons["Library"].tap()
        let title = app.staticTexts["Fixture Update Title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()

        let picker = app.buttons["sourcePicker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        picker.tap()

        XCTAssertTrue(app.buttons["Alt Fixture · 3 chapters"].waitForExistence(timeout: 10),
                      "the menu should name the other Listing and its chapter count")
        XCTAssertTrue(app.buttons["Update Fixture · 1 chapter"].exists,
                      "a one-chapter Listing should read as singular")
        attach(app, name: "04-detail-source-picker-open")
    }

    /// Which row you are already reading from is drawn as a checkmark image, and the
    /// question was whether that glyph reaches assistive tech at all. It does: SwiftUI's
    /// `Menu` renders `Label(_:systemImage: "checkmark")` as a *selected* menu element and
    /// supplies the trait itself, so no explicit `.accessibilityAddTraits` is needed — this
    /// was checked by adding one and finding the test green without it.
    ///
    /// The test stays, because that is a framework behaviour nothing in this repo controls:
    /// if a future SwiftUI stops supplying it, or someone swaps the `Label` for a `Text` and
    /// a hand-drawn image, the checkmark silently becomes decoration. Exactly one row may
    /// claim the trait — two would be worse than none.
    func testThePickerMenuSaysWhichSourceIsAlreadyInUse() throws {
        let app = launch(state: "two-listings")

        app.tabBars.buttons["Library"].tap()
        let title = app.staticTexts["Fixture Update Title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10))
        title.tap()

        let picker = app.buttons["sourcePicker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        picker.tap()

        let rows = [app.buttons["Alt Fixture · 3 chapters"],
                    app.buttons["Update Fixture · 1 chapter"]]
        XCTAssertTrue(rows[0].waitForExistence(timeout: 10))
        XCTAssertEqual(rows.filter(\.isSelected).count, 1,
                       "exactly one menu row should report itself selected")
        attach(app, name: "06-picker-menu-selection")
    }

    /// The first row of one of Settings' source lists, **whichever source the registry happens
    /// to hold**: naming one ties these tests to a source the fixture may not register (#134).
    private static func firstRow(in app: XCUIApplication,
                                 namespace: String,
                                 excluding: String? = nil) -> XCUIElement {
        var format = "identifier BEGINSWITH %@"
        var arguments: [Any] = ["\(namespace)."]
        if let excluding {
            format += " AND identifier != %@"
            arguments.append("\(namespace).\(excluding)")
        }
        return app.buttons
            .matching(NSPredicate(format: format, argumentArray: arguments))
            .element(boundBy: 0)
    }

    private func launch(state: String = "not-checked") -> XCUIApplication {
        let app = XCUIApplication()
        // Reuses the deterministic fixture the update tests launch with, so this never
        // depends on a live source request.
        app.launchArguments += ["-uitest-updates-state", state]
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
