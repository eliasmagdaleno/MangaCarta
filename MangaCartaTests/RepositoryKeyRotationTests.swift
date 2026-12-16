import XCTest
@testable import MangaCarta

@MainActor
final class RepositoryKeyRotationTests: XCTestCase {
    typealias Fixture = RepositorySigningFixture

    func testOneStepRotationMovesPinAndNoticeInOneCommit() async throws {
        let harness = try TrustHarness()
        defer { harness.clean() }
        harness.offer(try RepositoryTrustTests.signed(key: Fixture.oldKey))
        var asks = 0
        let installer = harness.installer { _ in asks += 1; return true }
        let record = try await installer.addRepository(at: Fixture.indexURL)
        harness.offer(try RepositoryTrustTests.signed(sequence: 8, rotations: [Fixture.rotationEntry()]))
        _ = try await installer.refresh(record.id)
        let saved = try XCTUnwrap(RepositoryStore(directory: harness.directory).repository(record.id))
        XCTAssertEqual(saved.boundKey, Fixture.encodedPublicKey(Fixture.newKey))
        XCTAssertEqual(saved.lastSequence, 8)
        let notice = try XCTUnwrap(saved.rotationNotices?.first)
        XCTAssertEqual(notice.oldFingerprint, "56475aa75463474c0285df5dbf2bcab73da651358839e9b77481b2eab107708c")
        XCTAssertEqual(notice.newFingerprint, "24f6ed6acbfe1009c030d7ca567c33ca4830911498236b5561a6c82abec5de28")
        XCTAssertFalse(notice.acknowledged)
        XCTAssertLessThan(abs(notice.acceptedAt.timeIntervalSinceNow), 10)
        XCTAssertEqual(asks, 1)
    }

    func testRotationSaveFailureKeepsOldPin() async throws {
        let harness = try TrustHarness()
        defer { harness.clean() }
        harness.offer(try RepositoryTrustTests.signed(key: Fixture.oldKey))
        let installer = harness.installer()
        let record = try await installer.addRepository(at: Fixture.indexURL)
        let listing = installer.listings[record.id]
        let file = harness.directory.appendingPathComponent("repositories.json")
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        harness.offer(try RepositoryTrustTests.signed(sequence: 8, rotations: [Fixture.rotationEntry()]))
        do { _ = try await installer.refresh(record.id); XCTFail("save should fail") } catch {}
        XCTAssertEqual(harness.store.repository(record.id), record)
        XCTAssertEqual(installer.listings[record.id], listing)
    }

    func testUnsignedConflictingBackwardAndTwoHopRotationsAreRefused() async throws {
        let harness = try TrustHarness()
        defer { harness.clean() }
        harness.offer(try RepositoryTrustTests.signed(key: Fixture.oldKey))
        let installer = harness.installer()
        let record = try await installer.addRepository(at: Fixture.indexURL)
        harness.offer(try RepositoryTrustTests.signed(sequence: 6, rotations: [Fixture.rotationEntry()]))
        await harness.expect(.trust(.olderThanAccepted)) { _ = try await installer.refresh(record.id) }
        harness.offer(try harness.unsigned())
        await harness.expect(.trust(.signatureRequired)) { _ = try await installer.refresh(record.id) }
        for entries in [
            [try Fixture.rotationEntry(from: Fixture.otherKey)],
            [try Fixture.rotationEntry(from: Fixture.oldKey, to: Fixture.otherKey),
             try Fixture.rotationEntry(from: Fixture.otherKey)]
        ] {
            do {
                harness.offer(try RepositoryTrustTests.signed(rotations: entries))
                _ = try await installer.refresh(record.id)
                XCTFail("accepted conflicting or two-hop rotation")
            } catch {}
        }
        XCTAssertEqual(harness.store.repository(record.id), record)
    }

    func testOldKeyIndexAfterRotationIsRefused() async throws {
        let harness = try TrustHarness()
        defer { harness.clean() }
        harness.offer(try RepositoryTrustTests.signed(key: Fixture.oldKey))
        let installer = harness.installer()
        let record = try await installer.addRepository(at: Fixture.indexURL)
        harness.offer(try RepositoryTrustTests.signed(sequence: 8, rotations: [Fixture.rotationEntry()]))
        _ = try await installer.refresh(record.id)
        harness.offer(try RepositoryTrustTests.signed(key: Fixture.oldKey, sequence: 9))
        await harness.expect(.trust(.unexpectedKey)) { _ = try await installer.refresh(record.id) }
        XCTAssertEqual(harness.store.repository(record.id)?.boundKey, Fixture.encodedPublicKey(Fixture.newKey))
    }

    func testRotationNoticeSurvivesRelaunchUntilAcknowledged() async throws {
        let harness = try TrustHarness()
        defer { harness.clean() }
        harness.offer(try RepositoryTrustTests.signed(key: Fixture.oldKey))
        let installer = harness.installer()
        let record = try await installer.addRepository(at: Fixture.indexURL)
        harness.offer(try RepositoryTrustTests.signed(sequence: 8, rotations: [Fixture.rotationEntry()]))
        _ = try await installer.refresh(record.id)
        let reloaded = RepositoryStore(directory: harness.directory)
        XCTAssertEqual(reloaded.repository(record.id)?.rotationNotices?.first?.acknowledged, false)
        let resumed = ExtensionInstaller(store: reloaded, registry: SourceLifecycleRegistry(),
                                        transport: harness.transport, dataEraser: TrustHarness.Eraser(),
                                        acknowledgeAdult: { _ in true })
        try resumed.acknowledgeKeyRotation(record.id)
        XCTAssertEqual(RepositoryStore(directory: harness.directory).repository(record.id)?
            .rotationNotices?.first?.acknowledged, true)
    }

    func testSharedVectorBytesSignatureAndFingerprints() throws {
        let vector = try Fixture.rotationVector()
        let old = try XCTUnwrap(RepositoryPublicKey(encoded: vector.oldPublicKey))
        let new = try XCTUnwrap(RepositoryPublicKey(encoded: vector.newPublicKey))
        let statement = RepositoryRotationStatement(previousKey: old, replacement: new,
                                                    reason: "planned \"rotation\" \\ a/b\té 新\u{1}")
        XCTAssertEqual(statement.signedPayload, vector.payload)
        XCTAssertEqual(old.fingerprint, vector.oldFingerprint)
        XCTAssertEqual(new.fingerprint, vector.newFingerprint)
        XCTAssertTrue(old.verifies(try XCTUnwrap(RepositorySignature(encoded: vector.signature)), over: vector.payload))
    }

    func testPayloadSignedWithOtherOrderSpacingOrEscapesIsRefused() throws {
        let old = Fixture.encodedPublicKey(Fixture.oldKey)
        let new = Fixture.encodedPublicKey(Fixture.newKey)
        for payload in [
            "{\"replacement\":\"\(new)\",\"publicKey\":\"\(old)\",\"reason\":\"planned rotation\"}",
            "{\"publicKey\": \"\(old)\",\"replacement\":\"\(new)\",\"reason\":\"planned rotation\"}",
            "{\"publicKey\":\"\(old)\",\"replacement\":\"\(new)\",\"reason\":\"planned \\u0072otation\"}"
        ] {
            var root = Fixture.format2Root()
            var entry = try Fixture.rotationEntry()
            entry["signature"] = Fixture.base64url(try Fixture.oldKey.signature(for: Data(payload.utf8)))
            root["previousKeys"] = [entry]
            let bytes = try Fixture.data(root)
            guard case .failure(.invalidRotation) = RepositoryIndexVerifier.verify(
                document: bytes, signature: try Fixture.sign(bytes)) else {
                return XCTFail("accepted a noncanonical payload")
            }
        }
    }
}
