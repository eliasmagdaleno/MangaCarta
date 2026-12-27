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

    // MARK: Cover grid

    /// How many covers fit across, the way an adaptive grid counts them.
    func testTheLibrarysCoverSizesFitFourThreeAndTwoAcross() {
        func across(_ size: LibraryCoverSize, screen: CGFloat, accessibility: Bool = false) -> Int {
            let widths = CoverGrid.coverWidths(size: size, isRegularWidth: false, isAccessibilitySize: accessibility)
            let room = screen - 2 * Gutter.page
            return Int((room + Gutter.rail) / (widths.lowerBound + Gutter.rail))
        }
        for screen: CGFloat in [375, 402, 440] {
            XCTAssertEqual(across(.small, screen: screen), 4)
            XCTAssertEqual(across(.standard, screen: screen), 3)
            XCTAssertEqual(across(.large, screen: screen), 2)
        }
        XCTAssertEqual(across(.small, screen: 402, accessibility: true), across(.standard, screen: 402, accessibility: true))
    }

    func testCoverGridWidensForIPadAndLargeText() {
        let phone = CoverGrid.coverWidths(isRegularWidth: false, isAccessibilitySize: false)
        XCTAssertEqual(phone, 100...180)
        for (regular, large) in [(true, false), (false, true), (true, true)] {
            let widths = CoverGrid.coverWidths(isRegularWidth: regular, isAccessibilitySize: large)
            XCTAssertGreaterThan(widths.lowerBound, phone.lowerBound)
        }
        // Two columns still fit the narrowest phone (320 pt, less both margins and one gap).
        let large = CoverGrid.coverWidths(isRegularWidth: false, isAccessibilitySize: true)
        XCTAssertLessThanOrEqual(large.lowerBound * 2 + Gutter.rail, 320 - Gutter.page * 2)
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
