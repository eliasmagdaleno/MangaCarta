import CryptoKit
import DeviceCheck
import Foundation
import XCTest
@testable import Etoki

@MainActor
final class AnalyticsAppAttestTests: XCTestCase {
    func testExactWorkerWireBytesAndV1FallbackAfterConflict() async throws {
        let f = fixture()
        f.transport.signedResult = .attestationRejected
        await f.uploader.drainIfDue()

        let install = f.install.uuidString.lowercased()
        let challenge = try XCTUnwrap(f.transport.challenge)
        let wrapper = try XCTUnwrap(f.transport.wrappers.first)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: wrapper) as? [String: Any])
        let body = Data(try XCTUnwrap(json["body"] as? String).utf8)
        let batch = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let events = try XCTUnwrap(batch["events"] as? [[String: Any]])

        XCTAssertEqual(f.transport.challengeInstalls, [install])
        XCTAssertEqual(f.transport.registration, [
            "install": install, "key": f.service.key, "attestation": f.service.attestation.base64EncodedString()
        ])
        XCTAssertEqual(f.service.attestationHashes, [Data(SHA256.hash(data: challenge + Data(install.utf8)))])
        XCTAssertEqual(f.service.assertionHashes, [Data(SHA256.hash(data: body))])
        XCTAssertEqual(Set(json.keys), ["v", "install", "key", "assertion", "body"])
        XCTAssertEqual(json["v"] as? Int, 2)
        XCTAssertEqual(batch["v"] as? Int, 1)
        XCTAssertEqual(json["install"] as? String, install)
        XCTAssertEqual(events.compactMap { ($0["install"] as? String)?.lowercased() }, [install])
        try assertWorkerBase64(json["key"], equals: Data(repeating: 255, count: 32), cap: 32)
        try assertWorkerBase64(json["assertion"], equals: f.service.assertion, cap: 1_024)
        try assertWorkerBase64(f.transport.registration["attestation"], equals: f.service.attestation, cap: 16_384)
        XCTAssertLessThanOrEqual(wrapper.count, 131_072)
        XCTAssertLessThanOrEqual(body.count, 65_536)
        XCTAssertEqual(f.transport.batches, [body])
        XCTAssertTrue(f.buffer.events.isEmpty)
        XCTAssertNil(f.buffer.appAttestKeys.record(for: f.install))
    }

    func testStoredAttestedKeySurvivesRelaunchAndSkipsRegistration() async throws {
        let f = fixture()
        await f.uploader.drainIfDue()
        let reloaded = AppAttestKeyStore(directory: f.buffer.directoryURL)
        let record = try XCTUnwrap(reloaded.record(for: f.install))
        XCTAssertTrue(record.attested)
        XCTAssertEqual(record.key, f.service.key)
        f.advanceAndRecord()
        await f.makeUploader().drainIfDue()
        XCTAssertEqual(f.service.generated, 1)
        XCTAssertEqual(f.service.attestationHashes.count, 1)
        XCTAssertEqual(f.transport.wrappers.count, 2)
        XCTAssertTrue(f.transport.batches.isEmpty)
    }

    func testStaleInstallGetsANewKey() async {
        let f = fixture()
        XCTAssertTrue(f.buffer.appAttestKeys.save(.init(install: UUID(), key: "stale", attested: true)))
        await f.uploader.drainIfDue()
        XCTAssertEqual(f.service.generated, 1)
        XCTAssertEqual(f.service.assertionKeys, [f.service.key])
        XCTAssertEqual(f.buffer.appAttestKeys.record(for: f.install)?.key, f.service.key)
    }

    func testResetErasesKey() async {
        let f = fixture()
        await f.uploader.drainIfDue()
        XCTAssertNotNil(f.buffer.appAttestKeys.record(for: f.install))
        f.recorder.resetAnalyticsID()
        XCTAssertNil(f.buffer.appAttestKeys.record(for: f.install))
        f.advanceAndRecord()
        await f.uploader.drainIfDue()
        XCTAssertEqual(f.service.generated, 2)
        XCTAssertNotEqual(f.recorder.installID, f.install)
    }

    func testOptOutErasesKey() async {
        let f = fixture()
        await f.uploader.drainIfDue()
        XCTAssertNotNil(f.buffer.appAttestKeys.record(for: f.install))
        f.consent.decline()
        XCTAssertNil(f.buffer.appAttestKeys.record(for: f.install))
        XCTAssertEqual(f.buffer.pendingDeletes.map(\.install), [f.install])
    }

    func testDeleteMyDataErasesKey() async {
        let f = fixture()
        await f.uploader.drainIfDue()
        XCTAssertNotNil(f.buffer.appAttestKeys.record(for: f.install))
        f.recorder.deleteMyData()
        XCTAssertNil(f.buffer.appAttestKeys.record(for: f.install))
        XCTAssertEqual(f.buffer.pendingDeletes.map(\.install), [f.install])
    }

    func testConsentRecheckedAtEveryAttestationStage() async {
        for stage in Stage.allCases {
            let f = fixture()
            let optOut = { [consent = f.consent] in consent.decline() }
            switch stage {
            case .generate: f.service.onGenerate = optOut
            case .challenge: f.transport.onChallenge = optOut
            case .attest: f.service.onAttest = optOut
            case .register: f.transport.onRegister = optOut
            case .assert: f.service.onAssertion = optOut
            case .send: f.transport.onSignedBatch = optOut
            }
            f.transport.signedResult = .attestationRejected
            await f.uploader.drainIfDue()
            XCTAssertTrue(f.transport.batches.isEmpty, "\(stage)")
            XCTAssertEqual(f.transport.wrappers.count, stage == .send ? 1 : 0, "\(stage)")
            XCTAssertEqual(f.transport.registration.isEmpty, stage.rawValue < Stage.register.rawValue, "\(stage)")
            XCTAssertEqual(f.service.attestationHashes.isEmpty, stage.rawValue < Stage.attest.rawValue, "\(stage)")
            XCTAssertEqual(f.transport.challengeInstalls.isEmpty, stage == .generate, "\(stage)")
            XCTAssertEqual(f.service.assertionHashes.isEmpty, stage.rawValue < Stage.assert.rawValue, "\(stage)")
            XCTAssertNil(f.buffer.appAttestKeys.record(for: f.install), "\(stage)")
        }
    }

    func testUnsupportedDeviceUsesV1WithoutGeneratingKey() async {
        let f = fixture()
        f.service.isSupported = false
        await f.uploader.drainIfDue()
        XCTAssertTrue(f.transport.wrappers.isEmpty)
        XCTAssertEqual(f.service.generated, 0)
        XCTAssertEqual(f.transport.batches.count, 1)
    }

    func testUnavailableChallengeUsesV1() async {
        let f = fixture()
        f.transport.challenge = nil
        await f.uploader.drainIfDue()
        XCTAssertTrue(f.service.attestationHashes.isEmpty)
        XCTAssertEqual(f.transport.batches.count, 1)
    }

    func testServerUnavailableKeepsKeyAndRetriesOnLaterDrain() async {
        let f = fixture()
        f.service.attestationError = DCError(.serverUnavailable)
        await f.uploader.drainIfDue()
        XCTAssertEqual(f.transport.batches.count, 1)
        XCTAssertEqual(f.buffer.appAttestKeys.record(for: f.install)?.attested, false)
        f.service.attestationError = nil
        f.advanceAndRecord()
        await f.uploader.drainIfDue()
        XCTAssertEqual(f.service.generated, 1)
        XCTAssertEqual(f.transport.wrappers.count, 1)
    }

    func testOtherDeviceCheckErrorDiscardsKey() async {
        let f = fixture()
        f.service.attestationError = DCError(.invalidKey)
        await f.uploader.drainIfDue()
        XCTAssertEqual(f.transport.batches.count, 1)
        XCTAssertNil(f.buffer.appAttestKeys.record(for: f.install))
    }

    func testAssertionErrorFallsBackAndDiscardsKey() async {
        let f = fixture()
        f.service.assertionError = DCError(.invalidKey)
        await f.uploader.drainIfDue()
        XCTAssertTrue(f.transport.wrappers.isEmpty)
        XCTAssertEqual(f.transport.batches.count, 1)
        XCTAssertNil(f.buffer.appAttestKeys.record(for: f.install))
    }

    func testRegistration400DiscardsKeyAndDoesNotRemintInSameDrain() async {
        let f = fixture()
        for _ in 0..<AnalyticsUploader.batchSize { f.recorder.searchUsed() }
        f.transport.registrationStatus = 400
        await f.uploader.drainIfDue()
        XCTAssertEqual(f.service.generated, 1)
        XCTAssertEqual(f.transport.batches.count, 2)
        XCTAssertNil(f.buffer.appAttestKeys.record(for: f.install))
        f.advanceAndRecord()
        f.transport.registrationStatus = 204
        await f.uploader.drainIfDue()
        XCTAssertEqual(f.service.generated, 2)
        XCTAssertEqual(f.transport.wrappers.count, 1)
    }

    func testSignedRetryBacksOffAndRetainsEventsAndKey() async {
        let f = fixture()
        f.transport.signedResult = .retry
        await f.uploader.drainIfDue()
        XCTAssertEqual(f.buffer.events.count, 1)
        XCTAssertEqual(f.buffer.appAttestKeys.record(for: f.install)?.attested, true)
        f.clock.now += AnalyticsUploader.minimumInterval - 1
        await f.uploader.drainIfDue()
        XCTAssertEqual(f.transport.wrappers.count, 1)
        f.clock.now += 1
        f.transport.signedResult = .accepted
        await f.uploader.drainIfDue()
        XCTAssertEqual(f.transport.wrappers.count, 2)
        XCTAssertTrue(f.transport.batches.isEmpty)
        XCTAssertTrue(f.buffer.events.isEmpty)
        XCTAssertEqual(f.service.generated, 1)
    }

    func testOversizedAssertionUsesV1() async {
        let f = fixture()
        f.service.assertion = Data(repeating: 0, count: 1_025)
        await f.uploader.drainIfDue()
        XCTAssertTrue(f.transport.wrappers.isEmpty)
        XCTAssertEqual(f.transport.batches.count, 1)
    }

    func testMixedInstallBatchUsesV1() async {
        let f = fixture()
        f.buffer.append(.init(install: UUID(), date: f.clock.now, app: "test", event: .searchUsed))
        await f.uploader.drainIfDue()
        XCTAssertEqual(f.service.generated, 0)
        XCTAssertTrue(f.transport.wrappers.isEmpty)
        XCTAssertEqual(f.transport.batches.count, 1)
    }

    private func fixture() -> Fixture {
        Fixture(defaults: makeTestDefaults("analytics-attest"), directory: makeTestDirectory("analytics-attest"))
    }

    private func assertWorkerBase64(_ value: Any?, equals bytes: Data, cap: Int) throws {
        let wire = try XCTUnwrap(value as? String)
        let decoded = try XCTUnwrap(Data(base64Encoded: wire))
        XCTAssertEqual(decoded, bytes)
        XCTAssertEqual(decoded.base64EncodedString(), wire)
        XCTAssertLessThanOrEqual(decoded.count, cap)
    }

    private enum Stage: Int, CaseIterable { case generate, challenge, attest, register, assert, send }

    private final class Clock {
        var now = Date(timeIntervalSince1970: 1_800_000_000)
    }

    @MainActor
    private final class Fixture {
        let defaults: UserDefaults
        let buffer: AnalyticsEventBuffer
        let service = Service()
        let transport = Transport()
        let clock = Clock()
        let install: UUID
        let consent: AnalyticsConsentStore
        let recorder: AnalyticsRecorder
        lazy var uploader = makeUploader()

        init(defaults: UserDefaults, directory: URL) {
            self.defaults = defaults
            buffer = AnalyticsEventBuffer(directory: directory)
            install = buffer.mintInstallIDIfNeeded()
            consent = AnalyticsConsentStore(defaults: defaults)
            recorder = AnalyticsRecorder(consent: consent, buffer: buffer,
                                         works: WorkStore(directory: buffer.directoryURL),
                                         source: { _ in nil }, defaults: defaults,
                                         now: { [clock] in clock.now }, appVersion: "test \"escaped\"")
            consent.accept()
        }

        func makeUploader() -> AnalyticsUploader {
            let attest = AppAttestClient(service: service, transport: transport, keys: buffer.appAttestKeys)
            return AnalyticsUploader(buffer: buffer, consent: consent, transport: transport, defaults: defaults,
                                     now: { [clock] in clock.now }, appAttest: attest)
        }

        func advanceAndRecord() {
            clock.now += AnalyticsUploader.minimumInterval
            recorder.searchUsed()
        }
    }

    @MainActor
    private final class Service: AppAttestService {
        var isSupported = true
        let key = Data(repeating: 255, count: 32).base64EncodedString()
        let attestation = Data([250, 255])
        var assertion = Data([255, 254])
        var generated = 0
        var attestationHashes: [Data] = []
        var assertionHashes: [Data] = []
        var assertionKeys: [String] = []
        var attestationError: Error?
        var assertionError: Error?
        var onGenerate: (() -> Void)?
        var onAttest: (() -> Void)?
        var onAssertion: (() -> Void)?

        func generateKey() async throws -> String {
            generated += 1
            onGenerate?()
            return key
        }

        func attestKey(_ key: String, clientDataHash: Data) async throws -> Data {
            attestationHashes.append(clientDataHash)
            onAttest?()
            if let attestationError { throw attestationError }
            return attestation
        }

        func generateAssertion(_ key: String, clientDataHash: Data) async throws -> Data {
            assertionKeys.append(key)
            assertionHashes.append(clientDataHash)
            onAssertion?()
            if let assertionError { throw assertionError }
            return assertion
        }
    }

    @MainActor
    private final class Transport: AnalyticsTransport, AppAttestTransport {
        var challenge: Data? = Data(0..<32)
        var challengeInstalls: [String] = []
        var registration: [String: String] = [:]
        var registrationStatus: Int? = 204
        var signedResult: AnalyticsUploadResult = .accepted
        var wrappers: [Data] = []
        var batches: [Data] = []
        var onChallenge: (() -> Void)?
        var onRegister: (() -> Void)?
        var onSignedBatch: (() -> Void)?

        func fetchChallenge(install: String) async -> Data? {
            challengeInstalls.append(install)
            onChallenge?()
            return challenge
        }

        func registerAttestation(install: String, key: String, attestation: String) async -> Int? {
            registration = ["install": install, "key": key, "attestation": attestation]
            onRegister?()
            return registrationStatus
        }

        func sendAttestedBatch(_ body: Data) async -> AnalyticsUploadResult {
            wrappers.append(body)
            onSignedBatch?()
            return signedResult
        }

        func sendBatch(_ body: Data) async -> AnalyticsUploadResult {
            batches.append(body)
            return .accepted
        }

        func deleteInstall(_ id: UUID) async -> AnalyticsUploadResult { .accepted }
    }
}
