//
//  LiveUITestRepositoryInstallTests.swift
//  MangaCartaTests
//
//  `-uitest-install-repository` runs on the seeded simulator, whose reconnected Listings
//  name one repository UUID. A second add would mint another and orphan them, so the
//  property worth a unit test is that relaunching installs nothing new.
//

import CryptoKit
import XCTest
@testable import MangaCarta

@MainActor
final class LiveUITestRepositoryInstallTests: XCTestCase {
    private var directory: URL!
    private var defaults: UserDefaults!
    private let url = URL(string: "https://fixture.invalid/index.json")!

    override func setUp() {
        super.setUp()
        directory = makeTestDirectory("LiveUITestRepositoryInstallTests")
            .appendingPathComponent("LiveUITestRepositoryInstallTests-\(UUID().uuidString)", isDirectory: true)
        defaults = makeTestDefaults("LiveUITestRepositoryInstallTests")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
        super.tearDown()
    }

    private func launch() async throws -> (AppComposition.ExtensionComposition, SourceRegistry) {
        let registry = SourceRegistry(sources: [], defaults: defaults)
        let composition = AppComposition(defaults: defaults, directory: directory, registry: registry,
                                         repositoryTransport: AppComposition.RepositorySettingsUITestTransport())
        let extensions = try XCTUnwrap(composition.extensions)
        await LiveUITestRepositoryInstall.run(url: url, extensions: extensions, registry: registry,
                                              defaults: defaults)
        return (extensions, registry)
    }

    func testInstallsTheListedAdultSourceAndMakesItBrowsable() async throws {
        let (extensions, registry) = try await launch()

        let repository = try XCTUnwrap(extensions.repositories.repository(at: url))
        let id = ExtensionInstaller.qualifiedID(repositoryID: repository.id, localId: "fixture")
        XCTAssertEqual(extensions.repositories.source(id)?.state, .registered)
        XCTAssertNotNil(registry.source(id: id.rawValue))
        XCTAssertTrue(defaults.bool(forKey: RepositorySettingsViewModel.showAdultSourcesKey))
        XCTAssertNil(extensions.adultAcknowledgement.present, "the forced yes must not outlive the run")
    }

    func testSignedRepositoryIsTrustedForTheDebugRunOnly() async throws {
        let fixture = RepositorySigningFixture.self
        let script = Data("registerEngine('madara', {});".utf8)
        var root = fixture.format2Root()
        var bundles = try XCTUnwrap(root["bundles"] as? [[String: Any]])
        bundles[0]["scriptSHA256"] = SHA256.hash(data: script).map { String(format: "%02x", $0) }.joined()
        root["bundles"] = bundles
        let bytes = try fixture.data(root)
        let verified = try RepositoryIndexVerifier.verify(document: bytes, signature: fixture.sign(bytes)).get()
        let index = try RepositoryIndexValidator.validate(verified: verified, indexURL: fixture.indexURL).get()
        let transport = FakeRepositoryTransport()
        transport.indexes[fixture.indexURL] = .index(index)
        transport.scripts[index.bundles[0].scriptURL] = script
        let registry = SourceRegistry(sources: [], defaults: defaults)
        let composition = AppComposition(defaults: defaults, directory: directory, registry: registry,
                                         repositoryTransport: transport)
        let extensions = try XCTUnwrap(composition.extensions)
        await LiveUITestRepositoryInstall.run(url: fixture.indexURL, extensions: extensions,
                                              registry: registry, defaults: defaults)
        let repository = try XCTUnwrap(extensions.repositories.repository(at: fixture.indexURL))
        XCTAssertEqual(repository.boundKey, fixture.encodedPublicKey(fixture.newKey))
        XCTAssertNotNil(registry.source(id: ExtensionInstaller.qualifiedID(repositoryID: repository.id,
                                                                          localId: "example").rawValue))
        XCTAssertNil(extensions.repositoryTrust.present)
    }

    func testRelaunchingKeepsTheOneRepositoryAndItsSource() async throws {
        let (first, _) = try await launch()
        let repository = try XCTUnwrap(first.repositories.repository(at: url))
        let id = ExtensionInstaller.qualifiedID(repositoryID: repository.id, localId: "fixture")
        let installedAt = try XCTUnwrap(first.repositories.source(id)?.installedAt)

        let (second, registry) = try await launch()

        XCTAssertEqual(second.repositories.repositories.map(\.id), [repository.id])
        XCTAssertEqual(second.repositories.source(id)?.installedAt, installedAt, "nothing was reinstalled")
        XCTAssertNotNil(registry.source(id: id.rawValue))
    }
}
