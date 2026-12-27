import XCTest
@testable import Etoki

@MainActor
final class ExtensionInstallerRollbackTests: XCTestCase {
    func testDigestMismatchKeepsEverything() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed(); try h.offer(2); try await h.refresh(id)
        let before = h.store.snapshot
        h.transport.script = Data("corrupt".utf8)
        let result = await h.result(id)
        guard case .failed = result else { return XCTFail("digest must fail") }
        XCTAssertEqual(h.store.snapshot.sources, before.sources)
        XCTAssertEqual(h.store.snapshot.bundles, before.bundles)
        h.assertVersion(1, id)
    }
    func testDeclarationRefusalKeepsEverything() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed(); try h.offer(2); try await h.refresh(id)
        h.refusal = .qualifiedIdentityChanged
        let result = await h.result(id)
        guard case .failed = result else { return XCTFail("declaration must fail") }
        XCTAssertEqual(h.transport.scriptFetches, 0)
        h.assertVersion(1, id)
    }
    func testSaveFailureKeepsScriptRecordsAndRegistry() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed(); try h.offer(2); try await h.refresh(id)
        let before = h.store.snapshot
        let file = h.directory.appendingPathComponent("repositories.json")
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        do { try await h.installer.updateBundle("example-engine", in: id); XCTFail("save must fail") } catch {}
        XCTAssertEqual(h.store.snapshot, before)
        h.assertVersion(1, id)
        XCTAssertEqual(h.registry.declaration(for: ExtensionInstaller.qualifiedID(repositoryID: id, localId: "example"))?.name, "Example")
    }
    func testRegistryRefusalSavesNothing() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed(); try h.offer(2); try await h.refresh(id)
        h.registry.validateTransition = { _ in throw SourceLifecycleError.unknownSource }
        let before = try Data(contentsOf: h.directory.appendingPathComponent("repositories.json"))
        do { try await h.installer.updateBundle("example-engine", in: id); XCTFail("prepare must fail") } catch {}
        XCTAssertEqual(try Data(contentsOf: h.directory.appendingPathComponent("repositories.json")), before)
        h.assertVersion(1, id)
    }
    func testRelaunchAtEachKillPoint() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed()
        let oldURL = h.store.scriptFileURL(for: "example-engine", in: id)
        let newBytes = Data("script-2".utf8)
        let newDigest = SourceUpdateHarness.digest(newBytes)
        // Termination during a write leaves a temporary file; before the record the new digest is unreferenced.
        let temporary = oldURL.deletingLastPathComponent().appendingPathComponent("staging.tmp")
        try Data("partial".utf8).write(to: temporary)
        try h.store.writeScript(newBytes, for: "example-engine", in: id, digest: newDigest)
        let before = RepositoryStore(directory: h.directory)
        before.cleanupScripts()
        XCTAssertFalse(FileManager.default.fileExists(atPath: temporary.path))
        XCTAssertEqual(before.scriptData(for: "example-engine", in: id), Data("script-1".utf8))
        XCTAssertTrue(FileManager.default.fileExists(atPath: oldURL.path))
        try h.offer(2); try await h.refresh(id); _ = await h.result(id)
        let after = RepositoryStore(directory: h.directory)
        after.cleanupScripts()
        XCTAssertEqual(after.scriptData(for: "example-engine", in: id), newBytes)
        XCTAssertFalse(FileManager.default.fileExists(atPath: oldURL.path))
    }
    /// An iPhone's container is `/var/…`, but a folder listing spells it `/private/var/…`. `/tmp` does the same here.
    func testCleanupKeepsScriptsWhenTheFolderIsListedUnderAnotherPath() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed()
        let directory = URL(fileURLWithPath: "/tmp/etoki-scripts-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.copyItem(at: h.directory, to: directory)
        let store = RepositoryStore(directory: directory)
        let script = store.scriptFileURL(for: "example-engine", in: id)
        let listed = try FileManager.default.contentsOfDirectory(at: script.deletingLastPathComponent(), includingPropertiesForKeys: nil)
        XCTAssertFalse(listed.isEmpty)
        XCTAssertFalse(listed.contains(script), "This path must be listed under another spelling, or the test proves nothing")
        let stale = script.deletingLastPathComponent().appendingPathComponent("stale.js")
        try Data("old".utf8).write(to: stale)
        store.cleanupScripts()
        XCTAssertEqual(store.scriptData(for: "example-engine", in: id), Data("script-1".utf8))
        XCTAssertFalse(FileManager.default.fileExists(atPath: stale.path))
    }
    func testUnreadableStoreNeverCleansUpScripts() throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        try FileManager.default.createDirectory(at: h.directory, withIntermediateDirectories: true)
        try Data("invalid json".utf8).write(to: h.directory.appendingPathComponent("repositories.json"))
        try h.store.writeScript(Data("keep".utf8), for: "engine", in: UUID())
        let folder = h.directory.appendingPathComponent("extension-scripts")
        let before = try XCTUnwrap(FileManager.default.enumerator(atPath: folder.path)?.allObjects as? [String])
        RepositoryStore(directory: h.directory).cleanupScripts()
        XCTAssertEqual(FileManager.default.enumerator(atPath: folder.path)!.allObjects as? [String], before)
        // Quarantine removed repositories.json. Its absence on a later launch is not a successful load.
        RepositoryStore(directory: h.directory).cleanupScripts()
        XCTAssertEqual(FileManager.default.enumerator(atPath: folder.path)!.allObjects as? [String], before)
    }
    func testLegacyScriptPathStillRuns() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed()
        let named = h.store.scriptFileURL(for: "example-engine", in: id)
        let legacy = named.deletingLastPathComponent().appendingPathComponent("example-engine.js")
        try FileManager.default.moveItem(at: named, to: legacy)
        try Data("legacy bytes with a historically wrong digest".utf8).write(to: legacy)
        let reloaded = RepositoryStore(directory: h.directory)
        reloaded.cleanupScripts()
        XCTAssertEqual(reloaded.scriptData(for: "example-engine", in: id), try Data(contentsOf: legacy))
    }
    func testDigestCheckAndMissingReplacementKeepBackup() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed()
        let named = h.store.scriptFileURL(for: "example-engine", in: id)
        let backup = named.deletingLastPathComponent().appendingPathComponent("backup.js")
        try Data("backup".utf8).write(to: backup)
        try Data("corrupt".utf8).write(to: named)
        XCTAssertNil(h.store.scriptData(for: "example-engine", in: id))
        h.store.cleanupScripts()
        XCTAssertTrue(FileManager.default.fileExists(atPath: backup.path))
    }
    func testUninstallDuringDownloadAbandonsTheUpdate() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed(); try h.offer(2); try await h.refresh(id)
        let source = ExtensionInstaller.qualifiedID(repositoryID: id, localId: "example")
        h.transport.duringScript = { try h.installer.uninstall(source) }
        let result = await h.result(id)
        guard case .failed = result else { return XCTFail("stale staged records must fail") }
        h.assertVersion(1, id)
        XCTAssertEqual(h.store.source(source)?.state, .uninstalled)
        XCTAssertEqual(h.registry.state(for: source), .uninstalled)
    }
    func testSameVersionWithDifferentScriptIsRefused() async throws {
        for signed in [false, true] {
            let h = SourceUpdateHarness(); defer { h.clean() }
            let sources = [SourceUpdateHarness.source(), SourceUpdateHarness.source("second")]
            try h.offer(signed: signed, sources: sources)
            let repo = try await h.installer.addRepository(at: RepositorySigningFixture.indexURL)
            _ = try await h.installer.install(localId: "example", from: repo.id)
            try h.offer(signed: signed, sources: sources, script: Data("different".utf8)); try await h.refresh(repo.id)
            do { _ = try await h.installer.install(localId: "second", from: repo.id); XCTFail("same version changed digest") }
            catch { XCTAssertEqual(error as? ExtensionInstallError, .sameVersionDifferentDigest) }
            h.assertVersion(1, repo.id)
        }
    }
    func testAddAsNewDoesNotInheritRemovedKey() async throws {
        let keys = [Optional(RepositorySigningFixture.newKey), Optional(RepositorySigningFixture.otherKey), nil]
        for key in keys {
            let h = SourceUpdateHarness(); defer { h.clean() }
            let id = try await h.seed()
            try h.store.commit { $0.repositories[id]?.rotationNotices = [KeyRotationNotice(
                oldFingerprint: "old", newFingerprint: "current", acceptedAt: h.clock, acknowledged: false)] }
            try h.installer.removeRepository(id)
            try h.offer(signed: key != nil, key: key ?? RepositorySigningFixture.newKey)
            var prompts = 0
            let installer = ExtensionInstaller(store: h.store, registry: h.registry, transport: h.transport,
                dataEraser: SourceUpdateHarness.Eraser(), acknowledgeAdult: { _ in true }, confirmTrust: { request in
                    prompts += 1
                    XCTAssertEqual(request.reason, .firstAdd)
                    XCTAssertEqual(request.key, h.transport.index?.signing?.key)
                    return true
                })
            let fresh = try await installer.addRepository(at: RepositorySigningFixture.indexURL, reconnectRemoved: false)
            XCTAssertNotEqual(fresh.id, id)
            XCTAssertEqual(prompts, key == nil ? 0 : 1)
            XCTAssertEqual(fresh.boundKey, h.transport.index?.signing?.key.encoded)
            XCTAssertNil(fresh.rotationNotices)
        }
    }
    func testAlreadyAddedFindsActiveEvenWhenRemovedSharesURL() async throws {
        let h = SourceUpdateHarness(); defer { h.clean() }
        let id = try await h.seed()
        for _ in 0..<20 {
            var removed = try XCTUnwrap(h.store.repository(id))
            removed = RepositoryRecord(id: UUID(), indexURL: removed.indexURL, name: "Removed", addedAt: h.clock,
                                       state: .removed, format: 1)
            try h.store.commit { $0.repositories[removed.id] = removed }
        }
        XCTAssertEqual(h.store.repository(at: RepositorySigningFixture.indexURL)?.id, id)
        do { _ = try await h.installer.addRepository(at: RepositorySigningFixture.indexURL); XCTFail("already added") }
        catch { XCTAssertEqual(error as? ExtensionInstallError, .repositoryAlreadyAdded(id, RepositorySigningFixture.indexURL)) }
        XCTAssertEqual(h.transport.indexFetches, 0)
    }
}
