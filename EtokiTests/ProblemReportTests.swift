import XCTest
@testable import Etoki

final class ProblemReportTests: XCTestCase {
    private func report(name: String = "Fixture Source", version: Int? = 4) -> ProblemReport {
        ProblemReport(source: .init(name: name, id: "fixture", version: version), appVersion: "1.0 (3)")
    }

    /// The whole draft, so anything added to it has to be added here on purpose.
    func testSourceDraftHoldsOnlyTheSourceAndAppVersion() {
        XCTAssertEqual(report().subject, "Etoki problem report: Fixture Source")
        XCTAssertEqual(report().body, """
        What went wrong?


        Please do not include passwords or personal details.

        Source: Fixture Source
        Source ID: fixture
        Source version: 4
        Etoki version: 1.0 (3)
        """)
    }

    func testGeneralDraftNamesNoSource() {
        let general = ProblemReport(source: nil, appVersion: "1.0 (3)")
        XCTAssertEqual(general.subject, "Etoki problem report")
        XCTAssertEqual(general.body, """
        What went wrong?


        Please do not include passwords or personal details.

        If this is about a Source, which one?
        Etoki version: 1.0 (3)
        """)
    }

    func testMissingBundleSaysNotInstalled() {
        XCTAssertTrue(report(version: nil).body.contains("Source version: not installed"))
    }

    func testMailLinkGoesToThePublishedAddressAndCarriesTheDraft() throws {
        let components = try XCTUnwrap(URLComponents(url: XCTUnwrap(report().mailURL), resolvingAgainstBaseURL: false))
        XCTAssertEqual(components.scheme, "mailto")
        XCTAssertEqual(components.path, "eliasrmagdaleno@gmail.com")
        XCTAssertEqual(components.queryItems?.map(\.name), ["subject", "body"])
        XCTAssertEqual(components.queryItems?.first?.value, report().subject)
        XCTAssertEqual(components.queryItems?.last?.value, report().body.replacingOccurrences(of: "\n", with: "\r\n"))
    }

    /// The name comes from the repository, so it must not reach the mail app as syntax.
    func testHostileSourceNameCannotAddRecipientsOrLines() throws {
        let hostile = report(name: "A&bcc=x@example.test?cc=y#z+1\r\nSource ID: forged")
        let url = try XCTUnwrap(hostile.mailURL)
        let items = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(items.map(\.name), ["subject", "body"])
        XCTAssertNil(url.fragment)
        XCTAssertFalse(url.absoluteString.contains("+"))
        XCTAssertFalse(hostile.subject.contains { $0.isNewline })
        XCTAssertEqual(hostile.body.components(separatedBy: "\n").filter { $0.hasPrefix("Source ID:") }, ["Source ID: fixture"])
    }
}
