import Foundation
import Testing
import UIKit
@testable import Etoki

/// Fake C session over the `RARArchiveSession` boundary: emits each payload through the real
/// `RARCallbackState` in chunks, and stops the way UnRAR does when the callback returns -1.
final class FakeRARDriver: RARArchiveDriver, @unchecked Sendable {
    var headers: [RARRawHeader]
    var payloads: [Data]
    var archiveFlags: UInt32 = 0
    var chunkSize = 3
    var failHeaderAt: Int?
    var callbackMessage: RARCallbackMessage?
    /// Called with the member ordinal before a `test()` emits output (store-level tests).
    var onTest: ((Int) -> Void)?
    /// When set, the next `open` signals `opened` and then blocks until `release` is signalled.
    var holdOpen: (opened: DispatchSemaphore, release: DispatchSemaphore)?
    private(set) var log: [String] = []
    private(set) var openCount = 0
    private(set) var maxOpen = 0
    private let lock = NSLock()

    init(files: [(String, Data)], solid: Bool = false) {
        headers = files.map { RARArchiveReaderTests.header($0.0, size: UInt64($0.1.count), solid: solid) }
        payloads = files.map(\.1)
    }

    func record(_ entry: String) { lock.lock(); log.append(entry); lock.unlock() }
    func opened(_ delta: Int) { lock.lock(); openCount += delta; maxOpen = max(maxOpen, openCount); lock.unlock() }

    func open(url: URL, mode: RAROpenMode, callback: RARCallbackState) throws -> RARArchiveSession {
        opened(1)
        record("open \(mode)")
        if let hold = holdOpen { holdOpen = nil; hold.opened.signal(); hold.release.wait() }
        return Session(driver: self, callback: callback)
    }

    final class Session: RARArchiveSession {
        let driver: FakeRARDriver
        let callback: RARCallbackState
        var cursor = -1
        var closed = false
        init(driver: FakeRARDriver, callback: RARCallbackState) { self.driver = driver; self.callback = callback }
        var archiveFlags: UInt32 { driver.archiveFlags }
        func nextHeader() throws -> RARRawHeader? {
            cursor += 1
            if cursor == driver.failHeaderAt { throw RARStatusFailure(code: 12) }
            return cursor < driver.headers.count ? driver.headers[cursor] : nil
        }
        func skip() throws { driver.record("skip \(cursor)") }
        func test() throws {
            driver.record("test \(cursor)")
            driver.onTest?(cursor)
            if let message = driver.callbackMessage, callback.handle(message: message.rawValue, data: nil, length: 0) < 0 {
                throw RARStatusFailure(code: 21)
            }
            let payload = driver.payloads[cursor]
            var offset = 0
            while offset < payload.count {
                let chunk = payload[payload.startIndex + offset ..< payload.startIndex + min(payload.count, offset + driver.chunkSize)]
                let result = chunk.withUnsafeBytes {
                    callback.handle(message: RARCallbackMessage.processData.rawValue, data: $0.baseAddress, length: $0.count)
                }
                if result < 0 { throw RARStatusFailure(code: 21) }
                offset += chunk.count
            }
        }
        func close() { if !closed { closed = true; driver.opened(-1) } }
    }
}

@Suite struct RARArchiveReaderTests {
    static func header(_ path: String, size: UInt64, solid: Bool = false, flags: UInt32 = 0, hostOS: UInt32 = 3,
                       mode: UInt32 = 0o100644, redirect: UInt32 = 0, dictionaryKiB: UInt32 = 4096) -> RARRawHeader {
        RARRawHeader(path: path, flags: flags | (solid ? RARConstants.fileSolid : 0), hostOS: hostOS, fileAttributes: mode,
                     redirectType: redirect, dictionarySizeKiB: dictionaryKiB, packedSize: max(size / 2, 1), unpackedSize: size)
    }

    static func fixture(_ name: String) throws -> URL {
        try #require(Bundle(for: BundleAnchor.self).url(forResource: name, withExtension: "rar"))
    }

    static func png(_ red: CGFloat) -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 2, height: 3)).pngData { context in
            UIColor(red: red, green: 0.2, blue: 0.4, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 2, height: 3))
        }
    }

    private let url = URL(fileURLWithPath: "/dev/null")

    private func expectError(_ expected: RARArchiveError, _ body: () throws -> Void) {
        #expect(throws: expected) { try body() }
    }

    // MARK: Real fixtures (Unrar.swift 0.5.4, MIT; see Fixtures/RAR-PROVENANCE.md)

    @Test func rar5EntriesAndBytes() throws {
        let reader = try RARArchiveReader(url: Self.fixture("unrar-test"))
        let entries = reader.entries()
        #expect(entries.map(\.path) == ["README.md"])
        #expect(entries.first?.uncompressedSize == 40)
        let bytes = try reader.data(for: try #require(entries.first))
        #expect(String(decoding: bytes, as: UTF8.self) == "# Unrar\n\nA description of this package.\n")
    }

    @Test(arguments: ["unrar-multibyte.v4", "unrar-multibyte"])
    func rar4AndRAR5MultibyteTrees(name: String) throws {
        let reader = try RARArchiveReader(url: Self.fixture(name))
        let files = reader.entries().filter { !$0.isDirectory }
        #expect(Set(files.map(\.path)) == ["アーカイブ/サンプル.txt", "アーカイブ/フォルダ/サンプル.txt"])
        #expect(reader.entries().filter(\.isDirectory).count == 2)
        for file in files {
            #expect(String(decoding: try reader.data(for: file), as: UTF8.self) == "こんにちは")
        }
        #expect(try reader.chapters().isEmpty)
    }

    @Test func blake2ChecksummedArchiveDecodes() throws {
        let reader = try RARArchiveReader(url: Self.fixture("unrar-blake2"))
        #expect(reader.entries().map(\.path) == ["README.md", "LICENSE.txt"])
        let license = try reader.data(for: reader.entries()[1])
        #expect(license.count == 1062)
        #expect(String(decoding: license, as: UTF8.self).hasPrefix("MIT License"))
    }

    @Test func encryptedFixturesAreRefused() throws {
        expectError(.passwordProtected) { _ = try RARArchiveReader(url: Self.fixture("unrar-encrypted-header")) }
        expectError(.passwordProtected) { _ = try RARArchiveReader(url: Self.fixture("unrar-encrypted")) }
    }

    /// The library is built without its encryption code, which on its own would stop marking
    /// a password-protected RAR 5 as protected. Our copy restores the mark (ETOKI-CHANGES.md).
    @Test(arguments: ["unrar-encrypted.v5", "unrar-encrypted-header.v5"])
    func encryptedRAR5IsStillRefusedAsPasswordProtected(name: String) throws {
        expectError(.passwordProtected) { _ = try RARArchiveReader(url: Self.fixture(name)) }
    }

    @Test func solidRAR5DecodesALaterEntry() throws {
        let reader = try RARArchiveReader(url: Self.fixture("unrar-solid"))
        let headers = try RARArchiveReader.list(url: Self.fixture("unrar-solid"), limits: .init(), driver: CunrarArchiveDriver())
        #expect(headers.isSolid)
        #expect(reader.entries().map(\.path) == ["README.md", "LICENSE.txt"])
        let license = try reader.data(for: reader.entries()[1])
        #expect(license == (try RARArchiveReader(url: Self.fixture("unrar-blake2")).data(for: reader.entries()[1])))
        #expect(license.count == 1062)
    }

    @Test func corruptFixturesFailWithoutPartialSuccess() throws {
        expectError(.corrupt) { _ = try RARArchiveReader(url: Self.fixture("unrar-brokenheader")) }
        let reader = try RARArchiveReader(url: Self.fixture("unrar-badcrc"))
        expectError(.corrupt) { _ = try reader.data(for: reader.entries()[0]) }
    }

    // MARK: Boundary fakes

    @Test func fakePagesSelectAndExtractPerEntry() throws {
        let driver = FakeRARDriver(files: [("b/2.png", Self.png(0.2)), ("b/10.png", Self.png(0.3)), ("a.png", Self.png(0.1)),
                                           (".hidden.png", Self.png(0.4)), ("notes.txt", Data("x".utf8))])
        let reader = try RARArchiveReader(url: url, driver: driver)
        let chapters = try reader.chapters()
        #expect(chapters.map(\.name) == ["Root", "b"])
        #expect(chapters[1].pages.map(\.path) == ["b/2.png", "b/10.png"])
        #expect(try reader.data(for: chapters[1].pages[1]) == Self.png(0.3))
    }

    @Test func solidLaterPageMatchesOriginalBytes() throws {
        let driver = FakeRARDriver(files: [("1.png", Self.png(0.1)), ("2.png", Self.png(0.2)), ("3.png", Self.png(0.3))], solid: true)
        let reader = try RARArchiveReader(url: url, driver: driver)
        #expect(try reader.data(for: reader.entries()[2]) == Self.png(0.3))
        #expect(driver.log.suffix(4) == ["open extract", "test 0", "test 1", "test 2"])
        #expect(driver.openCount == 0)
    }

    @Test func nonSolidPredecessorsAreSkipped() throws {
        let driver = FakeRARDriver(files: [("1.png", Self.png(0.1)), ("2.png", Self.png(0.2))])
        let reader = try RARArchiveReader(url: url, driver: driver)
        _ = try reader.data(for: reader.entries()[1])
        #expect(driver.log.suffix(3) == ["open extract", "skip 0", "test 1"])
    }

    @Test func solidReplayIsBudgetedAndCancellable() throws {
        // A predecessor that produces more than it declared is stopped during replay.
        let driver = FakeRARDriver(files: [("1.png", Data(count: 30)), ("2.png", Self.png(0.2))], solid: true)
        driver.headers[0].unpackedSize = 10
        let reader = try RARArchiveReader(url: url, driver: driver)
        expectError(.sizeLimit("entry")) { _ = try reader.data(for: reader.entries()[1]) }

        // Cancellation observed by the callback during replay, before the requested entry.
        let clean = FakeRARDriver(files: [("1.png", Data(count: 30)), ("2.png", Self.png(0.2))], solid: true)
        let flag = CancelFlag()
        let cancellable = try RARArchiveReader(url: url, driver: clean, isCancelled: { flag.value })
        clean.chunkSize = 30
        flag.trip(after: 1)
        expectError(.cancelled) { _ = try cancellable.data(for: cancellable.entries()[1]) }
        #expect(!clean.log.contains("test 1"))
    }

    @Test func outputBudgetStopsBeforeCopy() {
        var copied = 0
        let state = RARCallbackState(passBudget: 100, isCancelled: { false })
        state.begin(entryBudget: 4) { copied += $0.count }
        let bytes: [UInt8] = [1, 2, 3, 4, 5]
        let result = bytes.withUnsafeBytes {
            state.handle(message: RARCallbackMessage.processData.rawValue, data: $0.baseAddress, length: 5)
        }
        #expect(result == -1)
        #expect(copied == 0)
        #expect(state.reason == .sizeLimit("entry"))

        let pass = RARCallbackState(passBudget: 3, isCancelled: { false })
        pass.begin(entryBudget: 10) { copied += $0.count }
        let total = bytes.withUnsafeBytes {
            pass.handle(message: RARCallbackMessage.processData.rawValue, data: $0.baseAddress, length: 4)
        }
        #expect(total == -1)
        #expect(copied == 0)
        #expect(pass.reason == .sizeLimit("total"))
    }

    @Test func volumeAndPasswordCallbacksRefuse() {
        for (message, reason) in [(RARCallbackMessage.needPassword, RARArchiveError.passwordProtected),
                                  (.needPasswordWide, .passwordProtected), (.changeVolume, .multiVolume),
                                  (.changeVolumeWide, .multiVolume), (.largeDictionary, .unsupportedDictionary)] {
            let state = RARCallbackState(passBudget: 0, isCancelled: { false })
            #expect(state.handle(message: message.rawValue, data: nil, length: 0) == -1)
            #expect(state.reason == reason)
        }
        let driver = FakeRARDriver(files: [("1.png", Self.png(0.1))])
        driver.callbackMessage = .needPasswordWide
        let reader = try? RARArchiveReader(url: url, driver: driver)
        expectError(.passwordProtected) { _ = try reader?.data(for: reader!.entries()[0]) }
    }

    @Test func rejectsUnsafeArchives() {
        let cases: [(RARRawHeader, RARArchiveError)] = [
            (Self.header("a.png", size: 4, flags: RARConstants.fileSplitAfter), .multiVolume),
            (Self.header("a.png", size: 4, flags: RARConstants.fileSplitBefore), .multiVolume),
            (Self.header("a.png", size: 4, flags: RARConstants.fileEncrypted), .passwordProtected),
            (Self.header("link.png", size: 4, redirect: 2), .unsupportedEntry("link.png")),
            (Self.header("sym.png", size: 4, mode: 0o120777), .unsupportedEntry("sym.png")),
            (Self.header("dev.png", size: 4, mode: 0o020644), .unsupportedEntry("dev.png")),
            (Self.header("../up.png", size: 4), .unsafePath("../up.png")),
            (Self.header("/abs.png", size: 4), .unsafePath("/abs.png")),
            (Self.header("C:\\x.png", size: 4), .unsafePath("C:/x.png")),
        ]
        for (header, error) in cases {
            let driver = FakeRARDriver(files: [("a.png", Data(count: 4))])
            driver.headers = [header]
            expectError(error) { _ = try RARArchiveReader(url: url, driver: driver) }
        }
        for flags in [RARConstants.archiveVolume, RARConstants.archiveFirstVolume] {
            let driver = FakeRARDriver(files: [("a.png", Data(count: 4))])
            driver.archiveFlags = flags
            expectError(.multiVolume) { _ = try RARArchiveReader(url: url, driver: driver) }
        }
        let encrypted = FakeRARDriver(files: [("a.png", Data(count: 4))])
        encrypted.archiveFlags = RARConstants.archiveEncryptedHeaders
        expectError(.passwordProtected) { _ = try RARArchiveReader(url: url, driver: encrypted) }
    }

    @Test func rejectsUnsupportedDictionaryBeforeDecode() throws {
        let driver = FakeRARDriver(files: [("a.png", Data(count: 4)), ("b.png", Data(count: 4))])
        driver.headers[1].dictionarySizeKiB = 128 * 1024 + 1
        expectError(.unsupportedDictionary) { _ = try RARArchiveReader(url: url, driver: driver) }
        #expect(!driver.log.contains { $0.hasPrefix("test") })
        driver.headers[1].dictionarySizeKiB = 128 * 1024
        _ = try RARArchiveReader(url: url, driver: driver)
        driver.headers[1].dictionarySizeKiB = .max
        expectError(.unsupportedDictionary) { _ = try RARArchiveReader(url: url, driver: driver) }
    }

    @Test func duplicatePathsAreRejected() {
        let driver = FakeRARDriver(files: [("Page.png", Data(count: 4)), ("page.PNG", Data(count: 4))])
        expectError(.unsafePath("page.PNG")) { _ = try RARArchiveReader(url: url, driver: driver) }
        let composed = FakeRARDriver(files: [("caf\u{e9}.png", Data(count: 4)), ("cafe\u{301}.png", Data(count: 4))])
        expectError(.unsafePath("cafe\u{301}.png")) { _ = try RARArchiveReader(url: url, driver: composed) }
    }

    @Test func entryCountStopsBeforeAppend() {
        let driver = FakeRARDriver(files: (0..<3).map { ("\($0).png", Data(count: 4)) })
        var limits = ZipArchiveReader.Limits()
        limits.maxEntryCount = 2
        expectError(.sizeLimit("entries")) { _ = try RARArchiveReader(url: url, limits: limits, driver: driver) }
        limits.maxEntryCount = 3
        #expect((try? RARArchiveReader(url: url, limits: limits, driver: driver)) != nil)
    }

    @Test func declaredSizesAndRatioAreLimited() {
        var limits = ZipArchiveReader.Limits()
        limits.maxEntryUncompressedSize = 8
        expectError(.sizeLimit("big.png")) {
            _ = try RARArchiveReader(url: url, limits: limits, driver: FakeRARDriver(files: [("big.png", Data(count: 9))]))
        }
        limits = ZipArchiveReader.Limits()
        limits.maxTotalUncompressedSize = 10
        expectError(.sizeLimit("total")) {
            _ = try RARArchiveReader(url: url, limits: limits, driver: FakeRARDriver(files: [("a.png", Data(count: 6)), ("b.png", Data(count: 6))]))
        }
        let bomb = FakeRARDriver(files: [("bomb.png", Data(count: 4))])
        bomb.headers[0].packedSize = 0
        expectError(.compressionBomb("bomb.png")) { _ = try RARArchiveReader(url: url, driver: bomb) }
        let ratio = FakeRARDriver(files: [("ratio.png", Data(count: 4))])
        ratio.headers[0].unpackedSize = 20_003
        ratio.headers[0].packedSize = 2
        expectError(.compressionBomb("ratio.png")) { _ = try RARArchiveReader(url: url, driver: ratio) }
    }

    @Test func listingErrorDoesNotReturnPartialSuccess() {
        let driver = FakeRARDriver(files: [("a.png", Data(count: 4)), ("b.png", Data(count: 4))])
        driver.failHeaderAt = 1
        expectError(.corrupt) { _ = try RARArchiveReader(url: url, driver: driver) }
        #expect(driver.openCount == 0)
    }

    @Test func outputShorterThanDeclaredFails() throws {
        let driver = FakeRARDriver(files: [("a.png", Data(count: 4))])
        driver.headers[0].unpackedSize = 6
        let reader = try RARArchiveReader(url: url, driver: driver)
        expectError(.corrupt) { _ = try reader.data(for: reader.entries()[0]) }
    }
}

final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var calls = 0
    private var limit = Int.max
    func trip(after count: Int) { lock.lock(); limit = count; calls = 0; lock.unlock() }
    var value: Bool { lock.lock(); defer { lock.unlock() }; calls += 1; return calls > limit }
}

final class BundleAnchor {}

