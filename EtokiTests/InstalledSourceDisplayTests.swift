import XCTest
@testable import Etoki

/// What an installed Source looks like on screen: its declared name, never its ids.
/// Found by the 2026-11-30 LilyManga install test — Settings listed `lilymanga`, and the
/// Source chip's monogram was a "D" taken from the repository UUID.
@MainActor
final class InstalledSourceDisplayTests: XCTestCase {

    private func record(declaration: JSONValue, localId: String = "lilymanga") -> InstalledSourceRecord {
        let repositoryID = UUID(uuidString: "D1F0A8E2-0000-4000-8000-000000000001")!
        return InstalledSourceRecord(
            qualifiedId: ExtensionInstaller.qualifiedID(repositoryID: repositoryID, localId: localId),
            repositoryID: repositoryID, localId: localId, bundleId: "madara",
            declaration: declaration, state: .registered,
            localAdultElevation: nil, installedAt: .now, updatedAt: .now)
    }

    // MARK: Settings row name

    func testDisplayNameIsTheDeclaredName() {
        let source = record(declaration: .object(["localId": .string("lilymanga"),
                                                  "name": .string("LilyManga")]))
        XCTAssertEqual(source.displayName, "LilyManga")
    }

    func testDisplayNameTrimsTheDeclaredName() {
        let source = record(declaration: .object(["name": .string("  LilyManga \n")]))
        XCTAssertEqual(source.displayName, "LilyManga")
    }

    func testDisplayNameFallsBackToLocalIdWithoutAUsableName() {
        XCTAssertEqual(record(declaration: .object([:])).displayName, "lilymanga")
        XCTAssertEqual(record(declaration: .object(["name": .string("   ")])).displayName, "lilymanga")
        XCTAssertEqual(record(declaration: .object(["name": .int(3)])).displayName, "lilymanga")
        XCTAssertEqual(record(declaration: .array([])).displayName, "lilymanga")
    }

    // MARK: Monogram

    func testMonogramIsTheNamesFirstLetterNotTheQualifiedIds() {
        let source = record(declaration: .object(["name": .string("LilyManga")]))
        XCTAssertTrue(source.qualifiedId.rawValue.hasPrefix("d"), "precondition: the id starts with a hex digit")
        let logo = SourceLogoView(name: source.displayName)
        XCTAssertEqual(logo.monogram, "L")
    }

    func testMonogramUppercasesAndSkipsLeadingPunctuation() {
        XCTAssertEqual(SourceLogoView.monogram(for: "weeb central"), "W")
        XCTAssertEqual(SourceLogoView.monogram(for: "  [Scans] Hub"), "S")
        XCTAssertEqual(SourceLogoView.monogram(for: "9anime"), "9")
    }

    func testMonogramIsEmptyForANameWithNoLetters() {
        XCTAssertEqual(SourceLogoView.monogram(for: ""), "")
        XCTAssertEqual(SourceLogoView.monogram(for: " — "), "")
    }

    // MARK: Settings version row

    func testVersionRowShowsTheReleaseVersionAndBuild() {
        XCTAssertEqual(SettingsView.versionText(info: ["CFBundleShortVersionString": "1.0", "CFBundleVersion": "3"]),
                       "1.0 (3)")
    }
}
