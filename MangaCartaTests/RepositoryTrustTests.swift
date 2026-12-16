import CryptoKit
import XCTest
@testable import MangaCarta

@MainActor
final class RepositoryTrustTests: XCTestCase {
    typealias Fixture = RepositorySigningFixture

    static func signed(key: Curve25519.Signing.PrivateKey = Fixture.newKey,
                       sequence: Int = 7, rotations: [[String: Any]] = []) throws -> RepositoryIndex {
        var root = Fixture.format2Root()
        root["publicKey"] = Fixture.encodedPublicKey(key)
        root["sequence"] = sequence
        root["previousKeys"] = rotations
        let bytes = try Fixture.data(root)
        let verified = try RepositoryIndexVerifier.verify(document: bytes,
                                                         signature: Fixture.sign(bytes, with: key)).get()
        return try RepositoryIndexValidator.validate(verified: verified, indexURL: Fixture.indexURL).get()
    }

    static func record(key: Curve25519.Signing.PrivateKey? = nil,
                       state: RepositoryRecord.State = .active) -> RepositoryRecord {
        RepositoryRecord(id: UUID(), indexURL: Fixture.indexURL, name: "Repository", addedAt: Date(),
                         state: state, format: key == nil ? 1 : 2,
                         boundKey: key.map(Fixture.encodedPublicKey))
    }

    func testTrustDecisionTable() throws {
        let old = try XCTUnwrap(RepositoryPublicKey(encoded: Fixture.encodedPublicKey(Fixture.oldKey)))
        let current = try Self.signed(key: Fixture.oldKey).signing
        let replacement = try Self.signed().signing
        let rotation = try Self.signed(rotations: [Fixture.rotationEntry()]).signing
        let bound = Self.record(key: Fixture.oldKey)
        let unsigned = Self.record()
        let removed = Self.record(key: Fixture.oldKey, state: .removed)
        let rows: [(RepositoryRecord?, RepositoryIndexSigning?, RepositoryTrustGesture, RepositoryTrustDecision)] = [
            (nil, nil, .add, .acceptUnsigned),
            (unsigned, nil, .refresh, .acceptUnsigned),
            (nil, replacement, .add, .ask(.firstAdd)),
            (unsigned, replacement, .refresh, .ask(.upgradeFromUnsigned)),
            (unsigned, replacement, .changeURL(sameAddress: false), .ask(.upgradeFromUnsigned)),
            (bound, nil, .refresh, .refuse(.signatureRequired)),
            (bound, nil, .changeURL(sameAddress: false), .refuse(.signatureRequired)),
            (removed, nil, .add, .refuse(.signatureRequired)),
            (bound, current, .refresh, .accept),
            (bound, rotation, .refresh, .rotate(from: old)),
            (bound, replacement, .refresh, .refuse(.unexpectedKey)),
            (bound, replacement, .changeURL(sameAddress: true), .refuse(.unexpectedKey)),
            (bound, replacement, .changeURL(sameAddress: false),
             .ask(.changedAddress(previousFingerprint: old.fingerprint))),
            (removed, replacement, .add, .ask(.reAdded(previousFingerprint: old.fingerprint)))
        ]
        for (offset, row) in rows.enumerated() {
            XCTAssertEqual(RepositoryTrustPolicy.decide(record: row.0, signing: row.1,
                                                        gesture: row.2, repositories: []), row.3, "row \(offset)")
        }
    }

    func testFirstAddPersistsNothingUntilTrusted() async throws {
        let harness = try TrustHarness()
        defer { harness.clean() }
        let index = try Self.signed()
        let swapped = try Self.signed(key: Fixture.otherKey)
        harness.offer(index)
        let installer = harness.installer { request in
            XCTAssertEqual(request.repositoryName, index.name)
            XCTAssertEqual(request.url, Fixture.indexURL)
            XCTAssertEqual(request.key, index.signing?.key)
            XCTAssertEqual(request.reason, .firstAdd)
            XCTAssertTrue(harness.store.repositories.isEmpty)
            XCTAssertFalse(FileManager.default.fileExists(atPath: harness.directory.appendingPathComponent("repositories.json").path))
            harness.offer(swapped)
            return true
        }
        let record = try await installer.addRepository(at: Fixture.indexURL)
        XCTAssertEqual(record.boundKey, index.signing?.key.encoded)
        XCTAssertEqual(record.lastSequence, 7)
        XCTAssertEqual(record.format, 2)
        XCTAssertEqual(installer.listings[record.id]?.index, index)
        XCTAssertEqual(harness.transport.indexFetches, [Fixture.indexURL])
        XCTAssertEqual(RepositoryStore(directory: harness.directory).repository(record.id), record)
    }

    func testDeclinePersistsNothing() async throws {
        let harness = try TrustHarness()
        defer { harness.clean() }
        harness.offer(try Self.signed())
        let installer = harness.installer { _ in false }
        await harness.expect(.trustDeclined) { _ = try await installer.addRepository(at: Fixture.indexURL) }
        XCTAssertTrue(harness.store.repositories.isEmpty)
        XCTAssertTrue(installer.listings.isEmpty)
    }

    func testDefaultTrustHandlerDeclines() async throws {
        let harness = try TrustHarness()
        defer { harness.clean() }
        harness.offer(try Self.signed())
        let installer = ExtensionInstaller(store: harness.store, registry: SourceLifecycleRegistry(),
                                          transport: harness.transport, dataEraser: TrustHarness.Eraser(),
                                          acknowledgeAdult: { _ in true })
        await harness.expect(.trustDeclined) { _ = try await installer.addRepository(at: Fixture.indexURL) }
        XCTAssertTrue(harness.store.repositories.isEmpty)
    }

    func testFormat1RepositoryAsksBeforeBindingAndDeclineKeepsListingScriptsAndUUID() async throws {
        let harness = try TrustHarness()
        defer { harness.clean() }
        harness.offer(try harness.unsigned())
        var asks = 0
        let installer = harness.installer { request in
            asks += 1
            XCTAssertEqual(request.reason, .upgradeFromUnsigned)
            return false
        }
        let record = try await installer.addRepository(at: Fixture.indexURL)
        let oldListing = installer.listings[record.id]
        let script = Data("retained script".utf8)
        try harness.store.writeScript(script, for: "example-engine", in: record.id)
        harness.offer(try Self.signed())
        await harness.expect(.trustDeclined) { _ = try await installer.refresh(record.id) }
        XCTAssertEqual(asks, 1)
        XCTAssertEqual(harness.store.repository(record.id), record)
        XCTAssertEqual(installer.listings[record.id], oldListing)
        XCTAssertEqual(harness.store.scriptData(for: "example-engine", in: record.id), script)
    }

    func testBoundRepositoryRefusesFormat1OnRefreshChangeURLAndReAdd() async throws {
        let harness = try TrustHarness()
        defer { harness.clean() }
        harness.offer(try Self.signed())
        let installer = harness.installer()
        let record = try await installer.addRepository(at: Fixture.indexURL)
        harness.offer(try harness.unsigned())
        harness.offer(try harness.unsigned(), at: harness.otherURL)
        await harness.expect(.trust(.signatureRequired)) { _ = try await installer.refresh(record.id) }
        await harness.expect(.trust(.signatureRequired)) {
            _ = try await installer.changeRepositoryURL(record.id, to: harness.otherURL)
        }
        try installer.removeRepository(record.id)
        await harness.expect(.trust(.signatureRequired)) { _ = try await installer.addRepository(at: Fixture.indexURL) }
        await harness.expect(.trust(.signatureRequired)) {
            _ = try await installer.addRepository(at: Fixture.indexURL, reconnectRemoved: false)
        }
    }

    func testRemovedRepositoryKeepsItsBoundKey() async throws {
        let harness = try TrustHarness()
        defer { harness.clean() }
        harness.offer(try Self.signed())
        let installer = harness.installer()
        let record = try await installer.addRepository(at: Fixture.indexURL)
        try installer.removeRepository(record.id)
        XCTAssertEqual(harness.store.repository(record.id)?.boundKey, record.boundKey)
        XCTAssertEqual(RepositoryStore(directory: harness.directory).repository(record.id)?.boundKey, record.boundKey)
        harness.offer(try Self.signed(key: Fixture.otherKey, sequence: 1))
        var asks = 0
        let fingerprint = try XCTUnwrap(RepositoryPublicKey(encoded: try XCTUnwrap(record.boundKey))).fingerprint
        let reconnecting = harness.installer { request in
            asks += 1
            XCTAssertEqual(request.reason, .reAdded(previousFingerprint: fingerprint))
            return true
        }
        let readded = try await reconnecting.addRepository(at: Fixture.indexURL)
        XCTAssertEqual(readded.id, record.id)
        XCTAssertEqual(readded.lastSequence, 1)
        XCTAssertEqual(asks, 1)
    }

    func testDifferentKeyAtBoundURLIsRefusedWithoutAsking() async throws {
        try await assertKeySwap(change: false)
    }

    func testChangeURLToSameAddressIsNotATrustPrompt() async throws {
        try await assertKeySwap(change: true)
    }

    private func assertKeySwap(change: Bool) async throws {
        let harness = try TrustHarness()
        defer { harness.clean() }
        harness.offer(try Self.signed())
        var asks = 0
        let installer = harness.installer { _ in asks += 1; return true }
        let record = try await installer.addRepository(at: Fixture.indexURL)
        harness.offer(try Self.signed(key: Fixture.otherKey))
        await harness.expect(.trust(.unexpectedKey)) {
            if change {
                _ = try await installer.changeRepositoryURL(record.id, to: Fixture.indexURL)
            } else {
                _ = try await installer.refresh(record.id)
            }
        }
        XCTAssertEqual(asks, 1)
        XCTAssertEqual(harness.store.repository(record.id), record)
    }

    func testChangeURLToNewAddressWithNewKeyAsks() async throws {
        let harness = try TrustHarness()
        defer { harness.clean() }
        harness.offer(try Self.signed())
        var requests: [RepositoryTrustRequest] = []
        let installer = harness.installer { requests.append($0); return true }
        let record = try await installer.addRepository(at: Fixture.indexURL)
        harness.offer(try Self.signed(key: Fixture.otherKey, sequence: 1), at: harness.otherURL)
        _ = try await installer.changeRepositoryURL(record.id, to: harness.otherURL)
        XCTAssertEqual(requests.last?.reason, .changedAddress(previousFingerprint: requests[0].key.fingerprint))
        XCTAssertEqual(requests.last?.url, harness.otherURL)
        XCTAssertEqual(harness.store.repository(record.id)?.lastSequence, 1)
        XCTAssertEqual(harness.store.repository(record.id)?.indexURL, harness.otherURL)
    }

    func testKeyBoundToAnotherRepositoryIsRefused() async throws {
        let harness = try TrustHarness()
        defer { harness.clean() }
        harness.offer(try Self.signed())
        harness.offer(try Self.signed(), at: harness.otherURL)
        var asks = 0
        let installer = harness.installer { _ in asks += 1; return true }
        let record = try await installer.addRepository(at: Fixture.indexURL)
        await harness.expect(.trust(.keyInUse(repositoryID: record.id, url: record.indexURL))) {
            _ = try await installer.addRepository(at: harness.otherURL)
        }
        XCTAssertEqual(asks, 1)
        XCTAssertEqual(harness.store.repositories.count, 1)
    }

    func testReconnectingAnOldIdentityCannotDuplicateAnActiveKey() async throws {
        let harness = try TrustHarness()
        defer { harness.clean() }
        harness.offer(try Self.signed())
        harness.offer(try Self.signed(), at: harness.otherURL)
        let installer = harness.installer()
        let original = try await installer.addRepository(at: Fixture.indexURL)
        try installer.removeRepository(original.id)
        let replacement = try await installer.addRepository(at: Fixture.indexURL, reconnectRemoved: false)
        _ = try await installer.changeRepositoryURL(replacement.id, to: harness.otherURL)
        await harness.expect(.trust(.keyInUse(repositoryID: replacement.id, url: harness.otherURL))) {
            _ = try await installer.addRepository(at: Fixture.indexURL)
        }
        XCTAssertEqual(harness.store.repository(original.id)?.state, .removed)
        XCTAssertEqual(harness.store.repositories.filter { $0.state == .active }.count, 1)
    }

    func testOlderSequenceIsRefusedAndEqualIsAccepted() async throws {
        let harness = try TrustHarness()
        defer { harness.clean() }
        harness.offer(try Self.signed())
        let installer = harness.installer()
        let record = try await installer.addRepository(at: Fixture.indexURL)
        _ = try await installer.refresh(record.id)
        let listing = installer.listings[record.id]
        harness.offer(try Self.signed(sequence: 6))
        await harness.expect(.trust(.olderThanAccepted)) { _ = try await installer.refresh(record.id) }
        XCTAssertEqual(installer.listings[record.id], listing)
        XCTAssertEqual(harness.store.repository(record.id)?.lastSequence, 7)
    }

    func testRecordChangedWhileSheetIsOpenAbandonsTheTrust() async throws {
        for change in 0..<3 {
            let harness = try TrustHarness()
            defer { harness.clean() }
            harness.offer(try harness.unsigned())
            let initial = harness.installer()
            let record = try await initial.addRepository(at: Fixture.indexURL)
            let installer = harness.installer { _ in
                do { try harness.store.commit { snapshot in
                    switch change {
                    case 0: snapshot.repositories[record.id]?.state = .removed
                    case 1: snapshot.repositories[record.id]?.boundKey = Fixture.encodedPublicKey(Fixture.otherKey)
                    default: snapshot.repositories[record.id] = nil
                    }
                } } catch { XCTFail("fixture mutation failed: \(error)"); return false }
                return true
            }
            harness.offer(try Self.signed())
            do { _ = try await installer.refresh(record.id); XCTFail("accepted a changed record") } catch {}
            XCTAssertNotEqual(harness.store.repository(record.id)?.boundKey, Fixture.encodedPublicKey(Fixture.newKey))
            XCTAssertTrue(installer.listings.isEmpty)
        }
    }

    func testRepositoryAddedWhileFirstTrustSheetIsOpenIsNotOverwritten() async throws {
        let harness = try TrustHarness()
        defer { harness.clean() }
        harness.offer(try Self.signed())
        let concurrent = Self.record()
        let installer = harness.installer { _ in
            do { try harness.store.commit { $0.repositories[concurrent.id] = concurrent } }
            catch { XCTFail("fixture mutation failed: \(error)"); return false }
            return true
        }
        await harness.expect(.trustDeclined) { _ = try await installer.addRepository(at: Fixture.indexURL) }
        XCTAssertEqual(harness.store.repositories, [concurrent])
        XCTAssertTrue(installer.listings.isEmpty)
    }

    func testKeyClaimedWhileTrustSheetIsOpenIsRefused() async throws {
        let harness = try TrustHarness()
        defer { harness.clean() }
        harness.offer(try Self.signed())
        var concurrent = Self.record(key: Fixture.newKey)
        concurrent.indexURL = harness.otherURL
        let installer = harness.installer { _ in
            do { try harness.store.commit { $0.repositories[concurrent.id] = concurrent } }
            catch { XCTFail("fixture mutation failed: \(error)"); return false }
            return true
        }
        await harness.expect(.trust(.keyInUse(repositoryID: concurrent.id, url: concurrent.indexURL))) {
            _ = try await installer.addRepository(at: Fixture.indexURL)
        }
        XCTAssertEqual(harness.store.repositories, [concurrent])
        XCTAssertTrue(installer.listings.isEmpty)
    }
}

@MainActor
final class TrustHarness {
    struct Eraser: SourceDataErasing { func eraseData(for id: QualifiedSourceID) async throws {} }
    let directory: URL
    let store: RepositoryStore
    let transport = FakeRepositoryTransport()
    let otherURL = URL(string: "https://other.example/index.json")!

    init() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = RepositoryStore(directory: directory)
    }

    func clean() { try? FileManager.default.removeItem(at: directory) }

    func installer(confirm: @escaping (RepositoryTrustRequest) async -> Bool = { _ in true }) -> ExtensionInstaller {
        ExtensionInstaller(store: store, registry: SourceLifecycleRegistry(), transport: transport,
                           dataEraser: Eraser(), acknowledgeAdult: { _ in true }, confirmTrust: confirm)
    }

    func offer(_ index: RepositoryIndex, at url: URL = RepositorySigningFixture.indexURL) {
        transport.indexes[url] = .index(index)
    }

    func unsigned() throws -> RepositoryIndex {
        try RepositoryIndexValidator.validate(json: RepositorySigningFixture.data(RepositorySigningFixture.format1Root()),
                                              indexURL: RepositorySigningFixture.indexURL).get()
    }

    func expect(_ expected: ExtensionInstallError, operation: () async throws -> Void,
                file: StaticString = #filePath, line: UInt = #line) async {
        do { try await operation(); XCTFail("expected \(expected)", file: file, line: line) }
        catch { XCTAssertEqual(error as? ExtensionInstallError, expected, file: file, line: line) }
    }
}
