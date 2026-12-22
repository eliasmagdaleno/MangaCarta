import CryptoKit
import DeviceCheck
import Foundation

@MainActor
protocol AppAttestService {
    var isSupported: Bool { get }
    func generateKey() async throws -> String
    func attestKey(_ key: String, clientDataHash: Data) async throws -> Data
    func generateAssertion(_ key: String, clientDataHash: Data) async throws -> Data
}

struct DeviceCheckAppAttestService: AppAttestService {
    private let service = DCAppAttestService.shared

    var isSupported: Bool { service.isSupported }

    func generateKey() async throws -> String {
        try await service.generateKey()
    }

    func attestKey(_ key: String, clientDataHash: Data) async throws -> Data {
        try await service.attestKey(key, clientDataHash: clientDataHash)
    }

    func generateAssertion(_ key: String, clientDataHash: Data) async throws -> Data {
        try await service.generateAssertion(key, clientDataHash: clientDataHash)
    }
}

@MainActor
protocol AppAttestTransport {
    func fetchChallenge(install: String) async -> Data?
    func registerAttestation(install: String, key: String, attestation: String) async -> Int?
    func sendAttestedBatch(_ body: Data) async -> AnalyticsUploadResult
}

@MainActor
final class AppAttestClient {
    private let service: any AppAttestService
    private let transport: any AppAttestTransport
    private let keys: AppAttestKeyStore

    init(service: any AppAttestService, transport: any AppAttestTransport, keys: AppAttestKeyStore) {
        self.service = service
        self.transport = transport
        self.keys = keys
    }

    func prepareKey(for install: UUID, isCurrent: () -> Bool) async -> String? {
        guard service.isSupported, isCurrent() else { return nil }
        do {
            guard var record = try await loadOrGenerateKey(for: install, isCurrent: isCurrent),
                  isCurrent() else { return nil }
            if record.attested { return record.key }
            let wireInstall = install.uuidString.lowercased()
            guard let challenge = await transport.fetchChallenge(install: wireInstall),
                  isCurrent(), challenge.count == 32 else { return nil }
            let hash = Data(SHA256.hash(data: challenge + Data(wireInstall.utf8)))
            let attestation = try await service.attestKey(record.key, clientDataHash: hash)
            guard isCurrent() else { return nil }
            guard (1...16_384).contains(attestation.count) else {
                keys.discard()
                return nil
            }
            let status = await transport.registerAttestation(
                install: wireInstall, key: record.key, attestation: attestation.base64EncodedString())
            guard isCurrent() else { return nil }
            guard status == 204 else {
                if status == 400 { keys.discard() }
                return nil
            }
            record.attested = true
            return keys.save(record) ? record.key : nil
        } catch {
            discardAfterError(error, isCurrent: isCurrent)
            return nil
        }
    }

    private func loadOrGenerateKey(for install: UUID, isCurrent: () -> Bool) async throws -> AppAttestKeyStore.Record? {
        if let saved = keys.record(for: install) { return saved }
        let key = try await service.generateKey()
        guard isCurrent(), let bytes = Data(base64Encoded: key), bytes.count == 32,
              bytes.base64EncodedString() == key else { return nil }
        let record = AppAttestKeyStore.Record(install: install, key: key, attested: false)
        return keys.save(record) ? record : nil
    }

    func send(body: Data, install: UUID, key: String, isCurrent: () -> Bool) async -> AnalyticsUploadResult? {
        guard isCurrent(), body.count <= 65_536, let text = String(data: body, encoding: .utf8) else { return nil }
        do {
            let assertion = try await service.generateAssertion(key, clientDataHash: Data(SHA256.hash(data: body)))
            guard isCurrent() else { return nil }
            guard (1...1_024).contains(assertion.count) else {
                keys.discard()
                return nil
            }
            let wrapper = Wrapper(install: install.uuidString.lowercased(), key: key,
                                  assertion: assertion.base64EncodedString(), body: text)
            let encoded = try JSONEncoder().encode(wrapper)
            guard encoded.count <= 131_072 else { return nil }
            let result = await transport.sendAttestedBatch(encoded)
            guard isCurrent() else { return nil }
            if result == .attestationRejected {
                keys.discard()
                return nil
            }
            return result
        } catch {
            discardAfterError(error, isCurrent: isCurrent)
            return nil
        }
    }

    private func discardAfterError(_ error: Error, isCurrent: () -> Bool) {
        if isCurrent(), (error as? DCError)?.code != .serverUnavailable { keys.discard() }
    }

    private struct Wrapper: Encodable {
        let v = 2
        let install: String
        let key: String
        let assertion: String
        let body: String
    }
}
