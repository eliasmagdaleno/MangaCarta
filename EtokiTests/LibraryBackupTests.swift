import Foundation
import Testing
@testable import Etoki

@MainActor
struct LibraryBackupTests {
    nonisolated private static func manga(_ title: String, id: String) -> Manga {
        Manga(id: id, sourceId: "fixture", title: title, description: "", status: "", year: nil, coverURL: nil, malId: nil)
    }

    private struct Device {
        let name: String
        let directory: URL
        let defaults: UserDefaults
        var service: LibraryBackupService { LibraryBackupService(directory: directory, defaults: defaults) }

        init() throws {
            name = "LibraryBackupTests-\(UUID().uuidString)"
            directory = FileManager.default.temporaryDirectory.appendingPathComponent(name)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            defaults = try #require(UserDefaults(suiteName: name))
        }

        @MainActor func save(_ title: String, id: String) {
            let works = WorkStore(directory: directory)
            let library = LibraryStore(defaults: defaults, works: works)
            library.toggle(LibraryBackupTests.manga(title, id: id))
            works.flush()
        }

        @MainActor var titles: [String] { LibraryStore(defaults: defaults).items.map(\.title) }
    }

    private func transfer(from old: Device, to new: Device) throws {
        let backup = try new.service.read(old.service.encoded(old.service.make()))
        try new.service.stage(backup)
        new.service.applyStaged()
    }

    @Test func aBackupMovesTheLibraryAndItsWorks() throws {
        let old = try Device(), new = try Device()
        old.save("Moved", id: "m1")
        old.defaults.set("vertical", forKey: "readingMode")
        old.defaults.set("fr", forKey: "sourceLanguage.fixture")
        try transfer(from: old, to: new)

        #expect(new.titles == ["Moved"])
        let key = ListingKey(sourceId: "fixture", mangaId: "m1")
        #expect(WorkStore(directory: new.directory).workId(for: key) == WorkStore(directory: old.directory).workId(for: key))
        #expect(WorkStore(directory: new.directory).workId(for: key) != nil)
        #expect(new.defaults.string(forKey: "readingMode") == "vertical")
        #expect(new.defaults.string(forKey: "sourceLanguage.fixture") == "fr")
        #expect(!new.service.hasStagedRestore)
    }

    /// The titles and authors a reader corrected are their own work. The answer to being asked
    /// about lookups is not: that is given again on each device.
    @Test func correctionsToImportedTitlesMoveButTheAnswerDoesNot() throws {
        let old = try Device(), new = try Device()
        LocalDetailsStore(directory: old.directory).update("hash") { $0.title = "Corrected" }
        old.defaults.set(true, forKey: LocalDetailsCoordinator.settingKey)
        try transfer(from: old, to: new)
        #expect(LocalDetailsStore(directory: new.directory)["hash"]?.title == "Corrected")
        #expect(new.defaults.object(forKey: LocalDetailsCoordinator.settingKey) == nil)

        var backup = old.service.make()
        backup.files["local-details.json"] = Data("broken".utf8)
        #expect(throws: LibraryBackupError.damaged) { try old.service.read(old.service.encoded(backup)) }
    }

    @Test func aRestoreReplacesAndCanBeUndone() throws {
        let old = try Device(), new = try Device()
        old.save("Theirs", id: "a")
        new.save("Mine", id: "b")
        new.defaults.set("vertical", forKey: "readingMode")
        try transfer(from: old, to: new)
        #expect(new.titles == ["Theirs"])
        #expect(new.defaults.string(forKey: "readingMode") == nil)

        try new.service.stage(#require(new.service.previous))
        new.service.applyStaged()
        #expect(new.titles == ["Mine"])
        #expect(new.defaults.string(forKey: "readingMode") == "vertical")
    }

    /// Uses the real stores, so a renamed key or a new choice that is not backed up fails here.
    @Test func everyChoiceTheStoresSaveIsIncluded() throws {
        let device = try Device()
        device.save("Saved", id: "m")
        let taste = TasteProfileStore(defaults: device.defaults)
        taste.markMoreLikeThis(mangaId: "liked")
        taste.markNotInterested(mangaId: "hidden")
        let saved = Set((device.defaults.persistentDomain(forName: device.name) ?? [:]).keys)
        #expect(saved.contains("taste.moreLikeThis"))
        #expect(saved.subtracting(device.service.make().settings.keys).isEmpty)
    }

    @Test func nothingPrivateOrGrantedLeavesTheDevice() throws {
        let device = try Device()
        for key in ["analytics.consent", "settings.declaredAgeOver18", "settings.showAdultSources", "mal"] {
            device.defaults.set("SECRET", forKey: key)
        }
        try Data("SECRET".utf8).write(to: device.directory.appendingPathComponent("servers.json"))
        let backup = device.service.make()
        #expect(backup.settings.isEmpty)
        #expect(backup.files.isEmpty)
    }

    @Test func aCraftedFileCannotGrantAnything() throws {
        let device = try Device()
        var backup = device.service.make()
        backup.settings["settings.declaredAgeOver18"] = .bool(true)
        backup.files["repositories.json"] = Data("{}".utf8)
        backup.files["../escape.json"] = Data("{}".utf8)
        let read = try device.service.read(device.service.encoded(backup))
        #expect(read.settings.isEmpty)
        #expect(read.files.isEmpty)
    }

    @Test func anUnknownRepositoryComesBackRemovedAndAKnownOneIsLeftAlone() throws {
        let old = try Device(), new = try Device()
        let url = try #require(URL(string: "https://example.com/index.json"))
        let id = UUID()
        try RepositoryStore(directory: old.directory).commit {
            $0.repositories[id] = RepositoryRecord(id: id, indexURL: url, name: "Fixture", addedAt: Date(), lastRefreshedAt: nil,
                                                   state: .active, format: 2, boundKey: "key", lastSequence: 9)
        }
        try transfer(from: old, to: new)
        let restored = try #require(RepositoryStore(directory: new.directory).repository(id))
        #expect(restored.state == .removed)
        #expect(restored.boundKey == nil)
        #expect(RepositoryStore(directory: new.directory).snapshot.sources.isEmpty)

        try transfer(from: old, to: old)
        let kept = try #require(RepositoryStore(directory: old.directory).repository(id))
        #expect(kept.state == .active)
        #expect(kept.boundKey == "key")
    }

    @Test func aServerAddedAgainOnTheNewDeviceKeepsItsIdentity() async throws {
        let old = try Device(), new = try Device()
        let saved = ServerRecord(name: "Attic shelf", catalogURL: try #require(URL(string: "https://attic.example/opds")),
                                 username: "reader-name")
        try await ServerStore(directory: ServerStore.directory(in: old.directory)).upsert(saved)
        let own = ServerRecord(name: "Here", catalogURL: try #require(URL(string: "https://here.example/opds")))
        try await ServerStore(directory: ServerStore.directory(in: new.directory)).upsert(own)

        let file = try #require(String(bytes: old.service.encoded(old.service.make()), encoding: .utf8))
        for secret in ["attic.example", "Attic shelf", "reader-name"] { #expect(!file.contains(secret)) }

        try transfer(from: old, to: new)
        let store = ServerStore(directory: ServerStore.directory(in: new.directory))
        #expect(try await store.records() == [own], "a restore never adds a server")
        #expect(try await store.reusableID(for: saved.catalogURL) == saved.id)
        #expect(try await store.reusableID(for: own.catalogURL) == nil)
        #expect(try await store.knownServerIDs() == [own.id, saved.id])
    }

    /// The device's own answer for an address wins, and an unreadable server list is not replaced.
    @Test func aRestoreNeverChangesAServerTheDeviceKnows() async throws {
        let old = try Device(), new = try Device()
        let url = try #require(URL(string: "https://attic.example/opds"))
        let known = ServerRecord(name: "Attic", catalogURL: url)
        try await ServerStore(directory: ServerStore.directory(in: old.directory)).upsert(ServerRecord(name: "Attic", catalogURL: url))
        try await ServerStore(directory: ServerStore.directory(in: new.directory)).upsert(known)
        try await ServerStore(directory: ServerStore.directory(in: new.directory)).remove(id: known.id)
        try transfer(from: old, to: new)
        #expect(try await ServerStore(directory: ServerStore.directory(in: new.directory)).reusableID(for: url) == known.id)

        let list = ServerStore.directory(in: new.directory).appendingPathComponent("servers.json")
        try Data("broken".utf8).write(to: list)
        try transfer(from: old, to: new)
        #expect(try Data(contentsOf: list) == Data("broken".utf8))
    }

    @Test func wrongNewerAndDamagedFilesAreRefused() throws {
        let service = try Device().service
        #expect(throws: LibraryBackupError.notABackup) { try service.read(Data("hello".utf8)) }
        #expect(throws: LibraryBackupError.tooNew) { try service.read(Data(#"{"format":99}"#.utf8)) }
        #expect(throws: LibraryBackupError.damaged) { try service.read(Data(#"{"format":1}"#.utf8)) }
        var backup = service.make()
        backup.files["works.json"] = Data("broken".utf8)
        #expect(throws: LibraryBackupError.damaged) { try service.read(service.encoded(backup)) }
        backup = service.make()
        backup.settings["library.items"] = .string("broken")
        #expect(throws: LibraryBackupError.damaged) { try service.read(service.encoded(backup)) }
    }

    /// Loading duplicates traps, so a backup with them would crash every launch after a restore.
    @Test func duplicateUpdateRecordsAreRefused() throws {
        let device = try Device()
        let works = WorkStore(directory: device.directory)
        let id = works.mint(from: Self.manga("T", id: "m"))
        let updates = UpdateStateStore(directory: device.directory, works: works)
        updates.setMuted(true, workId: id)
        updates.flush()
        let url = device.directory.appendingPathComponent("updates.json")
        var object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let records = try #require(object["records"] as? [Any])
        #expect(UpdateStateStore.canRead(try Data(contentsOf: url)))
        object["records"] = records + records
        #expect(!UpdateStateStore.canRead(try JSONSerialization.data(withJSONObject: object)))
    }

    private func refuses(_ items: [LibraryItem]) throws -> Bool {
        let service = try Device().service
        var backup = service.make()
        backup.settings["library.items"] = .data(try JSONEncoder().encode(items))
        let data = try service.encoded(backup)
        do { _ = try service.read(data); return false } catch { return error as? LibraryBackupError == .damaged }
    }

    @Test func aTitleListedTwiceIsRefused() throws {
        let item = LibraryItem(id: "m", title: "T", coverURL: nil, sourceId: "fixture")
        #expect(try refuses([item, item]))
        #expect(try !refuses([item]))
    }

    /// "Delete from Device" on such a title would otherwise delete the app's data folder.
    @Test(arguments: ["..", ".", "", "../x", ".staging"])
    func anImportedComicCannotNameAnotherFolder(id: String) async throws {
        #expect(try refuses([LibraryItem(id: id, title: "T", coverURL: nil, sourceId: LocalSource.sourceID)]))

        let device = try Device()
        let outside = device.directory.appendingPathComponent("works.json")
        try Data("keep".utf8).write(to: outside)
        let store = LocalLibraryStore(root: device.directory.appendingPathComponent("LocalLibrary"))
        await #expect(throws: CocoaError.self) { try await store.delete(itemId: id) }
        #expect(FileManager.default.fileExists(atPath: outside.path))
    }

    @Test func anAbsurdPageNumberIsRefused() throws {
        let service = try Device().service
        for page in [-1, Int.max] {
            let entry = ReadingEntry(id: UUID(), mangaId: "m", mangaTitle: "T", coverURL: nil, chapterId: "c",
                                     chapterNumber: "1", page: page, pageCount: 3, updatedAt: Date())
            var backup = service.make()
            backup.settings["history.entries"] = .data(try JSONEncoder().encode([entry]))
            #expect(throws: LibraryBackupError.damaged) { try service.read(service.encoded(backup)) }
        }
    }

    @Test func anInterruptedRestoreKeepsTheOriginalLibraryForUndo() throws {
        let old = try Device(), new = try Device()
        old.save("Theirs", id: "a")
        new.save("Mine", id: "b")
        try new.service.stage(new.service.read(old.service.encoded(old.service.make())))
        let staged = try Data(contentsOf: new.directory.appendingPathComponent("restore-staged.json"))
        new.service.applyStaged()
        // As if the app had died just before the last step.
        try staged.write(to: new.directory.appendingPathComponent("restore-staged.json"))
        try Data().write(to: new.directory.appendingPathComponent("restore-started"))
        new.service.applyStaged()
        #expect(new.titles == ["Theirs"])
        try new.service.stage(#require(new.service.previous))
        new.service.applyStaged()
        #expect(new.titles == ["Mine"])
    }

    private struct DiskFull: Error {}

    /// The library files as they are, byte for byte.
    private func files(on device: Device) -> [String: Data] {
        Dictionary(uniqueKeysWithValues: LibraryBackupService.fileNames.compactMap { name in
            (try? Data(contentsOf: device.directory.appendingPathComponent(name))).map { (name, $0) }
        })
    }

    private func restoreWork(on device: Device) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: device.directory.path)
            .filter { $0.hasPrefix("restore-") && $0 != "restore-previous.json" }
    }

    /// `theirs` has a file `mine` lacks and the other way round, so both kinds of swap are undone.
    private func devicesWithDifferentFiles() throws -> (theirs: Device, mine: Device) {
        let theirs = try Device(), mine = try Device()
        theirs.save("Theirs", id: "a")
        mine.save("Mine", id: "b")
        try ReadMarkFile.encode([]).write(to: theirs.directory.appendingPathComponent(ReadMarkFile.name))
        try Data(#"{"version":1,"records":[]}"#.utf8).write(to: mine.directory.appendingPathComponent("local-matches.json"))
        return (theirs, mine)
    }

    private func stagedBackup(of theirs: Device) throws -> LibraryBackup {
        try theirs.service.read(theirs.service.encoded(theirs.service.make()))
    }

    @Test func aRestoreThatFailsAtAnyStepLeavesTheLibraryAsItWas() throws {
        var failedSteps = 0
        for step in 1...40 {
            let (theirs, mine) = try devicesWithDifferentFiles()
            let backup = try stagedBackup(of: theirs)
            try mine.service.stage(backup)
            let before = files(on: mine)
            var service = mine.service
            var count = 0
            // One failure, then the disk works again, as undoing has to.
            func take() throws { count += 1; if count == step { throw DiskFull() } }
            service.write = { try take(); try $0.write(to: $1, options: .atomic) }
            service.move = { try take(); try FileManager.default.moveItem(at: $0, to: $1) }

            let outcome = service.applyStaged()
            #expect(try restoreWork(on: mine).isEmpty, "step \(step)")
            guard count >= step else {
                #expect(outcome == .restored)
                #expect(files(on: mine) == backup.files)
                #expect(mine.titles == ["Theirs"])
                break
            }
            failedSteps += 1
            #expect(outcome == .unchanged, "step \(step)")
            #expect(files(on: mine) == before, "step \(step)")
            #expect(mine.titles == ["Mine"], "step \(step)")
        }
        #expect(failedSteps > 6)
    }

    /// The app can also be ended between any two moves.
    @Test func aRestoreEndedBetweenMovesIsFinishedAtTheNextLaunch() throws {
        for step in 1...6 {
            let (theirs, mine) = try devicesWithDifferentFiles()
            let backup = try stagedBackup(of: theirs)
            try mine.service.stage(backup)
            var service = mine.service
            var count = 0
            // Every later move fails too, so nothing is put back.
            service.move = {
                count += 1
                if count >= step { throw DiskFull() }
                try FileManager.default.moveItem(at: $0, to: $1)
            }
            let outcome = service.applyStaged()
            if outcome == .restored { break }
            if outcome == .unchanged { continue }
            #expect(outcome == .unfinished)
            #expect(outcome.message != nil)
            #expect(mine.service.hasStagedRestore)

            #expect(mine.service.applyStaged() == .restored)
            #expect(files(on: mine) == backup.files, "step \(step)")
            #expect(mine.titles == ["Theirs"])
            #expect(try #require(mine.service.previous).titleCount == 1)
            #expect(try restoreWork(on: mine).isEmpty)
        }
    }

    /// The files still waiting to be moved belong to the cancelled restore, not to the undo.
    @Test func cancellingARestoreEndedBetweenMovesPutsEveryFileBack() throws {
        let (theirs, mine) = try devicesWithDifferentFiles()
        try mine.service.stage(stagedBackup(of: theirs))
        let before = files(on: mine)
        var service = mine.service
        var count = 0
        // Past the first file, then nothing works, so nothing is put back.
        service.move = {
            count += 1
            if count > 2 { throw DiskFull() }
            try FileManager.default.moveItem(at: $0, to: $1)
        }
        #expect(service.applyStaged() == .unfinished)
        #expect(files(on: mine) != before)

        mine.service.cancelStaged()
        #expect(mine.service.applyStaged() == .restored)
        #expect(files(on: mine) == before)
        #expect(mine.titles == ["Mine"])
        #expect(try restoreWork(on: mine).isEmpty)
    }

    /// Undoing only the staged file would leave half of each library.
    @Test func cancellingAHalfDoneRestorePutsTheOldLibraryBack() throws {
        let old = try Device(), new = try Device()
        old.save("Theirs", id: "a")
        new.save("Mine", id: "b")
        try new.service.encoded(new.service.make()).write(to: new.directory.appendingPathComponent("restore-previous.json"))
        try new.service.stage(new.service.read(old.service.encoded(old.service.make())))
        try Data().write(to: new.directory.appendingPathComponent("restore-started"))
        // As far as a full disk let it get.
        try Data(contentsOf: old.directory.appendingPathComponent("works.json"))
            .write(to: new.directory.appendingPathComponent("works.json"))

        new.service.cancelStaged()
        new.service.applyStaged()
        #expect(new.titles == ["Mine"])
        #expect(WorkStore(directory: new.directory).workId(for: ListingKey(sourceId: "fixture", mangaId: "b")) != nil)
        #expect(!new.service.hasStagedRestore)

        // A marker with nothing staged must not make the next restore skip saving what is here.
        try Data().write(to: new.directory.appendingPathComponent("restore-started"))
        new.service.applyStaged()
        new.save("Newer", id: "c")
        try transfer(from: old, to: new)
        #expect(try #require(new.service.previous).titleCount == 2)
    }

    /// On a new phone, people add their repository and server first and restore second.
    @Test func titlesFollowARepositoryAndServerAddedBeforeTheRestore() async throws {
        let old = try Device(), new = try Device()
        let index = try #require(URL(string: "https://example.com/index.json"))
        let theirs = UUID(), ours = UUID()
        for (device, id) in [(old, theirs), (new, ours)] {
            try RepositoryStore(directory: device.directory).commit {
                $0.repositories[id] = RepositoryRecord(id: id, indexURL: index, name: "Fixture", addedAt: Date(),
                                                       lastRefreshedAt: nil, state: .active, format: 1)
            }
        }
        let address = try #require(URL(string: "https://attic.example/opds"))
        let theirServer = ServerRecord(name: "Attic", catalogURL: address), ourServer = ServerRecord(name: "Attic", catalogURL: address)
        try await ServerStore(directory: ServerStore.directory(in: old.directory)).upsert(theirServer)
        try await ServerStore(directory: ServerStore.directory(in: new.directory)).upsert(ourServer)
        func source(_ id: UUID) -> String { "\(id.uuidString.lowercased()):shelf" }
        let works = WorkStore(directory: old.directory)
        let library = LibraryStore(defaults: old.defaults, works: works)
        for sourceID in [source(theirs), theirServer.sourceID] {
            library.toggle(Manga(id: "m", sourceId: sourceID, title: sourceID, description: "", status: "", year: nil,
                                 coverURL: nil, malId: nil))
        }
        works.flush()
        old.defaults.set("fr", forKey: "sourceLanguage.\(source(theirs))")
        try transfer(from: old, to: new)

        #expect(Set(LibraryStore(defaults: new.defaults).items.map(\.sourceId)) == [source(ours), ourServer.sourceID])
        for sourceID in [source(ours), ourServer.sourceID] {
            #expect(WorkStore(directory: new.directory).workId(for: ListingKey(sourceId: sourceID, mangaId: "m")) != nil)
        }
        #expect(new.defaults.string(forKey: "sourceLanguage.\(source(ours))") == "fr")
        #expect(RepositoryStore(directory: new.directory).snapshot.repositories.count == 1)
    }

    /// Two ids there becoming one here would list a title twice, and duplicates stop every launch.
    @Test func twoRepositoriesWithOneAddressNeverBecomeOne() throws {
        let old = try Device(), new = try Device()
        let index = try #require(URL(string: "https://example.com/index.json"))
        let first = UUID(), second = UUID(), ours = UUID()
        try RepositoryStore(directory: new.directory).commit {
            $0.repositories[ours] = RepositoryRecord(id: ours, indexURL: index, name: "Fixture", addedAt: Date(),
                                                     lastRefreshedAt: nil, state: .active, format: 1)
        }
        func source(_ id: UUID) -> String { "\(id.uuidString.lowercased()):shelf" }
        func restored(_ sources: [String], _ repositories: [UUID]) throws -> [String] {
            var backup = old.service.make()
            let items = sources.map { LibraryItem(id: "m", title: "T", coverURL: nil, sourceId: $0) }
            backup.settings["library.items"] = .data(try JSONEncoder().encode(items))
            backup.repositories = repositories.map { .init(id: $0, url: index, name: "Fixture") }
            try new.service.stage(new.service.read(new.service.encoded(backup)))
            new.service.applyStaged()
            return LibraryStore(defaults: new.defaults).items.compactMap(\.sourceId)
        }
        #expect(try Set(restored([source(first), source(second)], [first, second])) == [source(ours), source(second)])
        // The device's own id is already in the file, though its list of repositories does not say so.
        #expect(try Set(restored([source(first), source(ours)], [first])) == [source(first), source(ours)])
    }

    @Test func countsThatWouldOverflowAreRefused() throws {
        let device = try Device()
        var backup = device.service.make()
        let collection = LibraryCollection(id: "c", name: "C", isSystem: false, isEnabled: true, sortOrder: .max)
        backup.settings["library.collections"] = .data(try JSONEncoder().encode([collection]))
        #expect(throws: LibraryBackupError.damaged) { try device.service.read(device.service.encoded(backup)) }

        let works = WorkStore(directory: device.directory)
        let id = works.mint(from: Self.manga("T", id: "m"))
        let updates = UpdateStateStore(directory: device.directory, works: works)
        updates.recordFailure(workId: id, listing: ListingKey(sourceId: "fixture", mangaId: "m"))
        updates.flush()
        let saved = try Data(contentsOf: device.directory.appendingPathComponent("updates.json"))
        #expect(UpdateStateStore.canRead(saved))
        let text = try #require(String(data: saved, encoding: .utf8))
        #expect(text.contains(#""consecutiveFailures":1"#))
        let absurd = text.replacingOccurrences(of: #""consecutiveFailures":1"#, with: #""consecutiveFailures":\#(Int.max)"#)
        #expect(!UpdateStateStore.canRead(Data(absurd.utf8)))
    }
}
