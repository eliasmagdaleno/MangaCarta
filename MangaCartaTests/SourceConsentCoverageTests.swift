import XCTest
@testable import MangaCarta

@MainActor
final class SourceConsentCoverageTests: XCTestCase {
    func testEveryDeclarationFieldIsClassified() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed()
        let declaration = try XCTUnwrap(h.registry.declaration(for: ExtensionInstaller.qualifiedID(repositoryID: id, localId: "example")))
        let ordinary: Set<String> = ["qualifiedId", "localId", "name", "engine", "configuration", "externalIds", "capabilities",
                                     "languages", "presentation", "hostAPI", "selectedHostAPIVersion"]
        let disclosed: Set<String> = ["adult", "network"]
        XCTAssertTrue(ordinary.isDisjoint(with: disclosed))
        XCTAssertEqual(Set(Mirror(reflecting: declaration).children.compactMap(\.label)), ordinary.union(disclosed))
        let ordinaryNetwork: Set<String> = ["httpOrigins", "browserOrigins", "assetOrigins"]
        let disclosedNetwork: Set<String> = ["openAssetOrigins", "imageReferer", "imageLoadReports"]
        XCTAssertEqual(Set(Mirror(reflecting: declaration.network).children.compactMap(\.label)), ordinaryNetwork.union(disclosedNetwork))
        XCTAssertEqual(Set(SourceDisclosure.allCases.map(\.rawValue)), ["adultClass", "openAssetOrigins", "imageReferer", "imageLoadReports"])
    }
    func testInvalidOldDeclarationHoldsAllNewDisclosures() throws {
        let id = ExtensionInstaller.qualifiedID(repositoryID: UUID(), localId: "example")
        let data = try RepositorySigningFixture.data(SourceUpdateHarness.source(network: AutomaticSourceUpdateConsentTests.reports))
        let raw = try JSONDecoder().decode(JSONValue.self, from: data)
        let next = try SourceDeclarationValidator.validate(json: raw, qualifiedId: id).get()
        let record = InstalledSourceRecord(qualifiedId: id, repositoryID: UUID(), localId: "example", bundleId: "engine",
            declaration: .object([:]), state: .registered, installedAt: Date(), updatedAt: Date())
        XCTAssertTrue(SourceConsentPolicy.update(from: record, to: next).holds.contains(.imageLoadReports))
    }
}
