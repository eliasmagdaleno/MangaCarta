//
//  LibraryBackup.swift
//  Etoki
//
//  One file that holds what the reader made: the Library, reading history, collections and
//  choices. It is the way to a new phone while there is no sync.
//
//  **What stays out, and why.** No password or sign-in, because the file can be shared. No
//  plug-in, plug-in script or repository trust, because opening a file must never install code or
//  skip an install notice. No consent, age or adult-content answer, because those are given on a
//  device, not carried to it. No comic files: they are the reader's own and can be large.
//
//  **How things find their way back.** An imported comic's id is a hash of its contents, so
//  importing the same file again reconnects its history. A repository the device does not know is
//  restored as a *removed* record, the state the app already keeps so that adding the same URL
//  again reconnects it (repository format design §5.3). The reader's own servers work the same way,
//  by a fingerprint of the address: neither the address nor the sign-in is in the file.
//
//  **Restoring is staged.** Every store reads its file once and then writes from memory, so a file
//  replaced underneath a running app would be overwritten. `stage` checks the backup and puts it
//  aside; `applyStaged` runs at the next launch, before any store exists.
//

import Foundation

struct LibraryBackup: Codable, Equatable {
    static let currentFormat = 1

    struct Repository: Codable, Equatable {
        let id: UUID
        let url: URL
        let name: String
    }

    /// A settings value of the few kinds the app stores.
    enum Value: Codable, Equatable {
        case data(Data), string(String), bool(Bool), strings([String])

        init?(_ object: Any) {
            // `Bool` first: an `NSNumber` also reads as other types.
            if let value = object as? Data { self = .data(value) } else if let value = object as? String {
                self = .string(value)
            } else if let value = object as? Bool { self = .bool(value) } else if let value = object as? [String] {
                self = .strings(value)
            } else { return nil }
        }

        var object: Any {
            switch self {
            case .data(let value): return value
            case .string(let value): return value
            case .bool(let value): return value
            case .strings(let value): return value
            }
        }
    }

    let format: Int
    let createdAt: Date
    let appVersion: String
    var titleCount: Int
    var files: [String: Data]
    var settings: [String: Value]
    var repositories: [Repository]
    /// Which identity each of the reader's servers has, by a fingerprint of its address. Adding the
    /// server again, with its sign-in, reconnects its titles.
    var servers: [String: UUID]?
}

enum LibraryBackupError: LocalizedError, Equatable {
    case notABackup, tooNew, tooLarge, damaged, couldNotSave

    var errorDescription: String? {
        switch self {
        case .notABackup: return "This file isn't an Etoki backup."
        case .tooNew: return "This backup was made by a newer version of Etoki. Update the app, then try again."
        case .tooLarge: return "This file is too large to be an Etoki backup."
        case .damaged: return "This backup is damaged, so nothing was changed."
        case .couldNotSave: return "Etoki couldn't save the backup. Check that your device has free space."
        }
    }
}

/// What a launch did with a waiting restore.
enum RestoreOutcome: Equatable {
    case nothingStaged, restored
    /// It failed before anything changed, or was undone.
    case unchanged
    /// Some files are from the backup and some are not. The next launch tries again.
    case unfinished

    /// What the reader is told. Nil when there is nothing they need to do.
    var message: String? {
        switch self {
        case .nothingStaged, .restored: nil
        case .unchanged:
            "Etoki couldn't save the backup, so your library is unchanged. Free up some space, then restore it again."
        case .unfinished:
            "Etoki couldn't finish, so some titles or history may be missing. Free up some space, "
                + "then close Etoki and open it again. Anything you read before that may be replaced."
        }
    }
}

struct LibraryBackupService {
    /// Plain JSON, so any Files app or cloud drive accepts it and a reader can see what it holds.
    static let fileExtension = "json"
    /// A full history is about 500 entries, and Works are small. This only stops a wrong file from
    /// being read into memory.
    static let maximumSize = 64 * 1024 * 1024

    static let fileNames = ["works.json", "updates.json", "local-matches.json", "local-details.json", ReadMarkFile.name]
    static let settingKeys: Set<String> = [
        "library.items", "library.collections", "history.entries", "history.readMarks",
        "readingMode", "reader.workModes", "reader.sourceHintedWorks",
        "reader.keepScreenOn", "reader.tapSidesToTurn", "reader.background", "reader.dimPages",
        "reader.twoPages", "reader.firstPageAlone", "reader.cropBorders", "reader.rotation", "reader.coverWhenClosed",
        "covers.workChoices", "source.workChoices", "source.primaryID", "taste.notInterested", "taste.moreLikeThis", "library.sort",
        "library.coverSize", DownloadCenter.mobileDataKey
    ]
    static let settingPrefix = "sourceLanguage."

    let directory: URL
    let defaults: UserDefaults
    /// Tests replace these to fail part-way.
    var write: (Data, URL) throws -> Void = { try $0.write(to: $1, options: .atomic) }
    var move: (URL, URL) throws -> Void = { try FileManager.default.moveItem(at: $0, to: $1) }

    private var stagedURL: URL { directory.appendingPathComponent("restore-staged.json") }
    private var previousURL: URL { directory.appendingPathComponent("restore-previous.json") }
    private var repositoriesURL: URL { directory.appendingPathComponent("repositories.json") }
    private var serversDirectory: URL { ServerStore.directory(in: directory) }
    /// Present from the first change a restore makes until its last.
    private var startedURL: URL { directory.appendingPathComponent("restore-started") }
    /// The restored files, complete before the library is touched, then moved out one by one.
    private var incomingURL: URL { directory.appendingPathComponent("restore-incoming", isDirectory: true) }
    /// The files they replaced, until the restore is done.
    private var replacedURL: URL { directory.appendingPathComponent("restore-replaced", isDirectory: true) }

    static func isIncluded(_ key: String) -> Bool { settingKeys.contains(key) || key.hasPrefix(settingPrefix) }

    // MARK: - Making a backup

    /// Reads what is on disk, so the caller saves every store first.
    func make(now: Date = Date(), appVersion: String = LibraryBackupService.appVersion) -> LibraryBackup {
        var files: [String: Data] = [:]
        for name in Self.fileNames {
            files[name] = try? Data(contentsOf: directory.appendingPathComponent(name))
        }
        let settings = defaults.dictionaryRepresentation()
            .filter { Self.isIncluded($0.key) }
            .compactMapValues(LibraryBackup.Value.init)
        return LibraryBackup(format: LibraryBackup.currentFormat, createdAt: now, appVersion: appVersion,
                             titleCount: Self.items(in: settings)?.count ?? 0,
                             files: files, settings: settings, repositories: knownRepositories(),
                             servers: ServerStore.identities(in: serversDirectory))
    }

    func encoded(_ backup: LibraryBackup) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(backup)
    }

    static func fileName(for date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return "Etoki backup \(formatter.string(from: date)).\(fileExtension)"
    }

    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
    }

    // MARK: - Reading one

    /// Decodes and checks everything the stores will read. A store that cannot read its file starts
    /// empty and then saves that, so a damaged backup has to be caught here.
    @MainActor
    func read(_ data: Data) throws -> LibraryBackup {
        struct Header: Decodable { let format: Int }
        guard data.count <= Self.maximumSize else { throw LibraryBackupError.tooLarge }
        guard let header = try? JSONDecoder().decode(Header.self, from: data) else { throw LibraryBackupError.notABackup }
        guard header.format <= LibraryBackup.currentFormat else { throw LibraryBackupError.tooNew }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard var backup = try? decoder.decode(LibraryBackup.self, from: data) else { throw LibraryBackupError.damaged }

        // Only what a backup may hold, whatever the file says.
        backup.files = backup.files.filter { Self.fileNames.contains($0.key) }
        backup.settings = backup.settings.filter { Self.isIncluded($0.key) }
        guard filesAreReadable(backup.files), settingsAreReadable(backup.settings) else { throw LibraryBackupError.damaged }
        backup.titleCount = Self.items(in: backup.settings)?.count ?? 0
        return backup
    }

    // MARK: - Restoring

    var hasStagedRestore: Bool { FileManager.default.fileExists(atPath: stagedURL.path) }

    /// The library as it was before the last restore.
    @MainActor
    var previous: LibraryBackup? { (try? Data(contentsOf: previousURL)).flatMap { try? read($0) } }

    func stage(_ backup: LibraryBackup) throws {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try encoded(backup).write(to: stagedURL, options: .atomic)
        } catch { throw LibraryBackupError.couldNotSave }
    }

    /// A restore that already changed something cannot just be dropped: that would leave half of each
    /// library. The library from before it is put back instead, at the next launch.
    func cancelStaged() {
        if FileManager.default.fileExists(atPath: startedURL.path), let before = try? Data(contentsOf: previousURL) {
            // First, because those files belong to the restore being dropped.
            removeWorkingFolders()
            try? write(before, stagedURL)
        } else {
            try? FileManager.default.removeItem(at: stagedURL)
        }
    }

    /// Replaces the library with the staged backup, or leaves it as it was. Runs before any store is made.
    ///
    /// Everything that needs disk space happens before the first change. After that files are only
    /// moved, and a move that fails is undone. Safe to interrupt: the staged file is removed last, so
    /// the next launch carries on from whichever files had been moved.
    @MainActor
    @discardableResult
    func applyStaged(now: Date = Date()) -> RestoreOutcome {
        guard let data = try? Data(contentsOf: stagedURL) else {
            // Left by a launch that ended between the last two lines below.
            try? FileManager.default.removeItem(at: startedURL)
            return .nothingStaged
        }
        guard let staged = try? read(data) else {
            cancelStaged()
            return .nothingStaged
        }
        let backup = withThisDevicesIDs(staged)
        let isContinuing = FileManager.default.fileExists(atPath: startedURL.path)

        do {
            if !isContinuing { try write(encoded(make(now: now)), previousURL) }
            if !isContinuing || !FileManager.default.fileExists(atPath: incomingURL.path) { try prepare(backup) }
            // Both only add records nothing uses yet, so they may stay if the restore stops here.
            try rememberRepositories(backup.repositories, at: now)
            try ServerStore.remember(backup.servers ?? [:], in: serversDirectory)
            if !isContinuing { try write(Data(), startedURL) }
        } catch {
            return isContinuing ? .unfinished : giveUp()
        }
        do { try swapFiles(for: backup) } catch {
            // An earlier launch got further than this one, so only the next can finish it.
            return !isContinuing && putFilesBack(from: backup) ? giveUp() : .unfinished
        }

        // It describes the library being replaced.
        LibraryImportReceiptFile(directory: directory).delete()
        for key in defaults.dictionaryRepresentation().keys where Self.isIncluded(key) { defaults.removeObject(forKey: key) }
        for (key, value) in backup.settings { defaults.set(value.object, forKey: key) }
        try? FileManager.default.removeItem(at: stagedURL)
        try? FileManager.default.removeItem(at: startedURL)
        removeWorkingFolders()
        return .restored
    }

    private func prepare(_ backup: LibraryBackup) throws {
        removeWorkingFolders()
        for folder in [incomingURL, replacedURL] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        for name in Self.fileNames {
            if let contents = backup.files[name] { try write(contents, incomingURL.appendingPathComponent(name)) }
        }
    }

    /// A file already swapped by an interrupted launch is skipped.
    private func swapFiles(for backup: LibraryBackup) throws {
        let files = FileManager.default
        for name in Self.fileNames {
            let current = directory.appendingPathComponent(name)
            let incoming = incomingURL.appendingPathComponent(name), replaced = replacedURL.appendingPathComponent(name)
            let isWaiting = files.fileExists(atPath: incoming.path)
            if backup.files[name] != nil, !isWaiting { continue }
            if files.fileExists(atPath: current.path) {
                if files.fileExists(atPath: replaced.path) { try files.removeItem(at: replaced) }
                try move(current, replaced)
            }
            if isWaiting { try move(incoming, current) }
        }
    }

    /// Whether the library is whole again.
    private func putFilesBack(from backup: LibraryBackup) -> Bool {
        let files = FileManager.default
        do {
            for name in Self.fileNames {
                let current = directory.appendingPathComponent(name)
                let incoming = incomingURL.appendingPathComponent(name), replaced = replacedURL.appendingPathComponent(name)
                let cameFromBackup = backup.files[name] != nil && !files.fileExists(atPath: incoming.path)
                if cameFromBackup { try move(current, incoming) }
                if files.fileExists(atPath: replaced.path) { try move(replaced, current) }
            }
            return true
        } catch { return false }
    }

    /// Ends a restore that has changed nothing. Trying again by itself at a later launch would
    /// replace what was read in between, so the reader starts it again.
    private func giveUp() -> RestoreOutcome {
        try? FileManager.default.removeItem(at: stagedURL)
        try? FileManager.default.removeItem(at: startedURL)
        removeWorkingFolders()
        return .unchanged
    }

    private func removeWorkingFolders() {
        try? FileManager.default.removeItem(at: incomingURL)
        try? FileManager.default.removeItem(at: replacedURL)
    }

    /// Every device makes up its own id for a repository and a server, and a title is found through
    /// it. One added here before the restore keeps its id, so the backup's titles are moved to that.
    @MainActor
    private func withThisDevicesIDs(_ backup: LibraryBackup) -> LibraryBackup {
        let here = knownRepositories()
        let servers = ServerStore.identities(in: serversDirectory)
        var ids: [UUID: UUID] = [:]
        // One id here stands for one id there. Two becoming the same would list a title twice.
        var taken = Set(backup.repositories.map(\.id)).union((backup.servers ?? [:]).values)
        func move(_ theirs: UUID, to own: UUID?) {
            guard let own, ids[theirs] == nil, taken.insert(own).inserted else { return }
            ids[theirs] = own
        }
        for theirs in backup.repositories where !here.contains(where: { $0.id == theirs.id }) {
            move(theirs.id, to: here.first { $0.url == theirs.url }?.id)
        }
        for (address, id) in (backup.servers ?? [:]).sorted(by: { $0.key < $1.key }) { move(id, to: servers[address]) }
        guard !ids.isEmpty else { return backup }

        // The ids are random, so finding one in the text means it is that id.
        func moved(_ text: String) -> String {
            ids.reduce(text) {
                $0.replacingOccurrences(of: $1.key.uuidString.lowercased(), with: $1.value.uuidString.lowercased())
            }
        }
        func moved(_ data: Data) -> Data { String(data: data, encoding: .utf8).map { Data(moved($0).utf8) } ?? data }
        var result = backup
        result.files = backup.files.mapValues { moved($0) }
        result.settings = Dictionary(backup.settings.map { key, value in
            switch value {
            case .data(let data): (moved(key), .data(moved(data)))
            case .string(let text): (moved(key), .string(moved(text)))
            case .strings(let texts): (moved(key), .strings(texts.map { moved($0) }))
            case .bool: (moved(key), value)
            }
        }, uniquingKeysWith: { first, _ in first })
        // The file was checked before its ids moved. A made-up one can become unsound by moving them,
        // and what the stores cannot load would stop every launch.
        return filesAreReadable(result.files) && settingsAreReadable(result.settings) ? result : backup
    }

    // MARK: - Repositories

    private func knownRepositories() -> [LibraryBackup.Repository] {
        guard let data = try? Data(contentsOf: repositoriesURL),
              let file = try? JSONDecoder().decode(RepositoryStorePersisted.self, from: data) else { return [] }
        return file.repositories.map { .init(id: $0.id, url: $0.indexURL, name: $0.name) }
    }

    /// Adds what the device has never seen, as removed records with no key, no bundle and no
    /// Source. A record it already has is left alone, trust included.
    private func rememberRepositories(_ repositories: [LibraryBackup.Repository], at date: Date) throws {
        var file = RepositoryStorePersisted(repositories: [], bundles: [], sources: [], updateStatuses: nil)
        if let data = try? Data(contentsOf: repositoriesURL) {
            // Unreadable is `RepositoryStore`'s to recover. Writing here would destroy it.
            guard let existing = try? JSONDecoder().decode(RepositoryStorePersisted.self, from: data) else { return }
            file = existing
        }
        let unknown = repositories.filter { candidate in
            candidate.url.scheme?.lowercased() == "https"
                && !file.repositories.contains { $0.id == candidate.id || $0.indexURL == candidate.url }
        }
        guard !unknown.isEmpty else { return }
        let added = unknown.map {
            RepositoryRecord(id: $0.id, indexURL: $0.url, name: $0.name, addedAt: date, lastRefreshedAt: nil,
                             state: .removed, format: 1)
        }
        let merged = RepositoryStorePersisted(repositories: file.repositories + added, bundles: file.bundles,
                                              sources: file.sources, updateStatuses: file.updateStatuses)
        try write(JSONEncoder().encode(merged), repositoriesURL)
    }

    // MARK: - Checking

    private static func items(in settings: [String: LibraryBackup.Value]) -> [LibraryItem]? {
        guard case .data(let data)? = settings["library.items"] else { return nil }
        return try? JSONDecoder().decode([LibraryItem].self, from: data)
    }

    @MainActor
    private func filesAreReadable(_ files: [String: Data]) -> Bool {
        (files["works.json"].map(WorkStore.canRead) ?? true)
            && (files["updates.json"].map(UpdateStateStore.canRead) ?? true)
            && (files["local-matches.json"].map(LocalMatchStore.canRead) ?? true)
            && (files["local-details.json"].map(LocalDetailsStore.canRead) ?? true)
            && (files[ReadMarkFile.name].map(ReadMarkFile.canRead) ?? true)
    }

    private func settingsAreReadable(_ settings: [String: LibraryBackup.Value]) -> Bool {
        func reads<T: Decodable>(_ key: String, as type: T.Type, where isSound: (T) -> Bool = { _ in true }) -> Bool {
            guard let value = settings[key] else { return true }
            guard case .data(let data) = value else { return false }
            return (try? JSONDecoder().decode(type, from: data)).map(isSound) ?? false
        }
        return reads("library.items", as: [LibraryItem].self, where: Self.areSound)
            && reads("library.collections", as: [LibraryCollection].self) {
                // A new collection is numbered after the last one.
                Set($0.map(\.id)).count == $0.count && $0.allSatisfy { (-1_000_000..<1_000_000).contains($0.sortOrder) }
            }
            && reads("history.entries", as: [ReadingEntry].self) {
                // Page numbers are added to on screen, so an absurd one could overflow.
                $0.allSatisfy { (0..<1_000_000).contains($0.page) && (0..<1_000_000).contains($0.pageCount) }
            }
            && reads("history.readMarks", as: [ReadMark].self)
    }

    /// Each title once, and imported comics named by an id that stays inside the library folder.
    private static func areSound(_ items: [LibraryItem]) -> Bool {
        let keys = items.map { ListingKey(sourceId: $0.sourceId ?? LegacySourceID.unattributed, mangaId: $0.id) }
        return Set(keys).count == keys.count
            && keys.allSatisfy { $0.sourceId != LocalSource.sourceID || LocalLibraryStore.isItemID($0.mangaId) }
    }
}
