import Foundation

enum RARArchiveError: Error, Equatable, Sendable {
    case corrupt
    case passwordProtected
    case multiVolume
    case cancelled
    case unsafePath(String)
    case unsupportedEntry(String)
    case sizeLimit(String)
    case compressionBomb(String)
    case unsupportedDictionary
}

/// Values mirrored from the pinned UnRAR `dll.hpp`. `CunrarArchiveDriver` checks them against
/// the C constants, so a drift fails loudly instead of silently changing a check.
enum RARConstants {
    static let archiveVolume: UInt32 = 0x0001       // ROADF_VOLUME
    static let archiveEncryptedHeaders: UInt32 = 0x0080 // ROADF_ENCHEADERS
    static let archiveFirstVolume: UInt32 = 0x0100  // ROADF_FIRSTVOLUME
    static let fileSplitBefore: UInt32 = 0x01        // RHDF_SPLITBEFORE
    static let fileSplitAfter: UInt32 = 0x02         // RHDF_SPLITAFTER
    static let fileEncrypted: UInt32 = 0x04          // RHDF_ENCRYPTED
    static let fileSolid: UInt32 = 0x10              // RHDF_SOLID
    static let fileDirectory: UInt32 = 0x20          // RHDF_DIRECTORY
    static let hostUnix: UInt32 = 3
    /// Advertised decoder dictionary ceiling. The C `DictSize` is in KiB.
    static let maxDictionaryBytes: UInt64 = 128 * 1024 * 1024
}

/// The C callback messages (`UNRARCALLBACK_MESSAGES`), in declaration order.
enum RARCallbackMessage: UInt32 {
    case changeVolume = 0, processData, needPassword, changeVolumeWide, needPasswordWide, largeDictionary
}

/// One header as read through the C API, in Swift types only.
struct RARRawHeader: Sendable, Equatable {
    var path: String
    var flags: UInt32
    var hostOS: UInt32
    var fileAttributes: UInt32
    var redirectType: UInt32
    var dictionarySizeKiB: UInt32
    var packedSize: UInt64
    var unpackedSize: UInt64
}

/// What a C status return means once the callback's own reason is taken into account.
struct RARStatusFailure: Error, Equatable, Sendable { let code: Int32 }

/// One open C handle. Every chunk the decoder produces is passed to `RARCallbackState`
/// before any byte is copied. Implementations must close the handle on deinit or `close()`.
protocol RARArchiveSession: AnyObject {
    var archiveFlags: UInt32 { get }
    /// `nil` at a clean end of archive; throws `RARStatusFailure` on any other status.
    func nextHeader() throws -> RARRawHeader?
    func skip() throws
    func test() throws
    func close()
}

enum RAROpenMode: Sendable { case list, extract }

protocol RARArchiveDriver: Sendable {
    func open(url: URL, mode: RAROpenMode, callback: RARCallbackState) throws -> RARArchiveSession
}

/// Handle-owned callback state. Synchronous; never crosses tasks. The first refusal reason
/// is remembered and wins over the C status that follows it.
final class RARCallbackState {
    private(set) var reason: RARArchiveError?
    /// Set when a prefix-only read has what it needs; the decoder is stopped, not failed.
    private(set) var satisfied = false
    private var prefixLimit: Int?
    private var delivered = 0
    private var entryRemaining: UInt64 = 0
    private var passRemaining: UInt64
    private var sink: ((UnsafeRawBufferPointer) -> Void)?
    private let isCancelled: () -> Bool

    init(passBudget: UInt64, isCancelled: @escaping () -> Bool = { Task.isCancelled }) {
        self.passRemaining = passBudget
        self.isCancelled = isCancelled
    }

    /// Prepares for one entry's output. `sink == nil` discards (solid predecessors).
    func begin(entryBudget: UInt64, prefixLimit: Int? = nil, sink: ((UnsafeRawBufferPointer) -> Void)?) {
        entryRemaining = entryBudget
        self.prefixLimit = prefixLimit
        delivered = 0
        self.sink = sink
    }

    /// Returns the C callback result: 1 to continue, -1 to stop.
    func handle(message: UInt32, data: UnsafeRawPointer?, length: Int) -> Int32 {
        guard reason == nil else { return -1 }
        switch RARCallbackMessage(rawValue: message) {
        case .processData:
            if isCancelled() { return refuse(.cancelled) }
            guard length >= 0 else { return refuse(.corrupt) }
            let count = UInt64(length)
            guard count <= entryRemaining else { return refuse(.sizeLimit("entry")) }
            guard count <= passRemaining else { return refuse(.sizeLimit("total")) }
            entryRemaining -= count
            passRemaining -= count
            if count > 0 {
                guard let data else { return refuse(.corrupt) }
                sink?(UnsafeRawBufferPointer(start: data, count: length))
            }
            delivered += length
            if let prefixLimit, delivered >= prefixLimit { satisfied = true; return -1 }
            return 1
        case .needPassword, .needPasswordWide: return refuse(.passwordProtected)
        case .changeVolume, .changeVolumeWide: return refuse(.multiVolume)
        case .largeDictionary: return refuse(.unsupportedDictionary)
        case nil: return refuse(.corrupt)
        }
    }

    func noteCancellationIfNeeded() { if reason == nil, isCancelled() { reason = .cancelled } }

    private func refuse(_ error: RARArchiveError) -> Int32 {
        if reason == nil { reason = error }
        return -1
    }
}

/// RAR through the import seam. Listing validates every header before any decoding; each
/// `data(for:)` opens a private handle, replays solid predecessors with discarded, budgeted,
/// cancellable output, and returns exactly one entry's bytes.
struct RARArchiveReader: LocalArchiveReading {
    let url: URL
    let limits: ZipArchiveReader.Limits
    let driver: RARArchiveDriver
    private let isCancelled: @Sendable () -> Bool
    private let listing: Listing

    struct Listing: Sendable {
        let entries: [LocalArchiveEntry]
        let headers: [RARRawHeader]
        let isSolid: Bool
    }

    init(url: URL, limits: ZipArchiveReader.Limits = ZipArchiveReader.Limits(),
         driver: RARArchiveDriver = CunrarArchiveDriver(),
         isCancelled: @escaping @Sendable () -> Bool = { Task.isCancelled }) throws {
        self.url = url
        self.limits = limits
        self.driver = driver
        self.isCancelled = isCancelled
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(UInt64.init) ?? 0
        guard size <= limits.maxArchiveSize else { throw RARArchiveError.sizeLimit(url.lastPathComponent) }
        self.listing = try Self.list(url: url, limits: limits, driver: driver)
    }

    func entries() -> [LocalArchiveEntry] { listing.entries }

    func chapters() throws -> [LocalArchiveChapter] {
        try PageSelector.select(entries: listing.entries.filter { !$0.isDirectory }, name: \.path) { entry in
            try read(entry, prefixLimit: 16)
        }.map { LocalArchiveChapter(name: $0.name, pages: $0.pages) }
    }

    func data(for entry: LocalArchiveEntry) throws -> Data { try read(entry, prefixLimit: nil) }

    /// One private handle per read. With `prefixLimit` the decoder stops once that many bytes
    /// of the requested entry have arrived (magic sniffing), instead of decoding all of it.
    private func read(_ entry: LocalArchiveEntry, prefixLimit: Int?) throws -> Data {
        guard listing.entries.indices.contains(entry.index), listing.entries[entry.index] == entry,
              !entry.isDirectory else { throw RARArchiveError.corrupt }
        let state = RARCallbackState(passBudget: limits.maxTotalUncompressedSize, isCancelled: isCancelled)
        var output = Data()
        let session = try Self.run(state) { try driver.open(url: url, mode: .extract, callback: state) }
        defer { session.close() }
        try Self.run(state) { try Self.refuseArchiveFlags(session.archiveFlags) }
        for index in 0...entry.index {
            if isCancelled() { throw RARArchiveError.cancelled }
            guard let header = try Self.run(state, { try session.nextHeader() }),
                  Self.sameMember(header, listing.headers[index]) else { throw state.reason ?? RARArchiveError.corrupt }
            if index == entry.index {
                output.reserveCapacity(Int(min(entry.uncompressedSize, 1 << 20)))
                state.begin(entryBudget: entry.uncompressedSize, prefixLimit: prefixLimit) { output.append(contentsOf: $0) }
                do { try Self.run(state) { try session.test() } } catch where state.satisfied && state.reason == nil {
                    return Data(output.prefix(prefixLimit ?? output.count))
                }
            } else if listing.isSolid && !listing.entries[index].isDirectory {
                state.begin(entryBudget: listing.entries[index].uncompressedSize, sink: nil)
                try Self.run(state) { try session.test() }
            } else {
                state.begin(entryBudget: 0, sink: nil)
                try Self.run(state) { try session.skip() }
            }
        }
        guard UInt64(output.count) == entry.uncompressedSize else { throw RARArchiveError.corrupt }
        return output
    }

    // MARK: Listing

    static func list(url: URL, limits: ZipArchiveReader.Limits, driver: RARArchiveDriver) throws -> Listing {
        let state = RARCallbackState(passBudget: 0)
        let session = try run(state) { try driver.open(url: url, mode: .list, callback: state) }
        defer { session.close() }
        try run(state) { try refuseArchiveFlags(session.archiveFlags) }
        var headers: [RARRawHeader] = []
        var entries: [LocalArchiveEntry] = []
        var seen = Set<String>()
        var total: UInt64 = 0
        var packedTotal: UInt64 = 0
        var isSolid = false
        while let header = try run(state, { try session.nextHeader() }) {
            guard entries.count < limits.maxEntryCount else { throw RARArchiveError.sizeLimit("entries") }
            let entry = try validate(header, index: entries.count, limits: limits)
            let key = entry.path.precomposedStringWithCanonicalMapping.lowercased()
            guard seen.insert(key).inserted else { throw RARArchiveError.unsafePath(entry.path) }
            if !entry.isDirectory {
                let (sum, overflow) = total.addingReportingOverflow(entry.uncompressedSize)
                guard !overflow, sum <= limits.maxTotalUncompressedSize else { throw RARArchiveError.sizeLimit("total") }
                total = sum
                packedTotal = packedTotal.addingReportingOverflow(entry.compressedSize).partialValue
            }
            isSolid = isSolid || header.flags & RARConstants.fileSolid != 0
            headers.append(header)
            entries.append(entry)
            try run(state) { try session.skip() }
        }
        if total > 0 {
            guard packedTotal > 0, total / packedTotal <= limits.maxCompressionRatio else {
                throw RARArchiveError.compressionBomb(url.lastPathComponent)
            }
        }
        return Listing(entries: entries, headers: headers, isSolid: isSolid)
    }

    /// The extract pass must meet the same members the listing validated.
    static func sameMember(_ lhs: RARRawHeader, _ rhs: RARRawHeader) -> Bool {
        lhs.path == rhs.path && lhs.unpackedSize == rhs.unpackedSize && lhs.redirectType == rhs.redirectType
            && lhs.dictionarySizeKiB <= rhs.dictionarySizeKiB
            && lhs.flags & RARConstants.fileDirectory == rhs.flags & RARConstants.fileDirectory
    }

    static func refuseArchiveFlags(_ flags: UInt32) throws {
        if flags & RARConstants.archiveEncryptedHeaders != 0 { throw RARArchiveError.passwordProtected }
        if flags & (RARConstants.archiveVolume | RARConstants.archiveFirstVolume) != 0 { throw RARArchiveError.multiVolume }
    }

    static func validate(_ header: RARRawHeader, index: Int, limits: ZipArchiveReader.Limits) throws -> LocalArchiveEntry {
        let path = header.path.replacingOccurrences(of: "\\", with: "/")
        if header.flags & (RARConstants.fileSplitBefore | RARConstants.fileSplitAfter) != 0 { throw RARArchiveError.multiVolume }
        if header.flags & RARConstants.fileEncrypted != 0 { throw RARArchiveError.passwordProtected }
        let (dictionary, overflow) = UInt64(header.dictionarySizeKiB).multipliedReportingOverflow(by: 1024)
        guard !overflow, dictionary <= RARConstants.maxDictionaryBytes else { throw RARArchiveError.unsupportedDictionary }
        try validatePath(path)
        guard header.redirectType == 0 else { throw RARArchiveError.unsupportedEntry(path) }
        let isDirectory = header.flags & RARConstants.fileDirectory != 0
        if header.hostOS == RARConstants.hostUnix {
            let type = header.fileAttributes & 0o170000
            guard type == (isDirectory ? 0o040000 : 0o100000) else { throw RARArchiveError.unsupportedEntry(path) }
        }
        if isDirectory {
            return LocalArchiveEntry(index: index, path: path, isDirectory: true, compressedSize: 0, uncompressedSize: 0)
        }
        guard header.unpackedSize <= limits.maxEntryUncompressedSize else { throw RARArchiveError.sizeLimit(path) }
        if header.unpackedSize > 0 && header.packedSize == 0 && header.flags & RARConstants.fileSolid == 0 {
            throw RARArchiveError.compressionBomb(path)
        }
        if header.flags & RARConstants.fileSolid == 0, header.packedSize > 0,
           header.unpackedSize / header.packedSize > limits.maxCompressionRatio {
            throw RARArchiveError.compressionBomb(path)
        }
        return LocalArchiveEntry(index: index, path: path, isDirectory: false,
                                 compressedSize: header.packedSize, uncompressedSize: header.unpackedSize)
    }

    static func validatePath(_ path: String) throws {
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        let hasDrive = components.contains { $0.count >= 2 && $0.first?.isLetter == true && $0.dropFirst().first == ":" }
        if path.isEmpty || path.unicodeScalars.contains(where: { $0.value == 0 }) || path.hasPrefix("/")
            || path.hasPrefix("//") || hasDrive || components.contains("..") {
            throw RARArchiveError.unsafePath(path)
        }
    }

    /// Runs one C-facing step, preferring the callback's remembered reason over a raw status.
    @discardableResult
    static func run<T>(_ state: RARCallbackState, _ body: () throws -> T) throws -> T {
        do {
            let value = try body()
            if state.satisfied, state.reason == nil { throw RARStatusFailure(code: 0) }
            if let reason = state.reason { throw reason }
            return value
        } catch let failure as RARStatusFailure {
            state.noteCancellationIfNeeded()
            if let reason = state.reason { throw reason }
            throw map(failure.code)
        } catch is CancellationError {
            throw RARArchiveError.cancelled
        }
    }

    static func map(_ code: Int32) -> RARArchiveError {
        switch code {
        case 22, 24: return .passwordProtected   // ERAR_MISSING_PASSWORD, ERAR_BAD_PASSWORD
        case 25: return .unsupportedDictionary   // ERAR_LARGE_DICT
        default: return .corrupt
        }
    }
}

/// At most one Cunrar archive open in the process at a time: the PPM sub-allocator is a
/// constant-bounded but large allocation, so RAR decoding is serialized. FIFO; a waiter
/// that is cancelled still waits its turn and then fails with cancellation.
actor RARDecodeGate {
    static let shared = RARDecodeGate()
    private var busy = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    var waiterCount: Int { waiters.count }
    var isBusy: Bool { busy }

    func acquire() async {
        if !busy { busy = true; return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func release() {
        if waiters.isEmpty { busy = false } else { waiters.removeFirst().resume() }
    }
}
