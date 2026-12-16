import XCTest
@testable import MangaCarta

@MainActor
final class AutomaticSourceUpdateConsentTests: XCTestCase {
    static let reports: [String: Any] = [
        "httpOrigins": ["https://example.test"], "assetOrigins": ["https://cdn.example.test"],
        "imageLoadReports": ["endpoint": "https://example.test/report", "origins": ["https://cdn.example.test"]]]
    static let open: [String: Any] = ["httpOrigins": ["https://example.test"], "openAssetOrigins": true]
    static func referer(covers: Bool = false) -> [String: Any] {
        ["httpOrigins": ["https://example.test"], "assetOrigins": ["https://cdn.example.test"],
         "imageReferer": ["origin": "https://example.test", "destinations": ["https://cdn.example.test"], "covers": covers]]
    }
    func testEachDisclosureIsHeldAndNeverPrompts() async throws {
        var changedReports = Self.reports
        changedReports["imageLoadReports"] = ["endpoint": "https://example.test/changed", "origins": ["https://cdn.example.test"]]
        let rows: [([String: Any], [String: Any], SourceDisclosure)] = [
            (SourceUpdateHarness.source(), SourceUpdateHarness.source(network: Self.reports), .imageLoadReports),
            (SourceUpdateHarness.source(network: Self.reports), SourceUpdateHarness.source(network: changedReports), .imageLoadReports),
            (SourceUpdateHarness.source(), SourceUpdateHarness.source(network: Self.open), .openAssetOrigins),
            (SourceUpdateHarness.source(), SourceUpdateHarness.source(network: Self.referer()), .imageReferer),
            (SourceUpdateHarness.source(network: Self.referer()), SourceUpdateHarness.source(network: Self.referer(covers: true)), .imageReferer)
        ] + ["none", "mixed", "adultOnly"].flatMap { old in
            ["none", "mixed", "adultOnly"].filter { $0 != old }.map {
                (SourceUpdateHarness.source(adult: old), SourceUpdateHarness.source(adult: $0), SourceDisclosure.adultClass)
            }
        }
        for (old, new, disclosure) in rows {
            let h = SourceUpdateHarness(); defer { h.clean() }
            let id = try await h.seed(sources: [old]); try h.offer(2, sources: [new]); try await h.refresh(id)
            let result = await h.result(id)
            XCTAssertEqual(result, .needsApproval([disclosure]))
            XCTAssertEqual(h.transport.scriptFetches, 0)
            XCTAssertTrue(h.prompts.isEmpty)
            h.assertVersion(1, id)
        }
    }
    func testHeldUpdateDownloadsNoScript() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed(); try h.offer(2, sources: [SourceUpdateHarness.source(network: Self.open)])
        try await h.refresh(id); _ = await h.result(id)
        XCTAssertEqual(h.transport.scriptFetches, 0)
    }
    func testOneHeldSourceHoldsTheWholeBundle() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed(sources: [SourceUpdateHarness.source(), SourceUpdateHarness.source("second")])
        try h.offer(2, sources: [SourceUpdateHarness.source(), SourceUpdateHarness.source("second", adult: "mixed")])
        try await h.refresh(id)
        let result = await h.result(id)
        XCTAssertEqual(result, .needsApproval([.adultClass]))
        h.assertVersion(1, id)
        XCTAssertEqual(h.transport.scriptFetches, 0)
    }
    func testRepeatedChecksKeepOnePendingItem() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed(); try h.offer(2, sources: [SourceUpdateHarness.source(adult: "mixed")])
        try await h.refresh(id)
        _ = await h.result(id); _ = await h.result(id)
        XCTAssertEqual(h.store.snapshot.updateStatuses?.count, 1)
        let loaded = RepositoryStore(directory: h.directory)
        XCTAssertEqual(loaded.snapshot.updateStatuses, h.store.snapshot.updateStatuses)
    }
    func testDeclineKeepsOldBundleAndPendingItem() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed(); try h.offer(2, sources: [SourceUpdateHarness.source(adult: "mixed")])
        try await h.refresh(id); _ = await h.result(id)
        h.accepts = false
        do { try await h.installer.updateBundle("example-engine", in: id); XCTFail("decline must stop") } catch {}
        _ = await h.result(id)
        h.assertVersion(1, id)
        XCTAssertEqual(h.store.snapshot.updateStatuses?.first?.declined, true)
        XCTAssertEqual(h.prompts.count, 1)
    }
    func testAcceptingShowsTheSheetAndApplies() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed(sources: [SourceUpdateHarness.source(adult: "mixed")])
        try h.offer(2); try await h.refresh(id); _ = await h.result(id)
        try await h.installer.updateBundle("example-engine", in: id)
        h.assertVersion(2, id)
        let acknowledgement = try XCTUnwrap(h.prompts.first)
        XCTAssertEqual(acknowledgement.previousClassification, .mixed)
        XCTAssertEqual(acknowledgement.classification, .none)
        XCTAssertTrue(RepositorySettingsViewModel.ageConfirmationCopy(for: acknowledgement).contains("general content"))
    }
    func testRemovedDisclosureAppliesAutomatically() async throws {
        for network in [Self.open, Self.reports, Self.referer()] {
            let h = SourceUpdateHarness(); defer { h.clean() }
            let id = try await h.seed(sources: [SourceUpdateHarness.source(network: network)])
            try h.offer(2); try await h.refresh(id)
            let result = await h.result(id)
            XCTAssertEqual(result, .applied(version: 2))
        }
    }
    func testFormat1ManualUpdateAsksAsBeforePlusAdultClassChange() async throws {
        for signed in [false, true] {
            let h = SourceUpdateHarness(); defer { h.clean() }
            let id = try await h.seed(signed: signed)
            try h.offer(2, signed: signed, sources: [SourceUpdateHarness.source(adult: "mixed")]); try await h.refresh(id)
            try await h.installer.updateBundle("example-engine", in: id)
            XCTAssertEqual(h.prompts.count, 1)
            h.assertVersion(2, id)
        }
    }
}
