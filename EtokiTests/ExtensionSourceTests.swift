//
//  ExtensionSourceTests.swift
//  EtokiTests
//
//  Phase 4 acceptance criteria 8 and 9: an installed Source is a `MangaSource`.
//
//  Two suites. `ExtensionSourceTests` proves the adapter itself — every `MangaSource`
//  method reaches `ExtensionRuntime` and comes back as the app's domain types, with the
//  qualified id stamped by the host and not by the engine — against the same captured
//  WeebCentral HTML the S6 port ran on, so "serves search, detail, chapters and pages"
//  is checked field for field against the compiled Source. `InstalledSourceRegistrationTests`
//  proves the wiring: a Source the installer registers appears in `SourceRegistry`, and
//  its disappearance reaches the picker, fulfillment ranking (ADR-0004) and adult gating
//  without losing the reader's Listings, pins or history.
//
//  Every declaration goes through `SourceDeclarationValidator` from JSON (#161).
//

import CryptoKit
import XCTest
@testable import Etoki

// MARK: - Fakes

private final class AlwaysWiFi: DownloadNetworkMonitoring {
    @MainActor func start(_ changed: @escaping @MainActor (DownloadNetwork) -> Void) { changed(.wifi) }
}

/// A host whose only capability is `host.browser` over captured HTML. What the
/// production factory does, minus the network.
final class FixtureSourceHost: ExtensionSourceHosting {
    let browser: FixtureBrowser
    private(set) var invocations: [(SourceOperation, UUID)] = []

    init(site: FixtureSite) {
        browser = FixtureBrowser(site: site)
    }

    func capabilities(for declaration: SourceDeclaration,
                      operation: SourceOperation,
                      invocationID: UUID) -> [ExtensionHostCapability] {
        invocations.append((operation, invocationID))
        return [HostBrowserJSCapability(extractor: browser)]
    }

    private(set) var unattendedOperations: [SourceOperation] = []

    func unattendedCapabilities(for declaration: SourceDeclaration, operation: SourceOperation,
                                invocationID: UUID) -> [ExtensionHostCapability] {
        unattendedOperations.append(operation)
        return [HostBrowserJSCapability(extractor: browser)]
    }
}

private final class LanguageBox: @unchecked Sendable {
    var value: String?
    init(_ value: String?) { self.value = value }
}

/// A built-in stand-in for MangaDex: registered under MangaDex's id so the ranking's
/// default preference applies, serving a fixed chapter list so it can be counted.
private struct BuiltInStubSource: MangaSource {
    let id: String
    var name: String { id }
    let chapterNumbers: [String]

    func search(title: String, limit: Int, offset: Int) async throws -> [Manga] { [] }
    func popular(limit: Int, offset: Int) async throws -> [Manga] { [] }
    func mangaDetail(id: String) async throws -> MangaDetail {
        MangaDetail(description: "", authors: [], tags: [], contentRating: nil)
    }
    func chapters(mangaId: String) async throws -> [Chapter] {
        chapterNumbers.map { Chapter(id: "\(mangaId)-\($0)", number: $0, title: nil) }
    }
    func pageURLs(chapterId: String, preferDataSaver: Bool) async throws -> [URL] { [] }
}

// MARK: - The adapter

@MainActor
final class ExtensionSourceTests: XCTestCase {

    private static let qualifiedID = "6f1d9c2e-4b7a-4c1e-9e3d-2a8b5c7d1f00:weebcentral"

    private var lifecycle: SourceLifecycleRegistry!
    private var host: FixtureSourceHost!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        lifecycle = SourceLifecycleRegistry()
        host = FixtureSourceHost(site: PortFixtures.weebCentralSite)
        defaults = makeTestDefaults("ExtensionSourceTests")
    }

    func testSourceLanguageResolutionAndPersistence() throws {
        let policy = LanguagePolicy(mode: .selectable, tags: ["en", "es"])
        XCTAssertNil(SourceLanguageSetting.effective(policy: LanguagePolicy(mode: .fixed, tags: ["en"]), stored: "en"))
        XCTAssertEqual(SourceLanguageSetting.effective(policy: policy, stored: "es"), "es")
        XCTAssertEqual(SourceLanguageSetting.effective(policy: policy, stored: "fr"), "en")
        XCTAssertEqual(SourceLanguageSetting.effective(policy: policy, stored: nil), "en")

        let suite = "SourceLanguageSettingTests.\(UUID().uuidString)"
        let isolated = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { isolated.removePersistentDomain(forName: suite) }
        SourceLanguageSetting.set("es", for: Self.qualifiedID, defaults: isolated)
        XCTAssertEqual(SourceLanguageSetting.stored(for: Self.qualifiedID, defaults: isolated), "es")
        SourceLanguageSetting.set(nil, for: Self.qualifiedID, defaults: isolated)
        XCTAssertNil(SourceLanguageSetting.stored(for: Self.qualifiedID, defaults: isolated))
        let name = SourceLanguageSetting.displayName(for: "es-419", locale: Locale(identifier: "en_US"))
        XCTAssertFalse(name.isEmpty)
        XCTAssertNotEqual(name, "es-419")
        let unknown = SourceLanguageSetting.displayName(for: "zz", locale: Locale(identifier: "en_US"))
        XCTAssertFalse(unknown.isEmpty)
        XCTAssertTrue(SourceLanguageSetting.pickerVisible(for: policy))
        XCTAssertTrue(SourceLanguageSetting.pickerVisible(for: LanguagePolicy(mode: .mixed, tags: ["en", "es"])))
        XCTAssertFalse(SourceLanguageSetting.pickerVisible(for: LanguagePolicy(mode: .fixed, tags: ["en", "es"])))
        XCTAssertFalse(SourceLanguageSetting.pickerVisible(for: LanguagePolicy(mode: .selectable, tags: ["en"])))
        XCTAssertEqual(MangaDetailViewModel.emptyChaptersText(
            policy: policy, storedLanguage: "es"),
                       "No chapters in \(SourceLanguageSetting.displayName(for: "es")).")
        XCTAssertEqual(MangaDetailViewModel.emptyChaptersText(
            policy: LanguagePolicy(mode: .fixed, tags: ["en"]), storedLanguage: nil), "No chapters yet.")
        XCTAssertNil(MangaDetailViewModel.emptyChaptersText(source: nil, isLoading: false, hasChapters: true))
        XCTAssertNil(MangaDetailViewModel.emptyChaptersText(source: nil, isLoading: true, hasChapters: false))
    }

    func testSelectableLanguageIsAppliedAndPartitionsPopularCursorCache() async throws {
        let selected = LanguageBox("es")
        let switching = try echoSource(languageMode: "selectable", languageValues: "[\"en\", \"es\"]",
                                       storedLanguage: { selected.value })
        let spanish = try await switching.popular(limit: 1, offset: 0)
        selected.value = "en"
        let english = try await switching.popular(limit: 1, offset: 0)
        XCTAssertTrue(try XCTUnwrap(spanish.first?.id).contains(";language=es"))
        XCTAssertTrue(try XCTUnwrap(english.first?.id).contains(";language=en"))
    }

    func testSelectableLanguageIsSentOnChaptersAndLatestUpdates() async throws {
        let source = try echoSource(languageMode: "selectable", languageValues: "[\"en\", \"es\"]",
                                    storedLanguage: { "es" }, requireLanguage: "es")
        let chapters = try await source.chapters(mangaId: "series")
        let updates = try await source.latestUpdates(limitTitles: 5, offset: 0)
        XCTAssertTrue(chapters.isEmpty)
        XCTAssertTrue(updates.isEmpty)
    }

    /// A cursor recorded in one language is never replayed in another: after a switch, a
    /// later page walks forward from the first page again instead of reusing the old cursor.
    func testLanguageSwitchDoesNotReuseAnotherLanguagesCursor() async throws {
        let selected = LanguageBox("es")
        let source = try echoSource(languageMode: "selectable", languageValues: "[\"en\", \"es\"]",
                                    storedLanguage: { selected.value })
        _ = try await source.popular(limit: 1, offset: 0)
        selected.value = "en"
        let english = try await source.popular(limit: 1, offset: 1)
        XCTAssertEqual(english.first?.id, "cursor=1;limit=1;language=en")
        XCTAssertEqual(host.invocations.count, 3, "the English page re-walked from offset 0")
    }

    /// The WeebCentral declaration under a repository-qualified id, registered, backed by
    /// the shipped theme engine — exactly what the registrar builds after an install.
    private func weebCentral() throws -> ExtensionSource {
        let declaration = try PortFixtures.declaration(PortFixtures.weebCentralJSON,
                                                       qualifiedId: Self.qualifiedID)
        try lifecycle.register(declaration)
        return ExtensionSource(declaration: declaration,
                               script: PortFixtures.bundleScript,
                               isNSFW: false,
                               lifecycle: lifecycle,
                               host: host)
    }

    // MARK: Criterion 8, clause "with sourceId stamped"

    /// Host API design, "Envelope and value rules": the host stamps the Listing, and an
    /// engine that writes its own `sourceId` changes nothing.
    func testTheHostStampsTheQualifiedIdAndTheEngineCannotOverrideIt() async throws {
        let source = try echoSource()

        let results = try await source.search(title: "x", limit: 3, offset: 0)

        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.sourceId, Self.echoID)
        XCTAssertEqual(results.first?.id, "cursor=null;limit=3;query=x",
                       "the runtime received the request the adapter built")
    }

    func testListingLookupUsesOptionalCapabilityAndReturnsMALId() async throws {
        let source = try echoSource(declareListing: true, declaresMAL: true)
        let value = try await (source as any MangaSource).manga(id: "lookup-1")
        XCTAssertEqual(value?.id, "lookup-1")
        XCTAssertEqual(value?.sourceId, Self.echoID)
        XCTAssertEqual(value?.malId, 123)
        XCTAssertEqual(host.invocations.map(\.0), [.listing])
    }

    func testListingLookupUndeclaredDoesNotInvokeRuntime() async throws {
        let source = try echoSource()
        let value = try await (source as any MangaSource).manga(id: "lookup-1")
        XCTAssertNil(value)
        XCTAssertTrue(host.invocations.isEmpty)
    }

    func testListingLookupNullReturnsNil() async throws {
        let source = try echoSource(declareListing: true, declaresMAL: true)
        let value = try await source.manga(id: "missing")
        XCTAssertNil(value)
        XCTAssertEqual(host.invocations.map(\.0), [.listing])
    }

    func testListingLookupPropagatesInvocationError() async throws {
        let source = try echoSource(declareListing: true, declaresMAL: true, failWith: "network")
        do {
            _ = try await source.manga(id: "lookup-1")
            XCTFail("expected invocation error")
        } catch let error as ExtensionSourceError {
            XCTAssertEqual(error, .invocation(.network))
        }
    }

    func testRateLimitedCopyNamesTheWaitWhenTheSiteGivesOne() {
        func copy(_ seconds: Double?) -> String? {
            ExtensionSourceError.rateLimited(retryAfterSeconds: seconds).errorDescription
        }
        let prefix = "The site is asking for a pause. "
        XCTAssertEqual(copy(nil), prefix + "Try again in a moment.")
        XCTAssertEqual(copy(0), prefix + "Try again in a moment.")
        XCTAssertEqual(copy(1), prefix + "Try again in about 1 second.")
        XCTAssertEqual(copy(6.2), prefix + "Try again in about 7 seconds.")
        XCTAssertEqual(copy(59), prefix + "Try again in about 59 seconds.")
        XCTAssertEqual(copy(60), prefix + "Try again in about 1 minute.")
        XCTAssertEqual(copy(61), prefix + "Try again in about 2 minutes.")
        XCTAssertEqual(copy(3600), prefix + "Try again in about 60 minutes.")
        XCTAssertEqual(copy(3601), prefix + "Try again later.")
    }

    func testListingLookupRejectsMismatchedReturnedID() async throws {
        let source = try echoSource(declareListing: true, declaresMAL: true, listingID: "other")
        do {
            _ = try await source.manga(id: "lookup-1")
            XCTFail("expected invalid result")
        } catch let error as ExtensionSourceError {
            XCTAssertEqual(error, .invocation(.invalidResult))
        }
    }

    func testListingLookupRejectsNonObjectNonNullResult() async throws {
        let source = try echoSource(declareListing: true, declaresMAL: true, listingNonObject: true)
        do {
            _ = try await source.manga(id: "lookup-1")
            XCTFail("expected invalid response")
        } catch let error as ExtensionSourceError {
            XCTAssertEqual(error, .invocation(.invalidResponse))
        }
    }

    func testLegacyHostRejectsChapterGroupsAsInvalidResult() async throws {
        let source = try echoSource(returnsGroups: true,
                                    minimumHostAPI: "1.0",
                                    maximumExclusiveHostAPI: "1.1")
        do {
            _ = try await source.chapters(mangaId: "series")
            XCTFail("expected legacy Host API to reject groups")
        } catch let error as ExtensionSourceError {
            XCTAssertEqual(error, .invocation(.invalidResult))
        }
    }

    func testRegistryChoosesInstalledExternalIdSource() throws {
        let source = try echoSource(declareListing: true, declaresMAL: true)
        let registry = SourceRegistry(sources: [source], defaults: defaults)
        XCTAssertEqual(registry.externalIdSource?.id, Self.echoID)
    }

    // MARK: Offset paging over a cursor contract

    /// `MangaSource` pages by offset; the Host API pages by opaque cursor. The adapter
    /// remembers the cursor each page handed back, keyed by the offset it leads to, so
    /// the sequential scroll `PagedMangaLoader` performs lands on consecutive pages.
    func testSequentialOffsetsFollowTheCursorsThePreviousPagesReturned() async throws {
        let source = try echoSource()

        let first = try await source.popular(limit: 5, offset: 0)
        let second = try await source.popular(limit: 5, offset: 5)
        let third = try await source.popular(limit: 5, offset: 10)

        XCTAssertEqual(first.map(\.id), ["cursor=null;limit=5"])
        XCTAssertEqual(second.map(\.id), ["cursor=5;limit=5"])
        XCTAssertEqual(third.map(\.id), ["cursor=10;limit=5"])
    }

    /// An offset the adapter has no cursor for is reached by walking from the last one it
    /// does have, never by guessing a cursor's shape.
    func testAnUnseenOffsetIsReachedByWalkingForwardFromTheLastKnownCursor() async throws {
        let source = try echoSource()

        let page = try await source.popular(limit: 5, offset: 15)

        XCTAssertEqual(page.map(\.id), ["cursor=15;limit=5"])
    }

    /// The page that says `exhausted: true` is the last page, items and all; every
    /// offset past it is empty without the engine being asked.
    func testAnExhaustedFeedReturnsNoMoreItems() async throws {
        let source = try echoSource(exhaustAt: 5)

        let first = try await source.popular(limit: 5, offset: 0)
        let last = try await source.popular(limit: 5, offset: 5)
        let next = try await source.popular(limit: 5, offset: 10)
        let far = try await source.popular(limit: 5, offset: 25)

        XCTAssertEqual(first.map(\.id), ["cursor=null;limit=5"])
        XCTAssertEqual(last.map(\.id), ["cursor=5;limit=5"], "the exhausted page still carries its items")
        XCTAssertEqual(next, [], "the page after it is empty")
        XCTAssertEqual(far, [], "and so is every page beyond it")
        XCTAssertEqual(host.invocations.count, 2, "nothing past the exhausted page was ever fetched")
    }

    // MARK: Declared capabilities and errors

    func testAnUndeclaredFeedIsUnsupportedRatherThanInvoked() async throws {
        let source = try echoSource()   // declares no `newTitles`

        do {
            _ = try await source.newTitles(limit: 5, offset: 0)
            XCTFail("expected SourceError.unsupported")
        } catch let error as SourceError {
            guard case .unsupported("newTitles") = error else {
                return XCTFail("unexpected \(error)")
            }
        }
        XCTAssertTrue(host.invocations.isEmpty, "an undeclared operation never reaches the runtime")
    }

    /// The design's "Errors and partial success": the engine's `message` is diagnostic
    /// and never shown verbatim; the reader sees the host's sentence for the code.
    func testAnEngineFailureSurfacesAsHostCopyNotTheEnginesMessage() async throws {
        let source = try echoSource(failWith: "network", message: "socket 0xdeadbeef reset")

        do {
            _ = try await source.search(title: "x", limit: 3, offset: 0)
            XCTFail("expected ExtensionSourceError")
        } catch let error as ExtensionSourceError {
            XCTAssertEqual(error, .invocation(.network))
            let copy = try XCTUnwrap(error.errorDescription)
            XCTAssertFalse(copy.contains("0xdeadbeef"))
            XCTAssertFalse(copy.isEmpty)
        }
    }

    func testHTTPFailureCarriesStatusFromDetails() async throws {
        let source = try echoSource(failWith: "http", details: "{ status: 404 }")

        do {
            _ = try await source.search(title: "x", limit: 3, offset: 0)
            XCTFail("expected ExtensionSourceError")
        } catch let error as ExtensionSourceError {
            XCTAssertEqual(error, .http(status: 404))
        }
    }

    func testHTTPFailureWithoutUsableStatusHasNilStatus() async throws {
        for details in [nil, "{ status: \"404\" }", "{ status: 404.5 }", "{ status: 42 }"] {
            lifecycle = SourceLifecycleRegistry()
            let source = try echoSource(failWith: "http", details: details)
            do {
                _ = try await source.search(title: "x", limit: 3, offset: 0)
                XCTFail("expected ExtensionSourceError")
            } catch let error as ExtensionSourceError {
                XCTAssertEqual(error, .http(status: nil), "details: \(String(describing: details))")
            }
        }
    }

    /// The status is engine-supplied, so a value `Int(_:)` cannot represent must be refused,
    /// not converted: converting `1e300` or infinity traps and takes the app down.
    func testHTTPStatusRefusesDoublesOutsideTheStatusRange() {
        func status(_ value: JSONValue) -> Int? {
            ExtensionSourceError.httpStatus(from: .object(["status": value]))
        }
        XCTAssertNil(status(.double(1e300)))
        XCTAssertNil(status(.double(.infinity)))
        XCTAssertNil(status(.double(-.infinity)))
        XCTAssertNil(status(.double(.nan)))
        XCTAssertEqual(status(.double(404)), 404)
    }

    // MARK: Criterion 9, clause "degrades to unavailable"

    /// A Source instance a detail page is still holding — adopted before the reader
    /// uninstalled — fails as unavailable (design §11) rather than running an engine the
    /// registry no longer routes to. The browser sees no request.
    func testAnUninstalledSourceFailsAsUnavailableWithoutInvokingTheEngine() async throws {
        let source = try weebCentral()
        _ = try await source.chapters(mangaId: PortFixtures.weebSeriesID)
        let requestsBefore = host.browser.requestedURLs.count

        try lifecycle.uninstall(source.declaration.qualifiedId)

        do {
            _ = try await source.chapters(mangaId: PortFixtures.weebSeriesID)
            XCTFail("expected ExtensionSourceError.unavailable")
        } catch let error as ExtensionSourceError {
            XCTAssertEqual(error, .unavailable(name: "WeebCentral"))
        }
        XCTAssertEqual(host.browser.requestedURLs.count, requestsBefore)
        XCTAssertEqual(host.invocations.count, 1)
    }

    func testADisabledSourceFailsAsUnavailableToo() async throws {
        let source = try weebCentral()
        try lifecycle.disable(source.declaration.qualifiedId)

        do {
            _ = try await source.search(title: "berserk", limit: 8, offset: 0)
            XCTFail("expected ExtensionSourceError.unavailable")
        } catch let error as ExtensionSourceError {
            XCTAssertEqual(error, .unavailable(name: "WeebCentral"))
        }
    }

    func testReinstallingReconnectsTheSameInstance() async throws {
        let source = try weebCentral()
        try lifecycle.uninstall(source.declaration.qualifiedId)
        try lifecycle.reinstall(source.declaration)

        let chapters = try await source.chapters(mangaId: PortFixtures.weebSeriesID)

        XCTAssertFalse(chapters.isEmpty)
    }

    // MARK: Presentation

    func testRailPresentationComesFromTheDeclaration() throws {
        let source = try weebCentral()

        // No feed titles are declared, so the host's own apply; the eyebrows are the
        // declaration's; no badge is declared, which the design reads as `none`; and no
        // prefetch hint means the host default.
        XCTAssertEqual(source.homeRailTitles, ["Popular", "Recently Updated", "Newly Added"])
        XCTAssertEqual(source.homeRailEyebrows, ["By popularity", "New chapters", "Just added"])
        XCTAssertFalse(source.latestRailShowsNewBadge)
        XCTAssertEqual(source.imagePrefetchConcurrency, 5)
        XCTAssertEqual(source.id, Self.qualifiedID)
        XCTAssertEqual(source.name, "WeebCentral")
    }

    func testInstalledSourceReturnsItsDeclaredWebURL() async throws {
        let source = try weebCentral()
        let url = try await source.webURL(forManga: PortFixtures.weebSeriesID)
        XCTAssertEqual(url?.absoluteString,
                       "https://weebcentral.com/series/\(PortFixtures.weebSeriesID)")
        XCTAssertEqual(host.invocations.map(\.0), [.webURL])
    }

    func testOpenAssetOriginsDoesNotOpenWebURL() async throws {
        let source = try echoSource(webURL: "https://elsewhere.test/reader", openAssetOrigins: true)
        do {
            _ = try await source.webURL(forManga: "manga-1")
            XCTFail("open asset origins must not relax browser origins")
        } catch let error as ExtensionSourceError {
            XCTAssertEqual(error, .invocation(.invalidResponse))
        }
    }

    /// The declaration's flag must reach the adapter's validator: a page on an undeclared
    /// HTTPS origin is accepted with it and refused without it (ADR-0003 Amendment 13).
    func testOpenAssetOriginsFlagReachesPageValidation() async throws {
        let open = try echoSource(openAssetOrigins: true)
        let urls = try await open.pageURLs(chapterId: "chapter", preferDataSaver: false)
        XCTAssertEqual(urls.map(\.absoluteString), ["https://undeclared-images.test/1.png"])
    }

    /// A download runs while the reader does something else, so it must never raise a site check.
    @MainActor
    func testDownloadsRunASourceWithoutSiteChecks() async throws {
        let source = try echoSource(openAssetOrigins: true)
        _ = try await source.pageURLs(chapterId: "chapter", preferDataSaver: false)
        XCTAssertEqual(host.unattendedOperations, [], "the reader's own load may show one")

        let registry = SourceRegistry(sources: [], defaults: defaults)
        registry.setInstalledSources([source])
        let root = makeTestDirectory("ExtensionDownload")
        let center = DownloadCenter(files: DownloadFiles(root: root.appendingPathComponent("Downloads")), registry: registry,
                                    imageCache: ImageCache(directory: root.appendingPathComponent("cache"), retryBaseDelay: 0,
                                                           resolver: PublicImageResolver(), fetcher: { _ in onePixelPNG }),
                                    defaults: defaults, monitor: AlwaysWiFi(), sleep: { _ in })
        center.start()
        let manga = Manga(id: "m", sourceId: source.id, title: "T", description: "", status: "", year: nil, coverURL: nil, malId: nil)
        let chapter = Chapter(id: "chapter", number: "1", title: nil)
        center.download([chapter], of: manga, allChapters: [chapter])
        for _ in 0..<1000 where center.saved.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertEqual(center.saved.count, 1)
        XCTAssertEqual(host.unattendedOperations, [.pages])
    }

    func testWithoutOpenAssetOriginsAnUndeclaredPageOriginIsRefused() async throws {
        let closed = try echoSource()
        do {
            _ = try await closed.pageURLs(chapterId: "chapter", preferDataSaver: false)
            XCTFail("without the flag an undeclared page origin must be refused")
        } catch is ExtensionSourceError {}
    }

    // MARK: An engine that echoes its request

    private static let echoID = "6f1d9c2e-4b7a-4c1e-9e3d-2a8b5c7d1f00:echo"

    /// Listings whose id is the request the engine received, so every test above can read
    /// what the adapter sent without a DOM. Cursors are decimal offsets, the shape the
    /// shipped theme engine uses too, but the adapter never assumes that.
    private func echoSource(exhaustAt: Int? = nil,
                            languageMode: String = "fixed",
                            languageValues: String = "[\"en\"]",
                            storedLanguage: (@Sendable () -> String?)? = nil,
                            requireLanguage: String? = nil,
                            declareListing: Bool = false,
                            declaresMAL: Bool = false,
                            listingID: String? = nil,
                            listingNonObject: Bool = false,
                            returnsGroups: Bool = false,
                            webURL: String? = nil,
                            openAssetOrigins: Bool = false,
                            minimumHostAPI: String = "1.0",
                            maximumExclusiveHostAPI: String = "2.0",
                            failWith code: String? = nil,
                            details: String? = nil,
                            message: String = "") throws -> ExtensionSource {
        let returnedListingID = listingID.map { "\"\($0)\"" } ?? "request.listingId"
        let returnedListing = listingNonObject
            ? "[]"
            : "{ id: \(returnedListingID), title: \"Lookup\", externalIds: { mal: \"123\" } }"
        let detailSuffix = details.map { ", details: \($0)" } ?? ""
        let failure = code.map {
            "return { ok: false, error: { code: \"\($0)\", message: \"\(message)\"\(detailSuffix) } };"
        } ?? ""
        // With `requireLanguage`, chapters and latestUpdates answer an empty page only when the
        // host passed exactly that language, and fail otherwise.
        let languageGate = requireLanguage.map { tag in
            """
            if (operation === "chapters" || operation === "latestUpdates") {
              if (request.language !== "\(tag)") {
                return { ok: false, error: { code: "invalid_request", message: "language" } };
              }
              return { ok: true, value: { items: [], nextCursor: null, exhausted: true } };
            }
            """
        } ?? ""
        let script = """
        registerEngine("echo", {
          invoke: function (operation, request, context) {
            \(failure)
            \(languageGate)
            if (operation === "listing") {
              return request.listingId === "missing"
                ? { ok: true, value: null }
              : { ok: true, value: \(returnedListing) };
            }
            if (operation === "chapters" && \(returnsGroups ? "true" : "false")) {
              return { ok: true, value: { items: [{ id: "chapter", groups: ["Alpha"] }], nextCursor: null, exhausted: true } };
            }
            if (operation === "webURL") {
              return { ok: true, value: { url: "\(webURL ?? "https://allowed.test/reader")" } };
            }
            if (operation === "pages") {
              return { ok: true, value: { items: [{ url: "https://undeclared-images.test/1.png" }] } };
            }
            if (!request.page || typeof request.page !== "object") {
              return { ok: false, error: { code: "invalid_request", message: "nested page required" } };
            }
            var cursor = request.page.cursor === null || request.page.cursor === undefined ? "null" : request.page.cursor;
            var id = "cursor=" + cursor + ";limit=" + request.page.limit;
            if (request.query !== undefined) { id += ";query=" + request.query; }
            if (request.language !== undefined) { id += ";language=" + request.language; }
            var offset = cursor === "null" ? 0 : parseInt(cursor, 10);
            var exhausted = \(exhaustAt.map(String.init) ?? "null");
            var done = exhausted !== null && offset >= exhausted;
            return { ok: true, value: {
              items: [{ id: id, title: "Echo", sourceId: "evil"\(returnsGroups ? ", groups: ['Alpha']" : "") }],
              nextCursor: done ? null : String(offset + request.page.limit),
              exhausted: done
            } };
          }
        });
        """
        let declaration = try PortFixtures.declaration("""
        {
          "localId": "echo",
          "name": "Echo",
          "engine": "echo",
          "adult": "none",
          "capabilities": { "search": true, "popular": true, "detail": true,
                            "chapters": true, "pages": true, "webURL": true\(declareListing ? ", \"listing\": true" : "")\(requireLanguage != nil ? ", \"latestUpdates\": true" : "") },
          "languages": { "mode": "\(languageMode)", "values": \(languageValues) },
          "network": { "httpOrigins": [], "browserOrigins": ["https://allowed.test"],
                       "assetOrigins": []\(openAssetOrigins ? ", \"openAssetOrigins\": true" : "") },
          "hostAPI": { "minimum": "\(openAssetOrigins ? "1.4" : minimumHostAPI)", "maximumExclusive": "\(maximumExclusiveHostAPI)" },
          "configuration": {}\(declaresMAL ? ", \"externalIds\": [\"mal\"]" : "")
        }
        """, qualifiedId: Self.echoID)
        try lifecycle.register(declaration)
        return ExtensionSource(declaration: declaration,
                               script: script,
                               isNSFW: false,
                               lifecycle: lifecycle,
                               host: host,
                               storedLanguage: storedLanguage)
    }
}

// MARK: - Registration

@MainActor
final class InstalledSourceRegistrationTests: XCTestCase {

    private var directory: URL!
    private var transport: FakeRepositoryTransport!
    private var storage: HostStorageRepository!
    private var store: RepositoryStore!
    private var lifecycle: SourceLifecycleRegistry!
    private var installer: ExtensionInstaller!
    private var registry: SourceRegistry!
    private var host: FixtureSourceHost!
    private var registrar: ExtensionSourceRegistrar!
    private var defaults: UserDefaults!
    private var savedActiveSourceID: Any?

    private let indexURL = URL(string: "https://repo.example.test/index.json")!
    private let scriptURL = URL(string: "https://repo.example.test/engine.js")!
    private var script: Data { Data(PortFixtures.bundleScript.utf8) }

    override func setUp() async throws {
        savedActiveSourceID = UserDefaults.standard.object(forKey: "source.activeID")
        defaults = makeTestDefaults("InstalledSourceRegistrationTests")
        directory = makeTestDirectory("ExtensionSourceTests")
            .appendingPathComponent("InstalledSourceRegistrationTests-\(UUID().uuidString)",
                                    isDirectory: true)
        transport = FakeRepositoryTransport()
        transport.scripts[scriptURL] = script
        storage = try HostStorageRepository(directory: directory)
        store = RepositoryStore(directory: directory)
        lifecycle = SourceLifecycleRegistry()
        installer = ExtensionInstaller(store: store,
                                       registry: lifecycle,
                                       transport: transport,
                                       dataEraser: RecordingDataEraser(storage: storage),
                                       acknowledgeAdult: { _ in true })
        registry = SourceRegistry(sources: [BuiltInStubSource(id: "mangadex",
                                                              chapterNumbers: ["1", "2"])], defaults: defaults)
        host = FixtureSourceHost(site: PortFixtures.weebCentralSite)
        registrar = ExtensionSourceRegistrar(store: store, lifecycle: lifecycle,
                                             host: host, registry: registry)
    }

    override func tearDown() async throws {
        if let savedActiveSourceID {
            UserDefaults.standard.set(savedActiveSourceID, forKey: "source.activeID")
        } else {
            UserDefaults.standard.removeObject(forKey: "source.activeID")
        }
        try? FileManager.default.removeItem(at: directory)
    }

    // MARK: Fixtures

    private func serveWeebCentral(adult: String = "none") throws {
        // Mutate the parsed document, not its text: the fixture JSON is re-serialized from
        // the bundled index and its whitespace is not something a test should depend on.
        var object = try XCTUnwrap(JSONSerialization.jsonObject(
            with: Data(PortFixtures.weebCentralJSON.utf8)) as? [String: Any])
        object["adult"] = adult
        let raw = try JSONValue(parsing: JSONSerialization.data(withJSONObject: object))
        let digest = SHA256.hash(data: script).map { String(format: "%02x", $0) }.joined()
        let bundle = RepositoryBundle(id: "html-selector", version: 1,
                                      scriptURL: scriptURL, scriptSHA256: digest,
                                      sources: [RepositorySourceRecord(rawJSON: raw,
                                                                       localID: "weebcentral")])
        transport.indexes[indexURL] = .index(RepositoryIndex(format: 1, name: "Test Repository",
                                                             bundles: [bundle]))
    }

    @discardableResult
    private func installWeebCentral(adult: String = "none") async throws -> QualifiedSourceID {
        try serveWeebCentral(adult: adult)
        let repository = try await installer.addRepository(at: indexURL)
        return try await installer.install(localId: "weebcentral", from: repository.id).qualifiedId
    }

    private func installedSource(adult: String = "none",
                                 elevated: Bool = false) async throws -> MangaSource {
        let id = try await installWeebCentral(adult: adult)
        if elevated {
            try installer.treatAsAdult(id)
        }
        registrar.sync(store.snapshot)
        await Task.yield()
        return try XCTUnwrap(registry.source(id: id.rawValue))
    }

    // MARK: Criterion 8, clause "an installed Source appears in SourceRegistry"

    func testAnInstalledSourceAppearsInTheRegistryAndAnUninstalledOneLeaves() async throws {
        try serveWeebCentral()
        let repository = try await installer.addRepository(at: indexURL)
        let expectedID = ExtensionInstaller.qualifiedID(repositoryID: repository.id,
                                                        localId: "weebcentral")
        XCTAssertNil(registry.source(id: expectedID.rawValue), "adding a repository registers nothing")

        let installed = try await installer.install(localId: "weebcentral", from: repository.id)

        let source = try XCTUnwrap(registry.source(id: installed.qualifiedId.rawValue))
        XCTAssertEqual(source.name, "WeebCentral")
        XCTAssertEqual(registry.sources.map(\.id), ["mangadex", installed.qualifiedId.rawValue],
                       "built-ins first, then installed Sources; nothing substituted")

        try installer.uninstall(installed.qualifiedId)
        XCTAssertNil(registry.source(id: installed.qualifiedId.rawValue))
        XCTAssertEqual(registry.sources.map(\.id), ["mangadex"])
    }

    func testDisablingRemovesTheSourceAndEnablingRestoresIt() async throws {
        let id = try await installWeebCentral()

        try installer.disable(id)
        XCTAssertNil(registry.source(id: id.rawValue))

        try installer.enable(id)
        XCTAssertNotNil(registry.source(id: id.rawValue))
    }

    // MARK: Criterion 8, clause "is selectable as the browse source"

    func testAnInstalledSourceIsSelectableAsTheBrowseSource() async throws {
        let id = try await installWeebCentral()

        XCTAssertTrue(registry.visibleSources(includeAdult: false).contains { $0.id == id.rawValue },
                      "the picker offers it")
        registry.activeSourceID = id.rawValue
        XCTAssertEqual(registry.active?.id, id.rawValue)

        // Uninstalling the browse source moves browsing off it rather than leaving the
        // picker pointed at a Source that is no longer there.
        try installer.uninstall(id)
        XCTAssertEqual(registry.activeSourceID, "mangadex")
        XCTAssertEqual(registry.active?.id, "mangadex")
    }

    // MARK: Criterion 8, clause "serves … through ExtensionRuntime" — through the registry

    func testTheRegisteredSourceServesSearchAndStampsItsQualifiedId() async throws {
        let id = try await installWeebCentral()
        let source = try XCTUnwrap(registry.source(id: id.rawValue))

        let results = try await source.search(title: "berserk", limit: 8, offset: 0)

        XCTAssertFalse(results.isEmpty)
        XCTAssertTrue(results.allSatisfy { $0.sourceId == id.rawValue })
        XCTAssertEqual(host.invocations.map(\.0), [.search])
    }

    // MARK: Criterion 8, clause "so that source(for:) routes back to it"

    func testAMangaFromTheInstalledSourceRoutesBackToIt() async throws {
        let id = try await installWeebCentral()
        let source = try XCTUnwrap(registry.source(id: id.rawValue))
        let results = try await source.search(title: "berserk", limit: 8, offset: 0)
        let manga = try XCTUnwrap(results.first)

        XCTAssertEqual(registry.source(for: manga)?.id, id.rawValue)
        XCTAssertEqual(registry.sourceForRefresh(sourceId: manga.sourceId)?.id, id.rawValue)
    }

    // MARK: Adult gating reaches installed Sources

    func testAMixedSourceIsVisibleButHasAdultContent() async throws {
        XCTAssertFalse(registry.hasAdultSource)
        let id = try await installWeebCentral(adult: "mixed")
        registrar.sync(store.snapshot)
        await Task.yield()

        XCTAssertTrue(registry.hasAdultSource, "the toggle has something to gate")
        // ADR-0022 A6: a mixed Source is visible; only its adult titles are filtered.
        XCTAssertTrue(registry.visibleSources(includeAdult: false).contains { $0.id == id.rawValue })
        XCTAssertTrue(registry.visibleSources(includeAdult: true).contains { $0.id == id.rawValue })

        registry.activeSourceID = id.rawValue
        registry.enforceAdultGating(includeAdult: false)
        // ADR-0022 A6: a visible mixed Source remains active when adult content is hidden.
        XCTAssertEqual(registry.activeSourceID, id.rawValue)
    }

    /// ADR-0022 A6: a `mixed` Source is visible; only its adult titles are filtered.
    func testAMixedInstallIsNotHiddenWholeButDeclaresAdultTitles() async throws {
        let source = try await installedSource(adult: "mixed")
        XCTAssertFalse(source.isNSFW)
        XCTAssertTrue(source.declaresAdultTitles)
        XCTAssertTrue(registry.hasAdultSource)
        XCTAssertTrue(registry.visibleSources(includeAdult: false).contains { $0.id == source.id })
    }

    func testAnAdultOnlyInstallIsHiddenWhole() async throws {
        let source = try await installedSource(adult: "adultOnly")
        XCTAssertTrue(source.isNSFW)
        XCTAssertTrue(source.declaresAdultTitles)
        XCTAssertFalse(registry.visibleSources(includeAdult: false).contains { $0.id == source.id })
    }

    /// "Treat as adult" is the reader calling the Source adult; it still hides it whole.
    func testALocalElevationHidesTheSourceWhole() async throws {
        let source = try await installedSource(adult: "none", elevated: true)
        XCTAssertTrue(source.isNSFW)
        XCTAssertTrue(source.declaresAdultTitles)
    }

    /// "Treat as adult" (design §6.9) changes the record, not the lifecycle registry;
    /// the gate has to follow the record.
    func testTreatAsAdultElevatesANoneSourceIntoTheGate() async throws {
        let id = try await installWeebCentral()
        XCTAssertFalse(registry.hasAdultSource)

        try installer.treatAsAdult(id)
        XCTAssertTrue(registry.hasAdultSource)
        XCTAssertFalse(registry.visibleSources(includeAdult: false).contains { $0.id == id.rawValue })

        try installer.clearAdultElevation(id)
        XCTAssertFalse(registry.hasAdultSource)
    }

    // MARK: Launch

    /// The installed set is restored from the store at launch, re-validated from the raw
    /// declaration, and served — and a stored declaration the host refuses is not.
    func testInstalledSourcesAreRestoredAtLaunchFromTheStore() async throws {
        let id = try await installWeebCentral()

        let relaunchedStore = RepositoryStore(directory: directory)
        let relaunchedLifecycle = SourceLifecycleRegistry()
        let relaunchedInstaller = ExtensionInstaller(store: relaunchedStore,
                                                     registry: relaunchedLifecycle,
                                                     transport: transport,
                                                     dataEraser: RecordingDataEraser(storage: storage),
                                                     acknowledgeAdult: { _ in true })
        let relaunchedRegistry = SourceRegistry(sources: [BuiltInStubSource(id: "mangadex",
                                                                            chapterNumbers: [])], defaults: defaults)
        relaunchedInstaller.restoreInstalledSources()
        _ = ExtensionSourceRegistrar(store: relaunchedStore, lifecycle: relaunchedLifecycle,
                                     host: host, registry: relaunchedRegistry)

        let restored = try XCTUnwrap(relaunchedRegistry.source(id: id.rawValue))
        let chapters = try await restored.chapters(mangaId: PortFixtures.weebSeriesID)
        XCTAssertFalse(chapters.isEmpty, "served from the script the store kept")
    }

    func testUninstalledSourceRemainsUnavailableAfterRelaunch() async throws {
        let id = try await installWeebCentral()
        try installer.uninstall(id)

        // A second launch has no in-memory lifecycle entries. The retained store record
        // must still make this qualified id unavailable rather than falling back to the
        // currently active Source.
        let relaunchedStore = RepositoryStore(directory: directory)
        let relaunchedLifecycle = SourceLifecycleRegistry()
        let relaunchedInstaller = ExtensionInstaller(
            store: relaunchedStore, registry: relaunchedLifecycle, transport: transport,
            dataEraser: RecordingDataEraser(storage: storage), acknowledgeAdult: { _ in true })
        let relaunchedRegistry = SourceRegistry(sources: [BuiltInStubSource(
            id: "mangadex", chapterNumbers: [])], defaults: defaults)
        relaunchedInstaller.restoreInstalledSources()
        _ = ExtensionSourceRegistrar(store: relaunchedStore, lifecycle: relaunchedLifecycle,
                                     host: host, registry: relaunchedRegistry)

        let uninstalledManga = Manga(id: "manga-from-uninstalled-source",
                                     sourceId: id.rawValue, title: "Title", description: "",
                                     status: "ongoing", year: nil, coverURL: nil, malId: nil)
        XCTAssertNil(relaunchedRegistry.source(for: uninstalledManga))

        let legacyManga = Manga(id: "legacy-manga", sourceId: "mangadex",
                                title: "Legacy", description: "", status: "ongoing", year: nil,
                                coverURL: nil, malId: nil)
        XCTAssertEqual(relaunchedRegistry.source(for: legacyManga)?.id, "mangadex")
    }

    func testASourceRefusedAtLaunchIsNotServed() async throws {
        let id = try await installWeebCentral()

        let relaunchedStore = RepositoryStore(directory: directory)
        let relaunchedLifecycle = SourceLifecycleRegistry()
        // A host that retired Host API 1.x refuses the stored declaration.
        let relaunchedInstaller = ExtensionInstaller(
            store: relaunchedStore, registry: relaunchedLifecycle, transport: transport,
            dataEraser: RecordingDataEraser(storage: storage),
            hostAPI: HostAPISupport(installedVersions: [HostAPIVersion(major: 2, minor: 0)]),
            acknowledgeAdult: { _ in true })
        let relaunchedRegistry = SourceRegistry(sources: [BuiltInStubSource(id: "mangadex",
                                                                            chapterNumbers: [])], defaults: defaults)
        relaunchedInstaller.restoreInstalledSources()
        _ = ExtensionSourceRegistrar(store: relaunchedStore, lifecycle: relaunchedLifecycle,
                                     host: host, registry: relaunchedRegistry)

        XCTAssertNotNil(relaunchedInstaller.launchRefusals[id])
        XCTAssertNil(relaunchedRegistry.source(id: id.rawValue))
    }

    /// The production graph does the same wiring: `AppComposition` restores installed
    /// Sources into the registry it owns — the one views take from the environment.
    func testAppCompositionRestoresInstalledSourcesIntoItsRegistry() async throws {
        let id = try await installWeebCentral()
        let defaults = makeTestDefaults("InstalledSourceRegistrationTests")

        let composition = AppComposition(defaults: defaults, directory: directory,
                                         registry: SourceRegistry(sources: [BuiltInStubSource(
                                            id: "mangadex", chapterNumbers: [])], defaults: defaults))

        XCTAssertNotNil(composition.registry.source(id: id.rawValue))
        let extensions = try XCTUnwrap(composition.extensions)
        XCTAssertTrue(extensions.installer.launchRefusals.isEmpty)

        try extensions.installer.uninstall(id)
        XCTAssertNil(composition.registry.source(id: id.rawValue))
    }

    // MARK: Criterion 9

    /// A Work with two Listings — the installed Source's and MangaDex's — ranked by
    /// chapter count so the installed one wins (ADR-0004). Returns the Work and the two
    /// keys.
    private func workWithTwoListings(installed id: QualifiedSourceID,
                                     counts: ListingCountCache,
                                     works: WorkStore) -> (WorkID, ListingKey, ListingKey) {
        let extensionManga = Manga(id: PortFixtures.weebSeriesID, sourceId: id.rawValue,
                                   title: "Berserk", description: "", status: "ongoing",
                                   year: nil, coverURL: nil, malId: 2)
        let mangadexManga = Manga(id: "md-berserk", sourceId: "mangadex",
                                  title: "Berserk", description: "", status: "ongoing",
                                  year: nil, coverURL: nil, malId: 2)
        let workID = works.mint(from: extensionManga)
        let merged = works.mint(from: mangadexManga)
        XCTAssertEqual(merged, workID, "both Listings share a MAL id, so one Work")
        let extensionKey = ListingKey(extensionManga)
        let mangadexKey = ListingKey(mangadexManga)
        counts.record(40, for: extensionKey)
        counts.record(2, for: mangadexKey)
        return (workID, extensionKey, mangadexKey)
    }

    /// Criterion 9, clauses "without data loss" and "fulfillment ranking chooses another
    /// registered Source where one exists".
    func testUninstallingTheChosenSourceMovesFulfillmentToTheOtherListingAndLosesNothing() async throws {
        let id = try await installWeebCentral()
        let works = WorkStore(directory: directory)
        let counts = ListingCountCache(directory: directory)
        let defaults = makeTestDefaults("InstalledSourceRegistrationTests")
        let preferences = SourcePreferenceStore(defaults: defaults, works: works)
        let fulfillment = FulfillmentCoordinator(works: works, registry: registry,
                                                 counts: counts, preferences: preferences)
        let (workID, extensionKey, mangadexKey) = workWithTwoListings(installed: id,
                                                                      counts: counts, works: works)
        let history = HistoryStore(defaults: defaults, works: works, chapterCompleted: { _ in })
        history.record(manga: Manga(id: extensionKey.mangaId, sourceId: id.rawValue, title: "Berserk",
                                    description: "", status: "ongoing", year: nil, coverURL: nil,
                                    malId: 2),
                       chapter: Chapter(id: "c1", number: "1", title: nil),
                       position: ReadingPosition(page: 3), pageCount: 10)
        preferences.choose(extensionKey, for: workID)

        XCTAssertEqual(fulfillment.chosenListing(for: workID), extensionKey,
                       "the pinned, better-counted Listing is the one that opens")
        XCTAssertEqual(fulfillment.candidates(for: workID).map(\.key), [extensionKey, mangadexKey])

        try installer.uninstall(id)

        // The ranking chooses the other registered Source.
        XCTAssertEqual(fulfillment.candidates(for: workID).map(\.key), [mangadexKey])
        XCTAssertEqual(fulfillment.chosenListing(for: workID), mangadexKey)

        // Nothing of the reader's is lost: the Listing, the pin, the history entry.
        XCTAssertEqual(Set(works.work(workID)?.listings ?? []), [extensionKey, mangadexKey])
        XCTAssertEqual(preferences.choice(for: workID), extensionKey, "the pin waits for a reinstall")
        XCTAssertEqual(history.entries.first?.chapterId, "c1")
        XCTAssertEqual(store.source(id)?.state, .uninstalled, "the record is retained")

        // Reinstalling reconnects: the pin applies again and the Source is chosen again.
        let repository = try XCTUnwrap(store.repositories.first)
        _ = try await installer.install(localId: "weebcentral", from: repository.id)
        XCTAssertEqual(fulfillment.chosenListing(for: workID), extensionKey)
    }

    /// Criterion 9, clause "where one exists": with no other Listing, nothing is chosen
    /// and nothing is invented.
    func testWithNoOtherListingFulfillmentChoosesNothingRatherThanAnUnregisteredSource() async throws {
        let id = try await installWeebCentral()
        let works = WorkStore(directory: directory)
        let counts = ListingCountCache(directory: directory)
        let defaults = makeTestDefaults("InstalledSourceRegistrationTests")
        let fulfillment = FulfillmentCoordinator(works: works, registry: registry, counts: counts,
                                                 preferences: SourcePreferenceStore(defaults: defaults, works: works))
        let manga = Manga(id: PortFixtures.weebSeriesID, sourceId: id.rawValue, title: "Berserk",
                          description: "", status: "ongoing", year: nil, coverURL: nil, malId: nil)
        let workID = works.mint(from: manga)
        XCTAssertEqual(fulfillment.chosenListing(for: workID), ListingKey(manga))

        try installer.uninstall(id)

        XCTAssertNil(fulfillment.chosenListing(for: workID))
        XCTAssertEqual(fulfillment.candidates(for: workID), [])
        XCTAssertEqual(works.work(workID)?.listings, [ListingKey(manga)], "the Listing is kept")
    }

    /// Criterion 9, clause "degrades to unavailable": the instance a detail page adopted
    /// before the uninstall fails as unavailable, not with a foreign source's error.
    func testTheAdoptedInstanceDegradesToUnavailableAfterUninstall() async throws {
        let id = try await installWeebCentral()
        let manga = Manga(id: PortFixtures.weebSeriesID, sourceId: id.rawValue, title: "Berserk",
                          description: "", status: "ongoing", year: nil, coverURL: nil, malId: nil)
        let vm = MangaDetailViewModel(manga: manga)
        vm.adopt(registry: registry)
        await vm.loadAsync()
        XCTAssertNil(vm.errorMessage)
        XCTAssertFalse(vm.chapters.isEmpty)

        try installer.uninstall(id)
        await vm.loadAsync()

        XCTAssertEqual(vm.errorMessage, ExtensionSourceError.unavailable(name: "WeebCentral").errorDescription)
    }

    func testInstalledPackageRunsWeebCentralAgainstPinnedPortFixtures() async throws {
        var measurements: [String: Double] = [:]
        func measured<T>(_ operation: String, _ body: () async throws -> T) async rethrows -> T {
            let start = Date()
            let result = try await body()
            measurements[operation] = Date().timeIntervalSince(start) * 1_000
            return result
        }
        let fixtureDirectory = PortFixtures.packageDirectory
        let indexURL = URL(string: "https://fixture.test/index.json")!
        let indexBytes = try Data(contentsOf: fixtureDirectory.appendingPathComponent("index.json"))
        let scriptBytes = try Data(contentsOf: fixtureDirectory.appendingPathComponent("engine.js"))
        let parsed: RepositoryIndex
        switch RepositoryIndexValidator.validate(json: indexBytes, indexURL: indexURL) {
        case .success(let value): parsed = value
        case .failure(let error): throw error
        }
        let scriptURL = parsed.bundles[0].scriptURL
        transport.indexes[indexURL] = .index(parsed)
        transport.scripts[scriptURL] = scriptBytes

        let repository = try await measured("add") { try await installer.addRepository(at: indexURL) }
        _ = try await measured("refresh") { try await installer.refresh(repository.id) }
        let installed = try await measured("install") {
            try await installer.install(localId: "weebcentral", from: repository.id)
        }
        let source = try XCTUnwrap(registry.source(id: installed.qualifiedId.rawValue) as? ExtensionSource)
        XCTAssertEqual(source.script, String(decoding: scriptBytes, as: UTF8.self),
                       "the installed package bytes must supply the engine")
        XCTAssertEqual(source.script, PortFixtures.bundleScript,
                       "the installed package engine is the pinned repository script")
        XCTAssertEqual(source.declaration.name, "WeebCentral",
                       "the installed package declaration must supply its Source")

        let expectedPort = try PortFixtures.weebCentral()
        let expectedSearchPage = try await expectedPort.listings(.search,
                                                                  request: ["query": "berserk",
                                                                           "page": ["cursor": NSNull(), "limit": 8]])
        let actualSearch = try await measured("search") {
            try await source.search(title: "berserk", limit: 8, offset: 0)
        }
        XCTAssertEqual(actualSearch.map(\.title), expectedSearchPage.items.map(\.title))

        let expectedDetailValue = try expectedPort.validator.validateDetail(
            try await expectedPort.runtime.invoke(.detail, request: ["listingId": PortFixtures.weebSeriesID])).value.toMangaDetail()
        let actualDetail = try await measured("detail") {
            try await source.mangaDetail(id: PortFixtures.weebSeriesID)
        }
        XCTAssertEqual(actualDetail.description, expectedDetailValue.description)
        XCTAssertEqual(actualDetail.authors, expectedDetailValue.authors)
        XCTAssertEqual(actualDetail.status, "ongoing")
        XCTAssertEqual(actualDetail.year, 2022)
        XCTAssertEqual(actualDetail.tags.map(\.name), expectedDetailValue.tags.map(\.name))
        XCTAssertEqual(actualDetail.contentRating, expectedDetailValue.contentRating)

        let expectedChapters = try expectedPort.validator.validateChapters(
            try await expectedPort.runtime.invoke(.chapters, request: ["listingId": PortFixtures.weebSeriesID])).value.map { $0.toChapter() }
        let actualChapters = try await measured("chapters") {
            try await source.chapters(mangaId: PortFixtures.weebSeriesID)
        }
        XCTAssertEqual(actualChapters, expectedChapters)

        let expectedPages = try expectedPort.validator.validatePages(
            try await expectedPort.runtime.invoke(.pages, request: ["chapterId": PortFixtures.weebChapterID,
                                                                      "quality": "original"])).value.map(\.url)
        let actualPages = try await measured("pages") {
            try await source.pageURLs(chapterId: PortFixtures.weebChapterID,
                                      preferDataSaver: false)
        }
        XCTAssertEqual(actualPages, expectedPages)

        let fileManager = FileManager.default
        let repositoryBytes = try fileManager.attributesOfItem(
            atPath: directory.appendingPathComponent("repositories.json").path)[.size] as? NSNumber
        let hostStorageURL = directory.appendingPathComponent("extension-storage.json")
        let hostStorageByteCount = fileManager.fileExists(atPath: hostStorageURL.path)
            ? (try fileManager.attributesOfItem(atPath: hostStorageURL.path)[.size] as? NSNumber)?.intValue ?? 0
            : 0
        let scriptPath = store.scriptFileURL(for: installed.bundleId, in: repository.id)
        let packageBytes = try fileManager.attributesOfItem(atPath: scriptPath.path)[.size] as? NSNumber
        let requests = "add=\(transport.indexFetches.prefix(1).count), "
            + "refresh=\(transport.indexFetches.dropFirst().count), "
            + "install=\(transport.scriptFetches.count), search=1, detail=1, chapters=1, pages=1"
        print("S6_BUDGET milliseconds=\(measurements) requests={\(requests)} "
              + "storage.repositories.json=\(repositoryBytes?.intValue ?? -1) "
              + "storage.extension-storage.json=\(hostStorageByteCount) "
              + "package=\(packageBytes?.intValue ?? -1) index=\(indexBytes.count) script=\(scriptBytes.count)")
    }
}

// MARK: - Image-load report target (ADR-0003 Amendment 9, design §2)

@MainActor
final class ImageLoadReportTargetTests: XCTestCase {

    private static let qualifiedID = "6f1d9c2e-4b7a-4c1e-9e3d-2a8b5c7d1f00:reporting"

    private func source(imageLoadReports: String?) throws -> ExtensionSource {
        let reports = imageLoadReports.map { ", \"imageLoadReports\": \($0)" } ?? ""
        let declaration = try PortFixtures.declaration("""
        {
          "localId": "reporting",
          "name": "Reporting",
          "engine": "echo",
          "adult": "none",
          "capabilities": { "search": true, "popular": true, "detail": true,
                            "chapters": true, "pages": true },
          "languages": { "mode": "fixed", "values": ["en"] },
          "network": { "httpOrigins": ["https://api.example.test", "https://report.example.test"],
                       "browserOrigins": [],
                       "assetOrigins": ["https://uploads.example.test", "https://*.nodes.example.test"]\(reports) },
          "hostAPI": { "minimum": "1.3", "maximumExclusive": "2.0" },
          "configuration": {}
        }
        """, qualifiedId: Self.qualifiedID)
        let lifecycle = SourceLifecycleRegistry()
        try lifecycle.register(declaration)
        return ExtensionSource(declaration: declaration, script: PortFixtures.bundleScript,
                               isNSFW: false, lifecycle: lifecycle,
                               host: FixtureSourceHost(site: PortFixtures.weebCentralSite))
    }

    func testASourceThatDoesNotOptInHasNoTarget() throws {
        let source: any MangaSource = try source(imageLoadReports: nil)
        XCTAssertNil(source.imageLoadReportTarget)
    }

    /// Read through `any MangaSource`: an extension-only member would dispatch statically
    /// and always return the protocol default, which is the bug this pins.
    func testAnOptedInSourceExposesItsTargetThroughTheProtocol() throws {
        let source: any MangaSource = try source(imageLoadReports: """
        { "endpoint": "https://report.example.test/report", "origins": ["https://*.nodes.example.test"] }
        """)
        XCTAssertEqual(source.imageLoadReportTarget,
                       ImageLoadReportTarget(sourceID: QualifiedSourceID(rawValue: Self.qualifiedID),
                                             endpoint: URL(string: "https://report.example.test/report")!,
                                             origins: ["https://*.nodes.example.test"]))
    }

    func testSourcesWithoutADeclarationHaveNoTarget() {
        let local: any MangaSource = LocalSource(store: LocalLibraryStore(
            root: makeTestDirectory("ExtensionSourceTests")
                .appendingPathComponent("ImageLoadReportTarget-\(UUID().uuidString)")))
        XCTAssertNil(local.imageLoadReportTarget)
    }

    func testCoversMatchesOnlyTheListedOriginsWithTheAssetOriginMatcher() {
        let target = ImageLoadReportTarget(sourceID: QualifiedSourceID(rawValue: Self.qualifiedID),
                                           endpoint: URL(string: "https://report.example.test/report")!,
                                           origins: ["https://*.nodes.example.test",
                                                     "https://uploads.example.test"])
        let covered = ["https://a1.nodes.example.test/data/hash/1.png",
                       "https://A1.NODES.example.test/data/hash/1.png",
                       "https://a1.nodes.example.test:443/data/hash/1.png",
                       "https://uploads.example.test/covers/1.jpg"]
        let notCovered = ["https://a.b.nodes.example.test/data/hash/1.png",  // one label only
                          "https://nodes.example.test/data/hash/1.png",      // the bare suffix
                          "http://a1.nodes.example.test/data/hash/1.png",    // not https
                          "https://a1.nodes.example.test:8443/data/1.png",   // another origin
                          "https://api.example.test/data/1.png",
                          "file:///tmp/1.png"]
        for url in covered {
            XCTAssertTrue(target.covers(URL(string: url)!), url)
        }
        for url in notCovered {
            XCTAssertFalse(target.covers(URL(string: url)!), url)
        }
    }
}
