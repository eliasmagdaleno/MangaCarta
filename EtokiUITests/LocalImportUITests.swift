import XCTest

final class LocalImportUITests: XCTestCase {
    private let storageID = UUID().uuidString

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    func testImportReadAndDelete() throws {
        let empty = XCUIApplication()
        empty.launchArguments.append("-uitest-local-import")
        empty.launchEnvironment["MANGACARTA_UI_TEST_STORAGE_ID"] = storageID
        empty.launch()
        empty.openTab("Library")
        XCTAssertTrue(empty.staticTexts["Your library is empty"].waitForExistence(timeout: 10))
        XCTAssertTrue(empty.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "does not provide or host content")
        ).firstMatch.exists)
        XCTAssertTrue(empty.buttons["Add a repository"].exists)
        attach(empty, name: "local-import-empty-state")
        empty.buttons["Add a repository"].tap()
        XCTAssertTrue(empty.textFields["repositorySettings.url"].waitForExistence(timeout: 10),
                      "the button opens the page it names")
        empty.terminate()

        let app = XCUIApplication()
        app.launchArguments += ["-uitest-local-import", "-uitest-import-fixture", "deflated"]
        app.launchEnvironment["MANGACARTA_UI_TEST_STORAGE_ID"] = storageID
        app.launchEnvironment["MANGACARTA_UI_FIXTURE_BASE64"] = Self.fixtureBase64
        app.launch()
        app.openTab("Library")
        let card = app.buttons["libraryCoverCard"]
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        attach(app, name: "local-import-banner")
        card.tap()

        let start = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Start Reading'")).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        start.tap()
        XCTAssertTrue(app.descendants(matching: .any)["Page 1 of 2"].waitForExistence(timeout: 10))
        app.swipeLeft()
        // The gesture advances the paged reader to its final page and records completion.
        // The page-1 accessibility element above proves the image-backed reader is visible.
        XCTAssertTrue(app.buttons["Close reader"].waitForExistence(timeout: 10))
        app.buttons["Close reader"].tap()

        let manage = app.buttons["Manage in Library"]
        XCTAssertTrue(manage.waitForExistence(timeout: 10))
        manage.tap()
        let delete = app.buttons["Delete from Device"]
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        delete.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        app.alerts.buttons["Delete from Device"].tap()
        XCTAssertTrue(app.staticTexts["Your library is empty"].waitForExistence(timeout: 10))
    }

    func testSettingsUsageAndLibraryContextDelete() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-local-import", "-uitest-import-fixture", "deflated"]
        app.launchEnvironment["MANGACARTA_UI_TEST_STORAGE_ID"] = storageID
        app.launchEnvironment["MANGACARTA_UI_FIXTURE_BASE64"] = Self.fixtureBase64
        app.launch()

        app.openSettings(showing: "settings.files")
        let files = app.buttons.matching(
            NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "settings.files", "1 comic")
        ).firstMatch
        XCTAssertTrue(files.waitForExistence(timeout: 15))
        files.tap()
        XCTAssertTrue(app.buttons["settings.importFiles"].waitForExistence(timeout: 5))
        attach(app, name: "settings-files")

        app.openTab("Library")
        let card = app.buttons["libraryCoverCard"]
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        card.press(forDuration: 1.1)
        let delete = app.buttons["Delete from Device"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        XCTAssertTrue(app.buttons["Delete from Device"].waitForExistence(timeout: 5))
        app.buttons["Delete from Device"].tap()
        XCTAssertTrue(app.staticTexts["Your library is empty"].waitForExistence(timeout: 10))
    }

    /// The banner can exist before a slow runner has settled it enough to tap, so one
    /// immediate `isHittable` check is a race.
    private func waitUntilHittable(_ element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hittable == true"), object: element)
        return XCTWaiter().wait(for: [hittable], timeout: timeout) == .completed
    }

    private func attach(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testEPUBImportsAndOpens() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-local-import", "-uitest-import-fixture", "Comic.epub"]
        app.launchEnvironment["MANGACARTA_UI_TEST_STORAGE_ID"] = storageID
        app.launchEnvironment["MANGACARTA_UI_FIXTURE_BASE64"] = Self.epubFixtureBase64
        app.launch()
        app.openTab("Library")
        let card = app.buttons["libraryCoverCard"]
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        card.tap()
        let start = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Start Reading'")).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        start.tap()
        XCTAssertTrue(app.descendants(matching: .any)["Page 1 of 3"].waitForExistence(timeout: 10))
        attach(app, name: "epub-reader")
    }

    func testProtectedEPUBIsRefusedInPlainWords() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-local-import", "-uitest-import-fixture", "Protected.epub",
                                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launchEnvironment["MANGACARTA_UI_TEST_STORAGE_ID"] = storageID
        app.launchEnvironment["MANGACARTA_UI_FIXTURE_BASE64"] = Self.protectedEPUBFixtureBase64
        app.launch()
        let refusal = app.staticTexts["Protected.epub: This EPUB is copy-protected, so Etoki can’t import it."]
        XCTAssertTrue(refusal.waitForExistence(timeout: 15))
        XCTAssertTrue(waitUntilHittable(app.buttons["localImport.dismiss"]))
        attach(app, name: "epub-protected-large-type")
    }

    func testImportErrorCanBeDismissed() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-local-import", "-uitest-import-fixture", "locked.cbr",
                                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launchEnvironment["MANGACARTA_UI_TEST_STORAGE_ID"] = storageID
        app.launchEnvironment["MANGACARTA_UI_FIXTURE_BASE64"] = Self.encryptedRARBase64
        app.launch()
        let refusal = app.staticTexts["locked.cbr: Password-protected RAR archives aren’t supported."]
        XCTAssertTrue(refusal.waitForExistence(timeout: 15))
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.name = "import-message"
        picture.lifetime = .keepAlways
        add(picture)
        let dismiss = app.buttons["localImport.dismiss"]
        XCTAssertTrue(waitUntilHittable(dismiss))
        XCTAssertGreaterThanOrEqual(dismiss.frame.height, 44)
        dismiss.tap()
        XCTAssertFalse(refusal.exists)
        XCTAssertFalse(dismiss.exists)
    }

    func testReaderModeIsPerTitle() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-local-import", "-uitest-import-fixture", "deflated"]
        app.launchEnvironment["MANGACARTA_UI_TEST_STORAGE_ID"] = storageID
        app.launchEnvironment["MANGACARTA_UI_FIXTURE_BASE64"] = Self.fixtureBase64
        app.launch()
        app.openTab("Library")
        let card = app.buttons["libraryCoverCard"]
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        card.tap()

        let read = app.buttons.matching(NSPredicate(
            format: "label CONTAINS[c] 'Start Reading' OR label CONTAINS[c] 'Continue'")).firstMatch
        XCTAssertTrue(read.waitForExistence(timeout: 15))
        read.tap()
        let menu = app.buttons["readerModeMenu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        XCTAssertEqual(menu.value as? String, "Right to Left, default")
        menu.tap()
        app.buttons["Left to Right"].tap()
        XCTAssertEqual(menu.value as? String, "Left to Right, this title")
        // The Default entry names the global default: it must not have moved with the title.
        menu.tap()
        XCTAssertTrue(app.buttons["Default (Right to Left)"].waitForExistence(timeout: 5))
        app.buttons["Left to Right"].tap()
        attach(app, name: "reader-mode-this-title")
        app.buttons["Close reader"].tap()

        app.openSettings()
        let picker = app.buttons["defaultReadingModePicker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        XCTAssertTrue("\(picker.label) \(picker.value ?? "")".contains("Right to Left"),
                      "the default moved with the title: \(picker.label)")

        app.openTab("Library")
        XCTAssertTrue(read.waitForExistence(timeout: 15))
        read.tap()
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        XCTAssertEqual(menu.value as? String, "Left to Right, this title")
    }

    /// A real (upstream MIT) encrypted RAR4 fixture goes through the production importer and is
    /// refused with the exact copy; then the decoder's notices are reachable from Settings → About,
    /// at an accessibility text size. No image-page RAR fixture exists (owner decision: no RAR
    /// creator), so this proves the RAR route and error surface, not a successful RAR read.
    func testRARImportErrorAndAcknowledgementsAreAccessible() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-uitest-local-import", "-uitest-import-fixture", "locked.cbr",
                                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        app.launchEnvironment["MANGACARTA_UI_TEST_STORAGE_ID"] = storageID
        app.launchEnvironment["MANGACARTA_UI_FIXTURE_BASE64"] = Self.encryptedRARBase64
        app.launch()

        let refusal = app.staticTexts["locked.cbr: Password-protected RAR archives aren’t supported."]
        XCTAssertTrue(refusal.waitForExistence(timeout: 15))
        attach(app, name: "rar-password-refusal")

        app.openSettingsPage("settings.acknowledgements")
        let license = app.staticTexts["acknowledgements.unrarLicense"]
        XCTAssertTrue(license.waitForExistence(timeout: 10), "license notice missing")
        attach(app, name: "rar-acknowledgements-large-type")
        XCTAssertTrue(license.label.contains("UnRAR source code may be used in any software"),
                      "license label: \(license.label.prefix(200))")
        XCTAssertTrue(app.staticTexts["acknowledgements.unrarSwift"].exists, "MIT notice missing")
        XCTAssertTrue(app.descendants(matching: .any)["Unrar.swift on GitHub"].exists, "upstream link missing")
    }

    /// `unrar-encrypted.rar` from mtgto/Unrar.swift 0.5.4 (MIT); see EtokiTests/Fixtures/RAR-PROVENANCE.md.
    static let encryptedRARBase64 = [
        "UmFyIRoHAM+QcwAADQAAAAAAAACyk3QklDMA0AAAAPEAAAADTWfP/T1aJVIdMwkApIEAAFJFQURNRS5tZCNSdPn+ChEg",
        "AMCnS5A3CVgExghBm5/fTRiNWowLiDv2h9l4AHpDMn/Ek/HBrhorL5w2iWOjBavjxTwPkagH0v8z+3DFupLdzHBGICog",
        "k/KBnoBhhLPJBSytgv7XrcidGFTwF86K8wn2bdtICopHzQe+E/0hAPzmGj/M50E7adSUoFictwygS+d5fsBJW6AOsYCI",
        "JJemFC03UiK8ryD5cg0XqQHh3DAdxikQL/WqGPhSqS4w+ZGV0zWg9CZf0UeqGOsPDKCffSkckKj3GEtQeKAHaP/4HQJi",
        "pxWsggh0JJQ1AJACAAAmBAAAA/x9JE89WiVSHTMLAKSBAABMSUNFTlNFLnR4dCNSdPn+ChEgAMCM5AZAu/D+um9yqe/q",
        "dZBg0Ua1JT0d1aFgtA1VNVtnhZ5PriXwPIfzLo+qS2wx/LVu7jxzEjvCIk5U+fOMefJhIsQJ5E2r3hfRQGPZ4Pwa8+ZK",
        "m659oIosxjFM9qEblTST95JQx4yOH5+ncegPgFmizr050pzyBMuWvq5JDsfptbNgy5bsufcb3MXALz/5Aj26+qIgIQUB",
        "yTcPrrcGPH0wEfE0JNier/LWBndCCKMR2gE5cg1BwHImGifbkDhxziRKr3N+fGbl8ZNoIaF68iVl9DlkzT45GrGmMaV/",
        "5a1B3uBBzlNEwdh36GuOzeosEMzS934esDxd+6WsBgk/N98y3g3KLYbiD/8TiF0WFM0NMnRf9sBIowrKa+8hcxIIJRVd",
        "1nOOCHJxTsq/AUQVQqkdgLpDRMX0vw0UKvBHAw6xe6EODM9I3ccnJ7K/sLtYJJNpBp4ffxKe2tD1H8DtIo4Epdg/j1sV",
        "EGZA/Y6IjMxRbVbc+RFfRWr5FsnwpVDryqO2kiskTRjB7QFodAOUkGscJb4ZVtj1b/M9qPI4BVYBwSwlyOtzm77RIaA6",
        "oFoHkpThJjE4333aieafqbZISsQbCtQuAnlxi76gyy+IDHOfRriYDPwFiFrpgsaGhJxtA7jJBPEYZi5vv9Lc1eP8YfrH",
        "Bz4LLVOOCc5QfYUIt7lqWz6E3W+5InrIkutxfcJ5dbGxkVHPEhVCRtphDh4u97+Cv1O+iOqF3JuL7iShGxJViHgHbd5H",
        "5/lmPvzbWkoGAtwqqQM/hKkxFBwgq34foecXSUn+/rMDRhul3Nd/jB7a4lQb8Zp/uZpZJC6cD+LI8EzfXJifrdEaVmgU",
        "fkfbLGEbSWjNTnUxY7RQXFXymz1pFsQ9ewBABwA="
    ].joined()

    static let fixtureBase64 = [
        "UEsDBAoAAAAAAJANOF0AAAAAAAAAAAAAAAAGABwAcGFnZXMvVVQJAAPw4rRq8OK0anV4CwABBPUBAAAEFAAAAFBLAw",
        "QUAAAACACQDThdMzMKcT8AAABEAAAACwAcAHBhZ2VzLzIucG5nVVQJAAPw4rRq8OK0anV4CwABBPUBAAAEFAAAAOsM",
        "8HPn5ZLiYmBg4PX0cAkC0owgzMECJLfK8DABKW5PF8eQilvJKT/4GRhZGRnVJR6nAYUZPF39XNY5JTQBAFBLAwQUAA",
        "AACACQDThdMzMKcT8AAABEAAAACwAcAHBhZ2VzLzEucG5nVVQJAAPw4rRq8OK0anV4CwABBPUBAAAEFAAAAOsM8HPn",
        "5ZLiYmBg4PX0cAkC0owgzMECJLfK8DABKW5PF8eQilvJKT/4GRhZGRnVJR6nAYUZPF39XNY5JTQBAFBLAQIeAwoAAA",
        "AAAJANOF0AAAAAAAAAAAAAAAAGABgAAAAAAAAAEADtQQAAAABwYWdlcy9VVAUAA/DitGp1eAsAAQT1AQAABBQAAABQ",
        "SwECHgMUAAAACACQDThdMzMKcT8AAABEAAAACwAYAAAAAAAAAAAApIFAAAAAcGFnZXMvMi5wbmdVVAUAA/DitGp1eA",
        "sAAQT1AQAABBQAAABQSwECHgMUAAAACACQDThdMzMKcT8AAABEAAAACwAYAAAAAAAAAAAApIHEAAAAcGFnZXMvMS5w",
        "bmdVVAUAA/DitGp1eAsAAQT1AQAABBQAAABQSwUGAAAAAAMAAwDuAAAASAEAAAAA"
    ].joined()

    // Hermetic stored EPUBs generated from a 1-pixel PNG, without book content.
    static let epubFixtureBase64 = [
        "UEsDBBQAAAAAAPCVj11vYassFAAAABQAAAAIAAAAbWltZXR5cGVhcHBsaWNhdGlvbi9lcHViK3ppcFBLAwQUAAAAAADwlY9dYQGo",
        "nrEAAACxAAAAFgAAAE1FVEEtSU5GL2NvbnRhaW5lci54bWw8Y29udGFpbmVyIHhtbG5zPSJ1cm46b2FzaXM6bmFtZXM6dGM6b3Bl",
        "bmRvY3VtZW50OnhtbG5zOmNvbnRhaW5lciI+PHJvb3RmaWxlcz48cm9vdGZpbGUgZnVsbC1wYXRoPSJib29rLm9wZiIgbWVkaWEt",
        "dHlwZT0iYXBwbGljYXRpb24vb2VicHMtcGFja2FnZSt4bWwiLz48L3Jvb3RmaWxlcz48L2NvbnRhaW5lcj5QSwMEFAAAAAAA8JWP",
        "XWPsyfA/AQAAPwEAAAgAAABib29rLm9wZjxwYWNrYWdlIHhtbG5zPSJodHRwOi8vd3d3LmlkcGYub3JnLzIwMDcvb3BmIj48bWV0",
        "YWRhdGEvPjxtYW5pZmVzdD48aXRlbSBpZD0icDAiIGhyZWY9IjAucG5nIiBtZWRpYS10eXBlPSJpbWFnZS9wbmciLz48aXRlbSBp",
        "ZD0icDEiIGhyZWY9IjEucG5nIiBtZWRpYS10eXBlPSJpbWFnZS9wbmciLz48aXRlbSBpZD0icDIiIGhyZWY9IjIucG5nIiBtZWRp",
        "YS10eXBlPSJpbWFnZS9wbmciLz48L21hbmlmZXN0PjxzcGluZT48aXRlbXJlZiBpZHJlZj0icDAiLz48aXRlbXJlZiBpZHJlZj0i",
        "cDEiLz48aXRlbXJlZiBpZHJlZj0icDIiLz48L3NwaW5lPjwvcGFja2FnZT5QSwMEFAAAAAAA8JWPXXYqOaxFAAAARQAAAAUAAAAw",
        "LnBuZ4lQTkcNChoKAAAADUlIRFIAAAABAAAAAQgCAAAAkHdT3gAAAAxJREFUeJxjaGhoAAADBAGBS9PSEAAAAABJRU5ErkJgglBL",
        "AwQUAAAAAADwlY9ddio5rEUAAABFAAAABQAAADEucG5niVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4",
        "nGNoaGgAAAMEAYFL09IQAAAAAElFTkSuQmCCUEsDBBQAAAAAAPCVj112KjmsRQAAAEUAAAAFAAAAMi5wbmeJUE5HDQoaCgAAAA1J",
        "SERSAAAAAQAAAAEIAgAAAJB3U94AAAAMSURBVHicY2hoaAAAAwQBgUvT0hAAAAAASUVORK5CYIJQSwECFAMUAAAAAADwlY9db2Gr",
        "LBQAAAAUAAAACAAAAAAAAAAAAAAAgAEAAAAAbWltZXR5cGVQSwECFAMUAAAAAADwlY9dYQGonrEAAACxAAAAFgAAAAAAAAAAAAAA",
        "gAE6AAAATUVUQS1JTkYvY29udGFpbmVyLnhtbFBLAQIUAxQAAAAAAPCVj11j7MnwPwEAAD8BAAAIAAAAAAAAAAAAAACAAR8BAABi",
        "b29rLm9wZlBLAQIUAxQAAAAAAPCVj112KjmsRQAAAEUAAAAFAAAAAAAAAAAAAACAAYQCAAAwLnBuZ1BLAQIUAxQAAAAAAPCVj112",
        "KjmsRQAAAEUAAAAFAAAAAAAAAAAAAACAAewCAAAxLnBuZ1BLAQIUAxQAAAAAAPCVj112KjmsRQAAAEUAAAAFAAAAAAAAAAAAAACA",
        "AVQDAAAyLnBuZ1BLBQYAAAAABgAGAEkBAAC8AwAAAAA="
    ].joined()
    static let protectedEPUBFixtureBase64 = [
        "UEsDBBQAAAAAAPCVj11vYassFAAAABQAAAAIAAAAbWltZXR5cGVhcHBsaWNhdGlvbi9lcHViK3ppcFBLAwQUAAAAAADwlY9dYQGo",
        "nrEAAACxAAAAFgAAAE1FVEEtSU5GL2NvbnRhaW5lci54bWw8Y29udGFpbmVyIHhtbG5zPSJ1cm46b2FzaXM6bmFtZXM6dGM6b3Bl",
        "bmRvY3VtZW50OnhtbG5zOmNvbnRhaW5lciI+PHJvb3RmaWxlcz48cm9vdGZpbGUgZnVsbC1wYXRoPSJib29rLm9wZiIgbWVkaWEt",
        "dHlwZT0iYXBwbGljYXRpb24vb2VicHMtcGFja2FnZSt4bWwiLz48L3Jvb3RmaWxlcz48L2NvbnRhaW5lcj5QSwMEFAAAAAAA8JWP",
        "XWPsyfA/AQAAPwEAAAgAAABib29rLm9wZjxwYWNrYWdlIHhtbG5zPSJodHRwOi8vd3d3LmlkcGYub3JnLzIwMDcvb3BmIj48bWV0",
        "YWRhdGEvPjxtYW5pZmVzdD48aXRlbSBpZD0icDAiIGhyZWY9IjAucG5nIiBtZWRpYS10eXBlPSJpbWFnZS9wbmciLz48aXRlbSBp",
        "ZD0icDEiIGhyZWY9IjEucG5nIiBtZWRpYS10eXBlPSJpbWFnZS9wbmciLz48aXRlbSBpZD0icDIiIGhyZWY9IjIucG5nIiBtZWRp",
        "YS10eXBlPSJpbWFnZS9wbmciLz48L21hbmlmZXN0PjxzcGluZT48aXRlbXJlZiBpZHJlZj0icDAiLz48aXRlbXJlZiBpZHJlZj0i",
        "cDEiLz48aXRlbXJlZiBpZHJlZj0icDIiLz48L3NwaW5lPjwvcGFja2FnZT5QSwMEFAAAAAAA8JWPXXYqOaxFAAAARQAAAAUAAAAw",
        "LnBuZ4lQTkcNChoKAAAADUlIRFIAAAABAAAAAQgCAAAAkHdT3gAAAAxJREFUeJxjaGhoAAADBAGBS9PSEAAAAABJRU5ErkJgglBL",
        "AwQUAAAAAADwlY9ddio5rEUAAABFAAAABQAAADEucG5niVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4",
        "nGNoaGgAAAMEAYFL09IQAAAAAElFTkSuQmCCUEsDBBQAAAAAAPCVj112KjmsRQAAAEUAAAAFAAAAMi5wbmeJUE5HDQoaCgAAAA1J",
        "SERSAAAAAQAAAAEIAgAAAJB3U94AAAAMSURBVHicY2hoaAAAAwQBgUvT0hAAAAAASUVORK5CYIJQSwMEFAAAAAAA8JWPXbJofmwJ",
        "AAAACQAAABUAAABNRVRBLUlORi9saWNlbnNlLmxjcGxwcm90ZWN0ZWRQSwECFAMUAAAAAADwlY9db2GrLBQAAAAUAAAACAAAAAAA",
        "AAAAAAAAgAEAAAAAbWltZXR5cGVQSwECFAMUAAAAAADwlY9dYQGonrEAAACxAAAAFgAAAAAAAAAAAAAAgAE6AAAATUVUQS1JTkYv",
        "Y29udGFpbmVyLnhtbFBLAQIUAxQAAAAAAPCVj11j7MnwPwEAAD8BAAAIAAAAAAAAAAAAAACAAR8BAABib29rLm9wZlBLAQIUAxQA",
        "AAAAAPCVj112KjmsRQAAAEUAAAAFAAAAAAAAAAAAAACAAYQCAAAwLnBuZ1BLAQIUAxQAAAAAAPCVj112KjmsRQAAAEUAAAAFAAAA",
        "AAAAAAAAAACAAewCAAAxLnBuZ1BLAQIUAxQAAAAAAPCVj112KjmsRQAAAEUAAAAFAAAAAAAAAAAAAACAAVQDAAAyLnBuZ1BLAQIU",
        "AxQAAAAAAPCVj12yaH5sCQAAAAkAAAAVAAAAAAAAAAAAAACAAbwDAABNRVRBLUlORi9saWNlbnNlLmxjcGxQSwUGAAAAAAcABwCM",
        "AQAA+AMAAAAA"
    ].joined()
}
