#if DEBUG
import Foundation

/// Real signed fixture documents pass the verifier, installer and automatic coordinator.
/// The only unconditional consent is setup of the isolated UI-test library.
actor RepositoryTrustUITestTransport: RepositoryTransport {
    var state = "baseline"
    func offer(_ state: String) { self.state = state }

    func fetchIndex(at url: URL) async throws -> RepositoryIndexFetchOutcome {
        var transport = AppComposition.RepositorySettingsUITestTransport(includesSignedIndex: true)
        transport.offeredVersion = state == "baseline" ? 1 : 2
        transport.rotatesKey = state == "rotation"
        transport.addsReports = state == "pending"
        return try await transport.fetchIndex(at: url)
    }

    func fetchScript(at url: URL) async throws -> Data {
        if state == "failed" { return Data("mismatched bytes".utf8) }
        return Data("registerEngine('madara', {});".utf8)
    }
}

@MainActor
enum RepositoryTrustUITestFixture {
    struct Eraser: SourceDataErasing {
        func eraseData(for id: QualifiedSourceID) async throws {}
    }

    static func seed(_ composition: AppComposition.ExtensionComposition,
                     transport: RepositoryTrustUITestTransport, state: String) async {
        do {
            let installer = ExtensionInstaller(store: composition.repositories,
                registry: composition.installer.registry, transport: transport, dataEraser: Eraser(),
                acknowledgeAdult: { _ in true }, confirmTrust: { _ in true })
            let record = try await installer.addRepository(at: URL(string: "https://fixture.invalid/index.json")!)
            _ = try await installer.install(localId: "fixture", from: record.id)
            await transport.offer(state)
            let coordinator = RepositoryUpdateCoordinator(installer: installer, isEnabled: { true })
            await coordinator.run(deadline: nil)
        } catch {
            assertionFailure("Repository UI fixture setup failed: \(error)")
        }
    }
}
#endif
