import Combine
import CryptoKit
import XCTest
@testable import Etoki

@MainActor
final class SourceUpdateHarness {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let transport = UpdateTransport()
    let store: RepositoryStore
    let registry = SourceLifecycleRegistry()
    var prompts: [AdultInstallAcknowledgement] = []
    var accepts = true
    var clock = Date(timeIntervalSince1970: 100_000)
    var refusal: SourceDeclarationError?
    lazy var installer = ExtensionInstaller(store: store, registry: registry, transport: transport,
        dataEraser: Eraser(), acknowledgeAdult: { [unowned self] in prompts.append($0); return accepts },
        confirmTrust: { _ in true }, updateRule: { [unowned self] old, new in
            refusal ?? SourceDeclarationValidator.validateUpdate(from: old, to: new)
        }, now: { [unowned self] in clock })
    init() { store = RepositoryStore(directory: directory) }
    func clean() { try? FileManager.default.removeItem(at: directory) }
    struct Eraser: SourceDataErasing { func eraseData(for id: QualifiedSourceID) async throws {} }
    static func digest(_ bytes: Data) -> String { SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined() }
    static func source(_ id: String = "example", adult: String = "none", network: [String: Any]? = nil) -> [String: Any] {
        var raw = RepositorySigningFixture.declaration
        raw["localId"] = id
        raw["adult"] = adult
        if let network { raw["network"] = network }
        raw["hostAPI"] = ["minimum": "1.7", "maximumExclusive": "2.0"]
        return raw
    }
    func offer(_ version: Int = 1, signed: Bool = true, sources: [[String: Any]]? = nil,
               script: Data? = nil, key: Curve25519.Signing.PrivateKey = RepositorySigningFixture.newKey) throws {
        let bytes = script ?? Data("script-\(version)".utf8)
        var root = signed ? RepositorySigningFixture.format2Root() : RepositorySigningFixture.format1Root()
        root["sequence"] = signed ? version : nil
        if signed { root["publicKey"] = RepositorySigningFixture.encodedPublicKey(key) }
        root["bundles"] = [["id": "example-engine", "version": version, "script": "engine.js",
                            "scriptSHA256": Self.digest(bytes), "sources": sources ?? [Self.source()]]]
        let data = try RepositorySigningFixture.data(root)
        let index: RepositoryIndex
        if signed {
            let verified = try RepositoryIndexVerifier.verify(document: data, signature: RepositorySigningFixture.sign(data, with: key)).get()
            index = try RepositoryIndexValidator.validate(verified: verified, indexURL: RepositorySigningFixture.indexURL).get()
        } else {
            index = try RepositoryIndexValidator.validate(json: JSONDecoder().decode(JSONValue.self, from: data),
                                                          indexURL: RepositorySigningFixture.indexURL).get()
        }
        transport.index = index
        transport.script = bytes
    }
    func seed(signed: Bool = true, sources: [[String: Any]]? = nil) async throws -> UUID {
        try offer(signed: signed, sources: sources)
        let repo = try await installer.addRepository(at: RepositorySigningFixture.indexURL)
        for source in sources ?? [Self.source()] {
            _ = try await installer.install(localId: try XCTUnwrap(source["localId"] as? String), from: repo.id)
        }
        prompts = []
        transport.scriptFetches = 0
        transport.indexFetches = 0
        return repo.id
    }
    func refresh(_ id: UUID) async throws { _ = try await installer.refresh(id) }
    func result(_ id: UUID) async -> AutomaticUpdateResult { await installer.applyAutomaticUpdate("example-engine", in: id) }
    func assertVersion(_ version: Int, _ id: UUID, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(store.bundle("example-engine", in: id)?.version, version, file: file, line: line)
        XCTAssertEqual(store.scriptData(for: "example-engine", in: id), Data("script-\(version)".utf8), file: file, line: line)
    }
}

final class UpdateTransport: RepositoryTransport, @unchecked Sendable {
    var index: RepositoryIndex?
    var script = Data()
    var indexFetches = 0
    var scriptFetches = 0
    var duringScript: (@MainActor () async throws -> Void)?
    var duringIndex: (@MainActor () async throws -> Void)?
    var failIndex = false
    func fetchIndex(at url: URL) async throws -> RepositoryIndexFetchOutcome {
        indexFetches += 1
        try await duringIndex?()
        if failIndex { throw URLError(.notConnectedToInternet) }
        return .index(index!)
    }
    func fetchScript(at url: URL) async throws -> Data {
        scriptFetches += 1
        try await duringScript?()
        return script
    }
}

@MainActor
final class AutomaticSourceUpdateTests: XCTestCase {
    func testStatusClearsOnFullUninstallRemovalAndWithdrawal() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed(sources: [SourceUpdateHarness.source(), SourceUpdateHarness.source("other")])
        func status() throws {
            try h.installer.recordStatus("example-engine", in: id, version: 2, kind: "needsApproval",
                                         disclosures: [], message: "Review")
        }
        try status()
        let first = ExtensionInstaller.qualifiedID(repositoryID: id, localId: "example")
        let other = ExtensionInstaller.qualifiedID(repositoryID: id, localId: "other")
        try h.installer.uninstall(first)
        XCTAssertEqual(h.store.snapshot.updateStatuses?.count, 1)
        try h.installer.uninstall(other)
        XCTAssertTrue(h.store.snapshot.updateStatuses?.isEmpty == true)
        XCTAssertNotNil(h.store.source(first))
        try status()
        try h.installer.removeRepository(id)
        XCTAssertTrue(h.store.snapshot.updateStatuses?.isEmpty == true)
        _ = try await h.installer.addRepository(at: RepositorySigningFixture.indexURL)
        XCTAssertTrue(h.store.snapshot.updateStatuses?.isEmpty == true)
        try status()
        try h.offer(3, sources: [SourceUpdateHarness.source("replacement")])
        try await h.refresh(id)
        XCTAssertTrue(h.store.snapshot.updateStatuses?.isEmpty == true)
        XCTAssertNotNil(h.store.source(first))
    }

    func testMismatchedDeclarationFailsClosedWithoutBlockingOtherSources() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed(sources: [SourceUpdateHarness.source(), SourceUpdateHarness.source("other")])
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let registry = SourceRegistry(sources: [], defaults: defaults)
        let first = ExtensionInstaller.qualifiedID(repositoryID: id, localId: "example")
        let other = ExtensionInstaller.qualifiedID(repositoryID: id, localId: "other")
        try h.store.commit {
            $0.sources[first]?.declaration = try JSONValue(parsing: JSONSerialization.data(
                withJSONObject: SourceUpdateHarness.source(adult: "mixed")))
        }
        let registrar = ExtensionSourceRegistrar(store: h.store, lifecycle: h.registry,
            host: FixtureSourceHost(site: PortFixtures.weebCentralSite), registry: registry)
        registrar.sync(h.store.snapshot)
        XCTAssertNil(registry.source(id: first.rawValue))
        try h.installer.disable(other)
        XCTAssertNil(registry.source(id: other.rawValue))
        try h.installer.enable(other)
        XCTAssertNotNil(registry.source(id: other.rawValue))
        XCTAssertNil(registry.source(id: first.rawValue))
    }

    func testMismatchDoesNotIgnoreReaderAdultElevation() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed()
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let registry = SourceRegistry(sources: [], defaults: defaults)
        let registrar = ExtensionSourceRegistrar(store: h.store, lifecycle: h.registry,
            host: FixtureSourceHost(site: PortFixtures.weebCentralSite), registry: registry)
        let source = ExtensionInstaller.qualifiedID(repositoryID: id, localId: "example")
        XCTAssertNotNil(registry.source(id: source.rawValue))
        try h.store.commit {
            $0.sources[source]?.declaration = try JSONValue(parsing: JSONSerialization.data(
                withJSONObject: SourceUpdateHarness.source(adult: "mixed")))
        }
        XCTAssertNotNil(registry.source(id: source.rawValue))
        try h.installer.treatAsAdult(source)
        XCTAssertNil(registry.source(id: source.rawValue))
        registrar.sync(h.store.snapshot)
        XCTAssertNil(registry.source(id: source.rawValue))
    }

    func testDeclarationUpdateKeepsActiveSourceInEveryPublication() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed(sources: [SourceUpdateHarness.source(), SourceUpdateHarness.source("other")])
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let registry = SourceRegistry(sources: [], defaults: defaults)
        let registrar = ExtensionSourceRegistrar(store: h.store, lifecycle: h.registry,
            host: FixtureSourceHost(site: PortFixtures.weebCentralSite), registry: registry)
        let first = ExtensionInstaller.qualifiedID(repositoryID: id, localId: "example")
        registry.activeSourceID = first.rawValue
        let previous = try XCTUnwrap(registry.source(id: first.rawValue) as? ExtensionSource)
        var publications: [[String]] = []
        var activeIDs: [String] = []
        let sources = registry.$sources.sink { publications.append($0.map(\.id)) }
        let active = registry.$activeSourceID.sink { activeIDs.append($0) }
        defer { sources.cancel(); active.cancel(); _ = registrar }
        var updated = SourceUpdateHarness.source()
        updated["name"] = "Updated Source"
        try h.offer(2, sources: [updated, SourceUpdateHarness.source("other")])
        try await h.refresh(id)
        try await h.installer.updateBundle("example-engine", in: id)
        XCTAssertGreaterThan(publications.count, 1)
        XCTAssertTrue(publications.allSatisfy { $0.contains(first.rawValue) })
        XCTAssertTrue(activeIDs.allSatisfy { $0 == first.rawValue })
        let current = try XCTUnwrap(registry.source(id: first.rawValue) as? ExtensionSource)
        XCTAssertFalse(current === previous)
        XCTAssertNotEqual(current.declaration, previous.declaration)
        XCTAssertEqual(current.name, "Updated Source")
        XCTAssertEqual(current.script, "script-2")
    }

    func testSignedHigherVersionAppliesThroughTheScheduler() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed()
        try h.offer(2)
        let coordinator = RepositoryUpdateCoordinator(installer: h.installer, isEnabled: { true }, now: { h.clock })
        await coordinator.run(deadline: h.clock.addingTimeInterval(20))
        h.assertVersion(2, id)
        XCTAssertTrue(h.prompts.isEmpty)
    }
    func testSkipsFormat1EqualVersionMissingSourceAndSwitchOff() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed()
        let equal = await h.result(id)
        XCTAssertEqual(equal, .skipped(.notNewer))
        try h.offer(2, sources: [SourceUpdateHarness.source("other")]); try await h.refresh(id)
        let missing = await h.result(id)
        XCTAssertEqual(missing, .skipped(.sourceMissing))
        let coordinator = RepositoryUpdateCoordinator(installer: h.installer, isEnabled: { false }, now: { h.clock })
        h.transport.indexFetches = 0
        await coordinator.run(deadline: nil)
        XCTAssertEqual(h.transport.indexFetches, 0)
        h.assertVersion(1, id)
    }
    func testFormat1RepositoryIsNeverContactedAutomatically() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed(signed: false)
        try h.offer(2, signed: false)
        await RepositoryUpdateCoordinator(installer: h.installer, isEnabled: { true }).run(deadline: nil)
        XCTAssertEqual(h.transport.indexFetches, 0)
        let result = await h.result(id)
        XCTAssertEqual(result, .skipped(.notSigned))
    }
    func testUnboundOrMismatchedSigningKeyNeverApplies() async throws {
        for key in [nil, Optional(RepositorySigningFixture.encodedPublicKey(RepositorySigningFixture.otherKey))] {
            let h = SourceUpdateHarness(); defer { h.clean() }
            let id = try await h.seed(); try h.offer(2); try await h.refresh(id)
            try h.store.commit { $0.repositories[id]?.boundKey = key }
            let result = await h.result(id)
            XCTAssertEqual(result, .skipped(.notSigned))
            XCTAssertEqual(h.transport.scriptFetches, 0)
            h.assertVersion(1, id)
        }
    }
    func testSettingDefaultsOnAndHonorsExplicitOff() {
        let defaults = UserDefaults(suiteName: "AutomaticSourceUpdateTests.\(UUID().uuidString)")!
        defer { defaults.removeObject(forKey: RepositoryUpdateCoordinator.settingsKey) }
        XCTAssertTrue(RepositoryUpdateCoordinator.isEnabled(in: defaults))
        defaults.set(false, forKey: RepositoryUpdateCoordinator.settingsKey)
        XCTAssertFalse(RepositoryUpdateCoordinator.isEnabled(in: defaults))
    }
    func testKeyNoticePausesAutomaticButNotManualUpdates() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed()
        try h.offer(2); try await h.refresh(id)
        try h.store.commit { $0.repositories[id]?.rotationNotices = [KeyRotationNotice(
            oldFingerprint: "old", newFingerprint: "new", acceptedAt: h.clock, acknowledged: false)] }
        let result = await h.result(id)
        XCTAssertEqual(result, .skipped(.keyNoticePending))
        XCTAssertEqual(h.transport.scriptFetches, 0)
        try await h.installer.updateBundle("example-engine", in: id)
        h.assertVersion(2, id)
    }
    func testDisabledStaysDisabledAndAdultElevationSurvives() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed()
        let source = ExtensionInstaller.qualifiedID(repositoryID: id, localId: "example")
        try h.installer.disable(source); try h.installer.treatAsAdult(source)
        var states: [SourceLifecycleRegistry.State?] = []
        h.registry.didChange = { states.append(h.registry.state(for: source)) }
        try h.offer(2); try await h.refresh(id)
        let result = await h.result(id)
        XCTAssertEqual(result, .applied(version: 2))
        XCTAssertEqual(states, [.disabled])
        XCTAssertEqual(h.store.source(source)?.localAdultElevation, .mixed)
    }
    func testCancelledFetchDoesNotConsumeAutomaticCooldown() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed()
        let coordinator = RepositoryUpdateCoordinator(installer: h.installer, isEnabled: { true }, now: { h.clock })
        h.transport.duringIndex = {
            withUnsafeCurrentTask { $0?.cancel() }
            try Task.checkCancellation()
        }
        let check = Task { @MainActor in await coordinator.run(deadline: nil) }
        await check.value
        XCTAssertNil(h.store.repository(id)?.lastAutomaticCheckAt)
        h.transport.duringIndex = nil
        await coordinator.run(deadline: nil)
        XCTAssertEqual(h.transport.indexFetches, 2)
        XCTAssertEqual(h.store.repository(id)?.lastAutomaticCheckAt, h.clock)
    }

    func testCooldownCountsFailedAttempts() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed()
        h.transport.failIndex = true
        let coordinator = RepositoryUpdateCoordinator(installer: h.installer, isEnabled: { true }, now: { h.clock })
        await coordinator.run(deadline: nil)
        XCTAssertEqual(h.store.repository(id)?.lastAutomaticCheckAt, h.clock)
        h.clock.addTimeInterval(30)
        await coordinator.run(deadline: nil)
        XCTAssertEqual(h.transport.indexFetches, 1)
        h.clock.addTimeInterval(UpdateTuning.repositoryCheckInterval)
        await coordinator.run(deadline: nil)
        XCTAssertEqual(h.transport.indexFetches, 2)
    }
    func testBackgroundRunSkipsRepositoriesWithoutTimeLeft() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        _ = try await h.seed()
        let coordinator = RepositoryUpdateCoordinator(installer: h.installer, isEnabled: { true }, now: { h.clock })
        await coordinator.run(deadline: h.clock.addingTimeInterval(4))
        XCTAssertEqual(h.transport.indexFetches, 0)
        let cancelled = Task { @MainActor in await coordinator.run(deadline: nil) }
        cancelled.cancel(); await cancelled.value
        XCTAssertEqual(h.transport.indexFetches, 0)
    }
    func testUpdateIsNoLongerOfferedAfterItApplies() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed(); try h.offer(2); try await h.refresh(id)
        _ = await h.result(id)
        XCTAssertNil(h.installer.listings[id]?.availableUpdates["example-engine"])
    }
    func testBusyAutomaticSkipsAndManualReportsBusy() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed(); try h.offer(2); try await h.refresh(id)
        h.transport.duringScript = {
            let result = await h.result(id)
            XCTAssertEqual(result, .skipped(.busy))
            do { try await h.installer.refresh(id); XCTFail("must refuse concurrent tap") }
            catch { XCTAssertEqual(error as? ExtensionInstallError, .operationInProgress) }
        }
        _ = await h.result(id)
        h.assertVersion(2, id)
    }
    func testFailureReasonsArePlainSentences() {
        XCTAssertEqual(RepositoryUpdateCoordinator.failureMessage(for: URLError(.notConnectedToInternet)),
                       "The repository could not be reached. Try again later.")
        XCTAssertEqual(RepositoryUpdateCoordinator.failureMessage(for: ExtensionInstallError.scriptDigestMismatch(expected: "secret", actual: "raw")),
                       "The downloaded engine did not match the repository. The installed version was kept.")
        XCTAssertEqual(RepositoryUpdateCoordinator.failureMessage(for: SourceUpdateHarness.EraserError()),
                       "The update could not be completed. The installed version was kept.")
    }
}

extension SourceUpdateHarness { struct EraserError: Error {} }
