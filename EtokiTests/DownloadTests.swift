//
//  DownloadTests.swift
//  EtokiTests
//
//  Downloaded chapters: files, queue, and reading them back (ADR-0034).
//

import Foundation
import SwiftUI
import UIKit
import XCTest
@testable import Etoki

final class DownloadPolicyTests: XCTestCase {
    func testEverySourceIsAllowedExceptImportedFiles() {
        XCTAssertEqual(DownloadPolicy.current, .everySource)
        XCTAssertTrue(DownloadPolicy.everySource.allows(sourceID: "plugin"))
        XCTAssertTrue(DownloadPolicy.everySource.allows(sourceID: "server:1"))
        XCTAssertFalse(DownloadPolicy.everySource.allows(sourceID: LocalSource.sourceID))
    }

    func testTheSwitchNarrowsOrStopsDownloads() {
        XCTAssertTrue(DownloadPolicy.ownServersOnly.allows(sourceID: "server:1"))
        XCTAssertFalse(DownloadPolicy.ownServersOnly.allows(sourceID: "plugin"))
        XCTAssertFalse(DownloadPolicy.off.allows(sourceID: "server:1"))
    }

    func testNetworkRules() {
        XCTAssertNil(DownloadNetwork.wifi.hold(allowsMobileData: false))
        XCTAssertEqual(DownloadNetwork.mobile.hold(allowsMobileData: false), .waitingForWiFi)
        XCTAssertNil(DownloadNetwork.mobile.hold(allowsMobileData: true))
        XCTAssertEqual(DownloadNetwork.lowData.hold(allowsMobileData: true), .lowDataMode)
        XCTAssertEqual(DownloadNetwork.offline.hold(allowsMobileData: true), .offline)
        XCTAssertEqual(DownloadNetworkMonitor.network(isSatisfied: true, isExpensive: true, isConstrained: true), .lowData)
        XCTAssertEqual(DownloadNetworkMonitor.network(isSatisfied: true, isExpensive: true, isConstrained: false), .mobile)
        XCTAssertEqual(DownloadNetworkMonitor.network(isSatisfied: false, isExpensive: false, isConstrained: false), .offline)
    }

    func testUnreadSelectionTakesOneCopyOfEachNumberOldestFirst() {
        let chapters = [("c3", "3"), ("c2b", "2"), ("c2a", "2"), ("c1", "1"), ("x", "Extra")]
            .map { Chapter(id: $0.0, number: $0.1, title: nil) }
        let all = DownloadSelection.unread(in: chapters, isRead: { $0.id == "c1" }, isTaken: { _ in false })
        XCTAssertEqual(all.map(\.id), ["c2b", "c3", "x"])
        let next = DownloadSelection.unread(in: chapters, limit: 1, isRead: { _ in false }, isTaken: { _ in false })
        XCTAssertEqual(next.map(\.id), ["c1"])
        let taken = DownloadSelection.unread(in: chapters, isRead: { _ in false }, isTaken: { $0.id == "c2a" })
        XCTAssertEqual(taken.map(\.id), ["c1", "c3", "x"], "a saved copy of chapter 2 stands for the other copy")
    }

    func testFailuresSayWhetherAnotherTryCanHelp() {
        XCTAssertNil(DownloadFailure(ExtensionSourceError.invocation(.interactionRequired)).wait(afterTry: 1))
        XCTAssertNil(DownloadFailure(ImageFetchError.signInRequired).wait(afterTry: 1))
        XCTAssertNil(DownloadFailure(ReaderError.noPages).wait(afterTry: 1))
        let refused = DownloadFailure(HostCapabilityError(code: .policyDenied, message: "private address"))
        XCTAssertNil(refused.wait(afterTry: 1))
        XCTAssertEqual(refused.message, "Etoki couldn't load this chapter's pages safely.")
        XCTAssertNotNil(DownloadFailure(HostCapabilityError(code: .network, message: "dns")).wait(afterTry: 1))
        XCTAssertEqual(DownloadFailure(URLError(.timedOut)).wait(afterTry: 1), 2)
        XCTAssertEqual(DownloadFailure(URLError(.timedOut)).wait(afterTry: 2), 8)
        XCTAssertEqual(DownloadFailure(ExtensionSourceError.rateLimited(retryAfterSeconds: 90)).wait(afterTry: 1), 90)
        XCTAssertEqual(DownloadFailure(ExtensionSourceError.rateLimited(retryAfterSeconds: 9000)).wait(afterTry: 1), 300)
    }
}

final class DownloadFilesTests: XCTestCase {
    private let listing = ListingKey(sourceId: "s", mangaId: "m")
    private var chapter: SavedChapterInfo { SavedChapterInfo(Chapter(id: "c1", number: "1", title: nil)) }
    private var key: DownloadKey { DownloadKey(listing: listing, chapterID: "c1") }

    private func makeFiles(space: UInt64 = .max) -> DownloadFiles {
        DownloadFiles(root: makeTestDirectory("Downloads"), availableCapacity: { _ in space })
    }

    private func saveChapter(_ key: DownloadKey, in files: DownloadFiles) throws -> SavedChapterManifest {
        try files.save(SavedTitle(manga: downloadManga(source: key.sourceID, id: key.mangaID), sourceName: "S", chapters: [chapter]))
        _ = try files.beginPartial(key, pages: ["0001-a", "0002-b"])
        try files.writePage(Data([1, 2]), named: "0001-a", of: key)
        try files.writePage(Data([3]), named: "0002-b", of: key)
        return try files.finish(key, chapter: chapter, pages: ["0001-a", "0002-b"], now: Date(timeIntervalSince1970: 0))
    }

    func testTheFolderIsKeptOutOfDeviceBackups() throws {
        let files = makeFiles()
        try files.prepare()
        XCTAssertEqual(try files.root.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)
    }

    func testAFinishedChapterIsFoundAgainAfterARelaunch() throws {
        let files = makeFiles()
        try files.prepare()
        let manifest = try saveChapter(key, in: files)
        XCTAssertEqual(manifest.bytes, 3)
        let loaded = DownloadFiles(root: files.root).load()
        XCTAssertEqual(loaded.chapters, [key: manifest])
        XCTAssertEqual(loaded.titles[listing]?.chapters, [chapter])
        XCTAssertEqual(try files.pageURLs(for: manifest)?.map { try Data(contentsOf: $0) }, [Data([1, 2]), Data([3])])
    }

    func testAnUnfinishedChapterIsNotADownload() throws {
        let files = makeFiles()
        try files.prepare()
        try files.save(SavedTitle(manga: downloadManga(), sourceName: "S", chapters: [chapter]))
        _ = try files.beginPartial(key, pages: ["0001-a", "0002-b"])
        try files.writePage(Data([1]), named: "0001-a", of: key)
        XCTAssertTrue(files.load().chapters.isEmpty)
    }

    func testAChapterMissingAPageIsNotADownloadAndIsNotDeleted() throws {
        let files = makeFiles()
        try files.prepare()
        let manifest = try saveChapter(key, in: files)
        let pages = try XCTUnwrap(files.pageURLs(for: manifest))
        try FileManager.default.removeItem(at: pages[0])
        XCTAssertNil(files.pageURLs(for: manifest))
        XCTAssertTrue(files.load().chapters.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: pages[1].path), "reading the list never deletes")
    }

    func testPagesAreKeptOnlyForTheSamePageList() throws {
        let files = makeFiles()
        try files.prepare()
        _ = try files.beginPartial(key, pages: ["0001-a", "0002-b"])
        try files.writePage(Data([1]), named: "0001-a", of: key)
        XCTAssertEqual(try files.beginPartial(key, pages: ["0001-a", "0002-b"]), ["0001-a"])
        XCTAssertEqual(try files.beginPartial(key, pages: ["0001-a", "0002-c"]), [])
        XCTAssertEqual(try files.beginPartial(key, pages: ["0001-a", "0002-c"]), [], "the old page really went")
    }

    func testPageNamesIgnoreAChangingTokenButNotADifferentPage() throws {
        let first = try [XCTUnwrap(URL(string: "https://a.test/token1/1.jpg")), XCTUnwrap(URL(string: "https://a.test/token1/2.jpg"))]
        let again = try [XCTUnwrap(URL(string: "https://b.test/token2/1.jpg")), XCTUnwrap(URL(string: "https://b.test/token2/2.jpg"))]
        XCTAssertEqual(DownloadFiles.pageNames(for: first), DownloadFiles.pageNames(for: again))
        XCTAssertNotEqual(DownloadFiles.pageNames(for: first), DownloadFiles.pageNames(for: Array(first.reversed())))
    }

    func testDeletingAChapterLeavesItsNeighboursAlone() throws {
        let files = makeFiles()
        try files.prepare()
        let other = DownloadKey(listing: listing, chapterID: "c2")
        let otherTitle = DownloadKey(listing: ListingKey(sourceId: "s2", mangaId: "m"), chapterID: "c1")
        for key in [key, other, otherTitle] { _ = try saveChapter(key, in: files) }
        try files.deleteChapter(key)
        XCTAssertEqual(Set(files.load().chapters.keys), [other, otherTitle])
        try files.deleteTitle(listing)
        XCTAssertEqual(Set(files.load().chapters.keys), [otherTitle])
    }

    func testSpaceFloor() throws {
        XCTAssertTrue(makeFiles(space: DownloadFiles.spaceFloor).hasRoom())
        XCTAssertFalse(makeFiles(space: DownloadFiles.spaceFloor - 1).hasRoom())
        let unknown = DownloadFiles(root: makeTestDirectory("Downloads"), availableCapacity: { _ in throw CocoaError(.fileReadUnknown) })
        XCTAssertFalse(unknown.hasRoom())
        let full = makeFiles(space: 0)
        try full.prepare()
        _ = try full.beginPartial(key, pages: ["0001-a"])
        XCTAssertThrowsError(try full.writePage(Data([1]), named: "0001-a", of: key)) {
            XCTAssertEqual($0 as? DownloadError, .noSpace)
        }
    }
}

@MainActor
final class DownloadCenterTests: XCTestCase {
    private var root: URL!
    private var defaults: UserDefaults!
    private let web = FakeWeb()
    private let network = FakeNetwork()
    private let chapters = (1...4).map { Chapter(id: "c\($0)", number: "\($0)", title: nil) }

    override func setUp() async throws {
        root = makeTestDirectory("DownloadCenter")
        defaults = makeTestDefaults("DownloadCenter")
    }

    private func makeCenter(_ sources: [MangaSource], policy: DownloadPolicy = .everySource,
                            space: @escaping @Sendable () -> UInt64 = { .max },
                            backgroundTime: DownloadCenter.BackgroundTime = .init(begin: { _ in 1 }, end: { _ in }),
                            backgroundRun: FakeBackgroundRun? = nil
    ) -> (DownloadCenter, SourceRegistry) {
        let registry = SourceRegistry(sources: [], defaults: defaults)
        registry.setInstalledSources(sources)
        let web = web
        let cache = ImageCache(directory: root.appendingPathComponent("cache"), retryBaseDelay: 0, resolver: PublicImageResolver(),
                               fetcher: { try await web.fetch($0) })
        let files = DownloadFiles(root: root.appendingPathComponent("Downloads"), availableCapacity: { _ in space() })
        let center = DownloadCenter(files: files, registry: registry, imageCache: cache, defaults: defaults, policy: policy,
                                    monitor: network, backgroundTime: backgroundTime,
                                    backgroundRun: backgroundRun, sleep: { _ in })
        center.start()
        return (center, registry)
    }

    private func wait(_ what: String, _ condition: @MainActor () async -> Bool) async {
        for _ in 0..<2000 {
            if await condition() { return }
            try? await Task.sleep(for: .milliseconds(5))
        }
        XCTFail("timed out: \(what)")
    }

    func testAChapterDownloadsAndOpensWithNoNetworkAndNoSource() async throws {
        let manga = downloadManga()
        let (center, registry) = makeCenter([FakeDownloadSource()])
        network.set(.wifi)
        center.download([chapters[0]], of: manga, allChapters: chapters)
        await wait("saved") { center.state(of: chapters[0], in: ListingKey(manga)) == .saved }
        XCTAssertTrue(center.jobs.isEmpty)

        network.set(.offline)
        await web.goOffline()
        registry.setInstalledSources([])
        let source = try XCTUnwrap(center.readerSource(for: manga))
        let model = ReaderViewModel(manga: manga, chapter: chapters[0], chapters: [], initialPosition: ReadingPosition(page: 0),
                                    source: source, imageCache: ImageCache(directory: root.appendingPathComponent("cache2")))
        await model.begin()
        XCTAssertEqual(model.pages.count, 3)
        XCTAssertNil(model.errorMessage)
        for case .image(let url) in model.pages { XCTAssertTrue(url.isFileURL) }
        XCTAssertEqual(model.nextChapter?.id, "c2", "a chapter that is not saved is named, not skipped")
        await model.loadNext()
        XCTAssertEqual(model.currentChapter.id, "c1")
        XCTAssertEqual(model.errorMessage, "Couldn't load the next chapter. " + DownloadError.notSaved.localizedDescription,
                       "it says why, not just that it failed")
    }

    func testASavedChapterNeverStandsInForAnotherListing() async throws {
        let manga = downloadManga()
        let (center, _) = makeCenter([FakeDownloadSource(), FakeDownloadSource(id: "other")])
        network.set(.wifi)
        center.download([chapters[0]], of: manga, allChapters: chapters)
        await wait("saved") { center.state(of: chapters[0], in: ListingKey(manga)) == .saved }
        let other = ListingKey(sourceId: "other", mangaId: manga.id)
        XCTAssertEqual(center.state(of: chapters[0], in: other), .none)
        XCTAssertFalse(center.readerSource(for: manga.relisted(as: other)) is DownloadAwareSource)
        XCTAssertNil(center.pages(for: DownloadKey(listing: other, chapterID: "c1")))
    }

    func testPagesAreAskedForWithTheSourcesOwnReferer() async throws {
        let fetcher = RefererRequestFetcher()
        let registry = SourceRegistry(sources: [], defaults: defaults)
        var source = FakeDownloadSource()
        source.pageImagePolicy = try imageRefererFixture()
        source.host = "cdn.test"
        registry.setInstalledSources([source])
        let cache = ImageCache(directory: root.appendingPathComponent("referer"), retryBaseDelay: 0,
                               resolver: PublicImageResolver(), sessionFetcher: fetcher)
        let center = DownloadCenter(files: DownloadFiles(root: root.appendingPathComponent("Downloads")), registry: registry,
                                    imageCache: cache, defaults: defaults, policy: .everySource, monitor: network,
                                    backgroundTime: .init(begin: { _ in 1 }, end: { _ in }), sleep: { _ in })
        center.start()
        network.set(.wifi)
        center.download([chapters[0]], of: downloadManga(), allChapters: chapters)
        await wait("saved") { center.saved.count == 1 }
        let referers = await fetcher.requests.map { $0.value(forHTTPHeaderField: "Referer") }
        XCTAssertEqual(referers, Array(repeating: "https://site.test/", count: 3))
    }

    func testWaitsForWiFiThenRuns() async {
        let manga = downloadManga()
        let (center, _) = makeCenter([FakeDownloadSource()])
        network.set(.mobile)
        center.download([chapters[0]], of: manga, allChapters: chapters)
        XCTAssertEqual(center.hold, .waitingForWiFi)
        XCTAssertNil(center.active)
        center.allowsMobileData = true
        await wait("saved") { center.saved.count == 1 }
    }

    func testPauseKeepsThePagesItHasAndResumeAsksOnlyForTheRest() async {
        let manga = downloadManga()
        let (center, _) = makeCenter([FakeDownloadSource()])
        await web.hold("c1-3.png")
        network.set(.wifi)
        center.download([chapters[0]], of: manga, allChapters: chapters)
        await wait("two pages") { center.active?.done == 2 }
        center.pause()
        XCTAssertNil(center.active)
        XCTAssertEqual(center.state(of: chapters[0], in: ListingKey(manga)), .waiting)
        await web.release()
        center.resume()
        await wait("saved") { center.saved.count == 1 }
        let first = await web.count("c1-1.png")
        XCTAssertEqual(first, 1)
    }

    func testTheQueueSurvivesARelaunch() async {
        let manga = downloadManga()
        let (center, _) = makeCenter([FakeDownloadSource()])
        center.pause()
        center.download(Array(chapters.prefix(2)), of: manga, allChapters: chapters)
        let (again, _) = makeCenter([FakeDownloadSource()])
        XCTAssertEqual(again.jobs.map(\.key.chapterID), ["c1", "c2"])
        XCTAssertTrue(again.isPaused)
        XCTAssertEqual(again.titles[ListingKey(manga)]?.manga.title, manga.title)
    }

    func testAFailedChapterIsTriedThreeTimesThenTheNextOneRuns() async {
        let manga = downloadManga()
        let (center, _) = makeCenter([FakeDownloadSource()])
        await web.fail("c1-2.png")
        network.set(.wifi)
        center.download(Array(chapters.prefix(2)), of: manga, allChapters: chapters)
        await wait("second saved") { center.saved.count == 1 }
        let tries = await web.count("c1-2.png")
        XCTAssertEqual(tries, DownloadCenter.maximumAttempts)
        guard case .failed = center.state(of: chapters[0], in: ListingKey(manga)) else { return XCTFail("should have failed") }
        await web.fail(nil)
        center.retry([DownloadKey(listing: ListingKey(manga), chapterID: "c1")])
        await wait("both saved") { center.saved.count == 2 }
    }

    func testThreeFailuresInARowPauseThatSourceOnly() async {
        let bad = downloadManga(), good = downloadManga(source: "good", id: "g")
        let (center, _) = makeCenter([FakeDownloadSource(failsPages: true), FakeDownloadSource(id: "good")])
        network.set(.wifi)
        center.download(chapters, of: bad, allChapters: chapters)
        center.download([chapters[0]], of: good, allChapters: chapters)
        await wait("the good source finished") { center.saved.count == 1 }
        XCTAssertEqual(center.pausedSources, ["src"])
        XCTAssertEqual(center.state(of: chapters[3], in: ListingKey(bad)), .waiting)
    }

    func testLowSpaceStopsTheQueueAndKeepsTheChapterWaiting() async {
        let space = Box(UInt64(0))
        let manga = downloadManga()
        let (center, _) = makeCenter([FakeDownloadSource()], space: { space.value })
        network.set(.wifi)
        center.download([chapters[0]], of: manga, allChapters: chapters)
        await wait("held") { center.hold == .noSpace }
        XCTAssertEqual(center.state(of: chapters[0], in: ListingKey(manga)), .waiting)
        space.value = .max
        center.resume()
        await wait("saved") { center.saved.count == 1 }
    }

    func testADisabledSourceWaitsAndContinuesWhenItReturns() async {
        let manga = downloadManga()
        let (center, registry) = makeCenter([])
        network.set(.wifi)
        center.download([chapters[0]], of: manga, allChapters: chapters)
        XCTAssertEqual(center.state(of: chapters[0], in: ListingKey(manga)), .waiting)
        registry.setInstalledSources([FakeDownloadSource()])
        await wait("saved") { center.saved.count == 1 }
    }

    func testTheSwitchStopsNewDownloadsButKeepsSavedOnes() async throws {
        let manga = downloadManga()
        let (center, _) = makeCenter([FakeDownloadSource()])
        network.set(.wifi)
        center.download([chapters[0]], of: manga, allChapters: chapters)
        await wait("saved") { center.saved.count == 1 }
        let (off, _) = makeCenter([FakeDownloadSource()], policy: .off)
        off.download([chapters[1]], of: manga, allChapters: chapters)
        XCTAssertTrue(off.jobs.isEmpty)
        let key = DownloadKey(listing: ListingKey(manga), chapterID: "c1")
        XCTAssertNotNil(off.pages(for: key))
        try off.delete([key])
        XCTAssertTrue(off.saved.isEmpty)
        XCTAssertTrue(off.titles.isEmpty)
    }

    func testRunningOutOfBackgroundTimeStopsCleanlyAndReturningContinues() async {
        let expire = Box<(@MainActor () -> Void)?>(nil)
        let ended = Box(0)
        let manga = downloadManga()
        let (center, _) = makeCenter([FakeDownloadSource()],
                                     backgroundTime: .init(begin: { expire.value = $0; return 7 }, end: { _ in ended.value += 1 }))
        await web.hold("c1-3.png")
        network.set(.wifi)
        center.download([chapters[0]], of: manga, allChapters: chapters)
        await wait("two pages") { center.active?.done == 2 }
        center.appEnteredBackground()
        expire.value?()
        XCTAssertNil(center.active)
        XCTAssertEqual(ended.value, 1)
        network.set(.wifi)
        XCTAssertNil(center.active, "nothing starts while suspended")
        await web.release()
        center.appBecameActive()
        await wait("saved") { center.saved.count == 1 }
    }

    // MARK: - Carrying on after the app is left

    func testAChosenDownloadRunsInTheBackgroundUntilEveryChapterIsIn() async {
        let run = FakeBackgroundRun(), shortTimes = Box(0)
        let (center, _) = makeCenter([FakeDownloadSource()],
                                     backgroundTime: .init(begin: { _ in shortTimes.value += 1; return 1 }, end: { _ in }),
                                     backgroundRun: run)
        await web.hold("c1-3.png")
        network.set(.wifi)
        center.download(Array(chapters[0...1]), of: downloadManga(), allChapters: chapters)
        XCTAssertEqual(run.begun, 1)
        run.start()
        await wait("two pages") { center.active?.done == 2 }
        XCTAssertEqual(run.last?.subtitle, "0 of 2 finished")
        XCTAssertGreaterThan(run.last?.completedUnits ?? 0, 0)
        center.appEnteredBackground()
        XCTAssertEqual(shortTimes.value, 0)
        await web.release()
        await wait("both saved") { center.saved.count == 2 && run.ended != nil }
        XCTAssertEqual(run.ended, true)
        XCTAssertEqual(run.begun, 1, "one run covers the whole queue")
    }

    func testWhenIOSStopsTheRunThePagesAreKeptAndReturningContinuesWithoutAnotherRun() async {
        let run = FakeBackgroundRun()
        let (center, _) = makeCenter([FakeDownloadSource()], backgroundRun: run)
        await web.hold("c1-3.png")
        network.set(.wifi)
        center.download([chapters[0]], of: downloadManga(), allChapters: chapters)
        run.start()
        await wait("two pages") { center.active?.done == 2 }
        center.appEnteredBackground()
        run.stop()
        XCTAssertNil(center.active)
        await web.release()
        center.appBecameActive()
        await wait("saved") { center.saved.count == 1 }
        let first = await web.count("c1-1.png")
        XCTAssertEqual(first, 1, "finished pages are not fetched again")
        XCTAssertEqual(run.begun, 1)
    }

    func testStoppingTheRunWithTheAppOnScreenDoesNotStopTheDownloads() async {
        let run = FakeBackgroundRun()
        let (center, _) = makeCenter([FakeDownloadSource()], backgroundRun: run)
        await web.hold("c1-3.png")
        network.set(.wifi)
        center.download([chapters[0]], of: downloadManga(), allChapters: chapters)
        run.start()
        run.stop()
        XCTAssertNotNil(center.active ?? (center.jobs.isEmpty ? nil : .init(key: center.jobs[0].key)))
        await web.release()
        await wait("saved") { center.saved.count == 1 }
    }

    func testARunThatStartsLatePicksTheDownloadsUpAgain() async {
        let run = FakeBackgroundRun(), expire = Box<(@MainActor () -> Void)?>(nil)
        let (center, _) = makeCenter([FakeDownloadSource()],
                                     backgroundTime: .init(begin: { expire.value = $0; return 1 }, end: { _ in }), backgroundRun: run)
        await web.hold("c1-3.png")
        network.set(.wifi)
        center.download([chapters[0]], of: downloadManga(), allChapters: chapters)
        center.appEnteredBackground()
        expire.value?()
        XCTAssertNil(center.active)
        await web.release()
        run.start()
        await wait("saved") { center.saved.count == 1 && run.ended == true }
    }

    func testAQueueFromAnEarlierLaunchDoesNotAskForARun() async {
        let (first, _) = makeCenter([FakeDownloadSource()])
        first.download([chapters[0]], of: downloadManga(), allChapters: chapters)
        let run = FakeBackgroundRun()
        let (second, _) = makeCenter([FakeDownloadSource()], backgroundRun: run)
        network.set(.wifi)
        await wait("saved") { second.saved.count == 1 }
        XCTAssertEqual(run.begun, 0)
    }

    func testPausingEndsTheRunAndALostConnectionOnlySaysSo() async {
        let run = FakeBackgroundRun()
        let (center, _) = makeCenter([FakeDownloadSource()], backgroundRun: run)
        await web.hold("c1-3.png")
        network.set(.wifi)
        center.download([chapters[0]], of: downloadManga(), allChapters: chapters)
        run.start()
        network.set(.offline)
        XCTAssertNil(run.ended)
        XCTAssertEqual(run.last?.subtitle, "Waiting for a connection")
        center.pause()
        XCTAssertEqual(run.ended, true)
    }

    func testAFailedChapterCountsAsDoneAndTheRunSaysItFailed() async {
        let run = FakeBackgroundRun()
        let (center, _) = makeCenter([FakeDownloadSource()], backgroundRun: run)
        await web.fail("c1-2.png")
        network.set(.wifi)
        center.download(Array(chapters[0...1]), of: downloadManga(), allChapters: chapters)
        await wait("ended") { run.ended != nil }
        XCTAssertEqual(run.ended, false)
        XCTAssertEqual(center.saved.count, 1)
    }

    func testProgressNeverReachesTheEndBeforeTheLastChapterIsFinished() {
        let nearly = DownloadRunProgress(finished: 1, waiting: 1, part: 1)
        XCTAssertLessThan(nearly.completedUnits, nearly.totalUnits)
        let done = DownloadRunProgress(finished: 2, waiting: 0, part: 1)
        XCTAssertEqual(done.completedUnits, done.totalUnits)
    }

    func testDeletingEverythingWhileDownloadingLeavesNothing() async throws {
        let manga = downloadManga()
        let (center, _) = makeCenter([FakeDownloadSource()])
        await web.hold("c2-1.png")
        network.set(.wifi)
        center.download(Array(chapters.prefix(2)), of: manga, allChapters: chapters)
        await wait("first saved") { center.saved.count == 1 && center.active != nil }
        try center.deleteEverything()
        await web.release()
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertTrue(center.jobs.isEmpty)
        XCTAssertTrue(center.files.load().chapters.isEmpty)
    }

    func testCancellingWhileTheCoverLoadsSavesNothing() async throws {
        let manga = downloadManga(cover: URL(string: "https://img.test/cover.png"))
        let (center, _) = makeCenter([FakeDownloadSource()])
        await web.hold("cover.png")
        network.set(.wifi)
        center.download([chapters[0]], of: manga, allChapters: chapters)
        await wait("the cover is asked for") { await self.web.count("cover.png") == 1 }
        center.cancel([DownloadKey(listing: ListingKey(manga), chapterID: "c1")])
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(center.files.load().chapters.isEmpty)
        XCTAssertEqual(center.state(of: chapters[0], in: ListingKey(manga)), .none)
    }

    /// Pausing keeps the working folder, so a run that ignored it could still finish the chapter.
    func testPausingWhileTheCoverLoadsLeavesTheChapterWaiting() async throws {
        let manga = downloadManga(cover: URL(string: "https://img.test/cover.png"))
        let (center, _) = makeCenter([FakeDownloadSource()])
        await web.hold("cover.png")
        network.set(.wifi)
        center.download([chapters[0]], of: manga, allChapters: chapters)
        await wait("the cover is asked for") { await self.web.count("cover.png") == 1 }
        center.pause()
        await web.release()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(center.files.load().chapters.isEmpty)
        XCTAssertEqual(center.state(of: chapters[0], in: ListingKey(manga)), .waiting)
        center.resume()
        await wait("saved") { center.saved.count == 1 }
    }

    func testTheDownloadsPageKeepsTheScreenOnOnlyWhileDownloading() async throws {
        let (center, _) = makeCenter([FakeDownloadSource()])
        await web.hold("c1-3.png")
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: DownloadsPage().environmentObject(center))
        window.isHidden = false
        defer { window.isHidden = true }
        var isOn: Bool { UIApplication.shared.isIdleTimerDisabled }
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertFalse(isOn, "nothing is downloading yet")

        network.set(.wifi)
        center.download([chapters[0]], of: downloadManga(), allChapters: chapters)
        await wait("on while downloading") { isOn }
        center.pause()
        await wait("off when paused") { !isOn }
        center.resume()
        await wait("on again") { isOn }
        window.rootViewController = UIViewController()
        await wait("off when the page closes") { !isOn }
        XCTAssertNotNil(center.active, "the download itself carries on")

        window.rootViewController = UIHostingController(rootView: DownloadsPage().environmentObject(center))
        await wait("on when the page returns") { isOn }
        await web.release()
        await wait("off when the queue is done") { center.saved.count == 1 && !isOn }
    }

    func testTheTitlePageFallsBackToTheSavedListAndRecovers() async {
        let manga = downloadManga()
        let model = MangaDetailViewModel(manga: manga)
        let registry = SourceRegistry(sources: [], defaults: defaults)
        let saved = chapters
        model.adopt(registry: registry, savedChapters: { $0 == ListingKey(manga) ? saved : [] })
        await model.loadAsync()
        XCTAssertEqual(model.chapters, chapters)
        XCTAssertTrue(model.isShowingSavedChapters)
        XCTAssertNil(model.errorMessage)
        registry.setInstalledSources([FakeDownloadSource(list: [chapters[0]])])
        model.adopt(registry: registry, savedChapters: { _ in saved })
        await model.loadAsync()
        XCTAssertEqual(model.chapters.count, 1)
        XCTAssertFalse(model.isShowingSavedChapters)
    }
}

@MainActor
final class ScreenAwakeTests: XCTestCase {
    func testTheScreenStaysOnUntilEveryScreenIsDone() {
        var isOn = false
        let awake = ScreenAwake { isOn = $0 }
        let reader = UUID(), downloads = UUID()
        awake.set(false, for: reader)
        XCTAssertFalse(isOn)
        awake.set(true, for: downloads)
        awake.set(true, for: reader)
        awake.set(false, for: reader)
        XCTAssertTrue(isOn, "closing the reader must not let the screen sleep under a download")
        awake.set(true, for: downloads)
        awake.set(false, for: downloads)
        XCTAssertFalse(isOn, "asking twice still needs only one release")
    }
}

/// `pageData` is the downloads' only way to a page, so it has to keep the reader's rules.
final class DownloadPageDataTests: XCTestCase {
    private let url = URL(string: "https://img.test/1.png")!

    private func makeCache(_ fetcher: @escaping @Sendable (URL) async throws -> Data) -> ImageCache {
        ImageCache(directory: makeTestDirectory("PageData"), retryBaseDelay: 0, resolver: PublicImageResolver(), fetcher: fetcher)
    }

    func testReturnsTheBytesAndDoesNotFillTheCache() async throws {
        let cache = makeCache { _ in onePixelPNG }
        let data = try await cache.pageData(for: url)
        XCTAssertEqual(data, onePixelPNG)
        let cached = await cache.cachedImage(for: url)
        XCTAssertNil(cached)
    }

    func testUsesAPageThatWasAlreadyRead() async throws {
        let calls = Box(0)
        let cache = makeCache { _ in calls.value += 1; return onePixelPNG }
        _ = await cache.loadImage(for: url)
        _ = try await cache.pageData(for: url)
        XCTAssertEqual(calls.value, 1)
    }

    func testRefusesSomethingThatIsNotAnImage() async {
        let cache = makeCache { _ in Data("<html>".utf8) }
        do { _ = try await cache.pageData(for: url); XCTFail("should throw") } catch {
            XCTAssertEqual(error as? ImageFetchError, .invalidResponse)
        }
    }

    func testRefusesAnImageWithTooManyPixels() async throws {
        let large = bitmap(edge: 10_001)
        XCTAssertTrue(ImageCache.withinPixelLimit(bitmap(edge: 100)), "the format itself is readable")
        XCTAssertFalse(ImageCache.withinPixelLimit(large))
        // The decoder accepts anything, so only the pixel rule can refuse this.
        let cache = ImageCache(directory: makeTestDirectory("PageData"), retryBaseDelay: 0, resolver: PublicImageResolver(),
                               fetcher: { _ in large }, decoder: { _ in UIImage() })
        do { _ = try await cache.pageData(for: url); XCTFail("should throw") } catch {
            XCTAssertEqual(error as? ImageFetchError, .invalidResponse)
        }
    }

    func testRefusesAnAddressThatIsNotSecure() async throws {
        let cache = makeCache { _ in XCTFail("must not fetch"); return onePixelPNG }
        let http = try XCTUnwrap(URL(string: "http://img.test/1.png"))
        do { _ = try await cache.pageData(for: http); XCTFail("should throw") } catch {}
    }

    func testReportsTheDownloadOnce() async throws {
        let reporter = RecordingReporter()
        let cache = ImageCache(directory: makeTestDirectory("PageData"), retryBaseDelay: 0, resolver: PublicImageResolver(),
                               fetcher: { _ in onePixelPNG }, reporter: reporter)
        let endpoint = try XCTUnwrap(URL(string: "https://reports.test/images"))
        let target = ImageLoadReportTarget(sourceID: QualifiedSourceID(rawValue: "repo/stub"), endpoint: endpoint,
                                           origins: ["https://img.test"])
        _ = try await cache.pageData(for: url, reportTarget: target)
        XCTAssertEqual(reporter.reports.value, 1)
    }
}

// MARK: - Fixtures

let onePixelPNG = Data(base64Encoded:
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=")!

/// A one-colour bitmap, one bit per pixel, so 100 megapixels take only 12 MB.
private func bitmap(edge: Int) -> Data {
    let pixelBytes = ((edge + 31) / 32) * 4 * edge
    var data = Data(repeating: 0, count: 62 + pixelBytes)
    func write(_ value: Int, at index: Int) {
        for offset in 0..<4 { data[index + offset] = UInt8(truncatingIfNeeded: value >> (offset * 8)) }
    }
    data[0] = 0x42
    data[1] = 0x4D
    data[26] = 1
    data[28] = 1
    for (value, index) in [(data.count, 2), (62, 10), (40, 14), (edge, 18), (edge, 22), (pixelBytes, 34), (2, 46), (2, 50)] {
        write(value, at: index)
    }
    return data
}

private func downloadManga(source: String = "src", id: String = "m", cover: URL? = nil) -> Manga {
    Manga(id: id, sourceId: source, title: "Title", description: "", status: "ongoing", year: nil, coverURL: cover, malId: nil)
}

private final class Box<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value
    init(_ value: Value) { stored = value }
    var value: Value {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }
}

private final class RecordingReporter: ImageLoadReporting, @unchecked Sendable {
    let reports = Box(0)
    func report(_ report: ImageLoadReport, to target: ImageLoadReportTarget) { reports.value += 1 }
}

@MainActor
private final class FakeBackgroundRun: DownloadBackgroundRunning {
    private(set) var isHeld = false
    private(set) var isRunning = false
    private(set) var begun = 0
    private(set) var last: DownloadRunProgress?
    private(set) var ended: Bool?
    private var started: (@MainActor () -> Void)?
    private var stopped: (@MainActor () -> Void)?

    func begin(_ progress: DownloadRunProgress, started: @escaping @MainActor () -> Void,
               stopped: @escaping @MainActor () -> Void) {
        (isHeld, last, ended, self.started, self.stopped) = (true, progress, nil, started, stopped)
        begun += 1
    }
    func report(_ progress: DownloadRunProgress) { last = progress }
    func end(success: Bool) {
        guard isHeld else { return }
        (isHeld, isRunning, ended) = (false, false, success)
    }
    func start() {
        isRunning = true
        started?()
    }
    func stop() {
        (isHeld, isRunning) = (false, false)
        stopped?()
    }
}

private final class FakeNetwork: DownloadNetworkMonitoring {
    private var changed: [@MainActor (DownloadNetwork) -> Void] = []
    @MainActor func start(_ changed: @escaping @MainActor (DownloadNetwork) -> Void) { self.changed.append(changed) }
    @MainActor func set(_ network: DownloadNetwork) { changed.forEach { $0(network) } }
}

private actor FakeWeb {
    private var counts: [String: Int] = [:]
    private var held: String?
    private var failing: String?
    private var isOffline = false

    func hold(_ name: String) { held = name }
    func release() { held = nil }
    func fail(_ name: String?) { failing = name }
    func goOffline() { isOffline = true }
    func count(_ name: String) -> Int { counts[name, default: 0] }

    func fetch(_ url: URL) async throws -> Data {
        let name = url.lastPathComponent
        counts[name, default: 0] += 1
        while held == name { try await Task.sleep(for: .milliseconds(2)) }
        if isOffline || failing == name { throw URLError(.notConnectedToInternet) }
        return onePixelPNG
    }
}

private struct FakeDownloadSource: MangaSource {
    var id = "src"
    var failsPages = false
    var list: [Chapter] = []
    var pageImagePolicy: PageImagePolicy?
    var host = "img.test"
    var name: String { "Fake" }

    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
    func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
    func mangaDetail(id: String) async throws -> MangaDetail { MangaDetail(description: "", authors: [], tags: [], contentRating: nil) }
    func chapters(mangaId: String) async throws -> [Chapter] { list }
    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] {
        if failsPages { throw URLError(.badServerResponse) }
        return (1...3).compactMap { URL(string: "https://\(host)/\(chapterId)-\($0).png") }
    }
}
