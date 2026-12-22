import Foundation

@MainActor
final class AnalyticsUploader {
    static let batchSize = 100
    static let minimumInterval: TimeInterval = 15 * 60
    static let maximumBackoff: TimeInterval = 24 * 60 * 60

    private let buffer: AnalyticsEventBuffer
    private let consent: AnalyticsConsentStore
    private let transport: any AnalyticsTransport
    private let appAttest: AppAttestClient?
    private let defaults: UserDefaults
    private let now: () -> Date
    private let bufferChanged: () -> Void
    private var operation: Task<Void, Never>?
    private let nextKey = "analytics.nextUploadAfter"
    private let backoffKey = "analytics.uploadBackoff"

    init(buffer: AnalyticsEventBuffer, consent: AnalyticsConsentStore, transport: any AnalyticsTransport,
         defaults: UserDefaults, now: @escaping () -> Date = Date.init,
         appAttest: AppAttestClient? = nil, bufferChanged: @escaping () -> Void = {}) {
        self.buffer = buffer
        self.consent = consent
        self.transport = transport
        self.defaults = defaults
        self.appAttest = appAttest
        self.now = now
        self.bufferChanged = bufferChanged
    }

    func sendPendingDeletes() async {
        let previous = operation
        let current = Task { @MainActor in
            await previous?.value
            await self.performPendingDeletes()
        }
        operation = current
        await current.value
    }

    func drainIfDue() async {
        let previous = operation
        let current = Task { @MainActor in
            await previous?.value
            await self.performDrain()
        }
        operation = current
        await current.value
    }

    private func performPendingDeletes() async {
        for pending in buffer.pendingDeletes {
            // Only the server's confirmation settles an erasure (Amendment 4): any other answer,
            // however old the request, is asked again on the next drain.
            let result = await transport.deleteInstall(pending.install)
            if result == .accepted { buffer.removePendingDelete(pending.install) }
        }
    }

    private func performDrain() async {
        await performPendingDeletes()
        guard consent.isCollecting, now() >= (defaults.object(forKey: nextKey) as? Date ?? .distantPast) else { return }
        let install = buffer.installID
        let isCurrent = { self.consent.isCollecting && self.buffer.installID == install }
        var key: String?
        var triedAttestation = false
        while isCurrent() {
            let batch = Array(buffer.events.prefix(Self.batchSize))
            guard !batch.isEmpty else { break }
            let signingInstall = install.flatMap { id in batch.allSatisfy { $0.install == id } ? id : nil }
            if !triedAttestation, let signingInstall, let appAttest {
                triedAttestation = true
                key = await appAttest.prepareKey(for: signingInstall, isCurrent: isCurrent)
            }
            let result = await sendBatch(batch, install: signingInstall, key: &key, isCurrent: isCurrent)
            guard isCurrent() else {
                bufferChanged()
                return
            }
            switch result {
            case .accepted, .rejected:
                buffer.remove(sent: batch)
                bufferChanged()
            case .retry, .attestationRejected:
                let backoff = defaults.double(forKey: backoffKey).nonzero ?? Self.minimumInterval
                defaults.set(now().addingTimeInterval(backoff), forKey: nextKey)
                defaults.set(min(backoff * 2, Self.maximumBackoff), forKey: backoffKey)
                return
            }
        }
        defaults.set(now().addingTimeInterval(Self.minimumInterval), forKey: nextKey)
        defaults.set(Self.minimumInterval, forKey: backoffKey)
    }

    private func sendBatch(_ batch: [AnalyticsEnvelope], install: UUID?, key: inout String?,
                           isCurrent: () -> Bool) async -> AnalyticsUploadResult {
        guard isCurrent() else { return .retry }
        let payload = Batch(v: AnalyticsEnvelope.schemaVersion, events: batch)
        guard let body = try? JSONEncoder().encode(payload) else { return .retry }
        if let install, let signingKey = key, let appAttest {
            if let result = await appAttest.send(body: body, install: install, key: signingKey, isCurrent: isCurrent) {
                return result
            }
            key = nil
        }
        guard isCurrent() else { return .retry }
        return await transport.sendBatch(body)
    }

    private struct Batch: Encodable { let v: Int; let events: [AnalyticsEnvelope] }
}

private extension Double {
    var nonzero: Double? { self > 0 ? self : nil }
}
