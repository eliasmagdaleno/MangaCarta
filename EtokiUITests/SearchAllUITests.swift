import XCTest

final class SearchAllUITests: XCTestCase {
    func testAllSearchesEverySourceAndAHeadingOpensOne() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-library-migrate"]
        app.launch()
        app.tabBars.buttons["Search"].tap()
        let all = app.buttons["Search all sources"]
        XCTAssertTrue(all.waitForExistence(timeout: 15))
        all.tap()
        let field = app.searchFields.firstMatch
        field.tap()
        field.typeText("Likely Title\n")
        let heading = app.buttons["searchSection.Source B"]
        XCTAssertTrue(heading.waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue(app.buttons["searchSection.Source A"].exists)
        XCTAssertTrue(app.buttons["mangaCoverCard"].firstMatch.waitForExistence(timeout: 10))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "search-all"
        shot.lifetime = .keepAlways
        add(shot)
        heading.tap()
        XCTAssertTrue(heading.waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.buttons["Search Source B"].value as? String, "Selected")
    }
}
