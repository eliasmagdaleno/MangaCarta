import XCTest
@testable import Etoki

@MainActor
final class RepositorySettingsViewModelTests: XCTestCase {
    func testRepositoryLinkDecodesAnHTTPSAddressWithItsOwnQuery() throws {
        let link = try XCTUnwrap(URL(string: "etoki://add-repository?url=https%3A%2F%2Fexample.org%2Findex.json%3Fchannel%3Dstable"))
        XCTAssertEqual(RepositoryLink.address(from: link)?.absoluteString, "https://example.org/index.json?channel=stable")
    }

    func testRepositoryLinkRejectsInsecureOrAmbiguousAddresses() throws {
        let links = [
            "etoki://add-repository?url=http%3A%2F%2Fexample.org",
            "etoki://add-repository?url=https%3A%2F%2Fname%3Asecret%40example.org",
            "etoki://add-repository?url=https%3A%2F%2Fexample.org&url=https%3A%2F%2Fexample.net",
            "etoki://other?url=https%3A%2F%2Fexample.org",
            "etoki://add-repository",
            "etoki://add-repository?url=",
            "etoki://add-repository?url=https%3A%2F%2F",
            "etoki://add-repository?url=file%3A%2F%2F%2Findex.json",
            "mangareader://add-repository?url=https%3A%2F%2Fexample.org"
        ]
        for link in links {
            XCTAssertNil(RepositoryLink.address(from: try XCTUnwrap(URL(string: link))))
        }
    }

    func testRemovingARepositoryNamesTheSourcesThatGoAndSaysTheLibraryStays() {
        let kept = "Your library and reading history are kept. To get it back, add its address again."
        XCTAssertEqual(RepositorySettingsViewModel.removeRepositoryCopy(sourceNames: []), kept)
        let one = RepositorySettingsViewModel.removeRepositoryCopy(sourceNames: ["Alpha"])
        XCTAssertEqual(one, "This also uninstalls Alpha. " + kept)
        let two = RepositorySettingsViewModel.removeRepositoryCopy(sourceNames: ["Alpha", "Beta"])
        XCTAssertTrue(two.contains("Alpha") && two.contains("Beta"))
    }

    private var directory: URL!
    private var defaults: UserDefaults!

    override func setUp() {
        directory = makeTestDirectory("RepositorySettingsViewModelTests")
            .appendingPathComponent("RepositorySettingsViewModelTests-\(UUID().uuidString)", isDirectory: true)
        defaults = makeTestDefaults("RepositorySettingsViewModelTests")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeModel() throws -> RepositorySettingsViewModel {
        let composition = AppComposition(defaults: defaults, directory: directory,
                                         repositoryTransport: AppComposition.RepositorySettingsUITestTransport())
        return RepositorySettingsViewModel(composition: try XCTUnwrap(composition.extensions), defaults: defaults)
    }

    func testTrustHandleDeclinesWithoutScreenAndSheetAnswersAreExplicit() async throws {
        let index = try RepositoryTrustTests.signed()
        let request = RepositoryTrustRequest(repositoryName: index.name, url: RepositorySigningFixture.indexURL,
                                             key: try XCTUnwrap(index.signing?.key), reason: .firstAdd)
        let unattached = RepositoryTrustHandle()
        let defaultAnswer = await unattached.confirm(request)
        XCTAssertFalse(defaultAnswer)
        let model = try makeModel()
        let first = Task { await model.composition.repositoryTrust.confirm(request) }
        for _ in 0..<100 where model.pendingTrust == nil { await Task.yield() }
        XCTAssertEqual(model.pendingTrust, request)
        model.answerTrust(false)
        let declined = await first.value
        XCTAssertFalse(declined)
        let second = Task { await model.composition.repositoryTrust.confirm(request) }
        for _ in 0..<100 where model.pendingTrust == nil { await Task.yield() }
        XCTAssertEqual(model.pendingTrust, request)
        model.answerTrust(true)
        let accepted = await second.value
        XCTAssertTrue(accepted)
        XCTAssertNil(model.pendingTrust)
    }

    func testBadURLIsAReaderFacingSentence() throws {
        let model = try makeModel()
        model.addRepository("http://example.test/index.json")
        XCTAssertEqual(model.errorMessage, "Enter a valid HTTPS repository URL.")
    }

    func testLanguageChangePersistsChoiceAndInvalidatesOnlyThatSourcesCounts() {
        let counts = ListingCountCache(directory: directory.appendingPathComponent("language-counts"))
        let changed = ListingKey(sourceId: "repo:manga", mangaId: "one")
        let retained = ListingKey(sourceId: "repo:other", mangaId: "one")
        counts.record(8, for: changed)
        counts.record(11, for: retained)

        RepositorySettingsViewModel.applyLanguageChange("es", qualifiedID: changed.sourceId,
                                                         defaults: defaults, listingCounts: counts)

        XCTAssertEqual(SourceLanguageSetting.stored(for: changed.sourceId, defaults: defaults), "es")
        XCTAssertNil(counts.count(for: changed))
        XCTAssertEqual(counts.count(for: retained), 11)
    }

    /// A URL pasted with a stray space or newline is the same URL; rejecting it showed an
    /// error the reader could not see behind the keyboard.
    func testAddTrimsSurroundingWhitespaceFromAPastedURL() async throws {
        let model = try makeModel()
        model.addRepository("  https://fixture.invalid/index.json\n")
        let url = URL(string: "https://fixture.invalid/index.json")!
        for _ in 0..<200 where model.composition.repositories.repository(at: url) == nil { await Task.yield() }
        XCTAssertNil(model.errorMessage)
        XCTAssertEqual(model.composition.repositories.repository(at: url)?.state, .active)
    }

    func testIndexRejectionIsAReaderFacingSentence() throws {
        let model = try makeModel()
        let message = model.sentence(for: RepositoryIndexError.unsupportedFormat(path: "format", value: 2))
        XCTAssertTrue(message.hasSuffix("."))
        XCTAssertTrue(message.contains("not supported"))
    }

    func testDigestMismatchIsAReaderFacingSentence() throws {
        let model = try makeModel()
        let error = ExtensionInstallError.scriptDigestMismatch(expected: "expected", actual: "actual")
        XCTAssertTrue(model.sentence(for: error).contains("does not match what the repository promised"))
    }

    func testAdultDeclineIsAReaderFacingSentence() throws {
        let model = try makeModel()
        let message = model.sentence(for: ExtensionInstallError.adultAcknowledgementDeclined(localId: "adult"))
        XCTAssertEqual(message, "The install was cancelled. Nothing was added.")
        XCTAssertEqual(model.sentence(for: ExtensionInstallError.updateDeclined(localId: "adult")),
                       "The update was cancelled. The installed version was kept.")
        XCTAssertEqual(model.sentence(for: ExtensionInstallError.imageLoadReportsDeclined(localId: "general")),
                       "The Source was not installed or updated.")
    }

    func testUnreadableStoreIsNamedAndKept() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let storeFile = directory.appendingPathComponent("repositories.json")
        try Data("not json".utf8).write(to: storeFile)
        let model = try makeModel()
        model.refreshStoreStatus()
        XCTAssertTrue(model.storeUnreadable)
        XCTAssertEqual(model.errorMessage, "Installed Sources could not be read. Nothing was removed.")
    }

    func testDecliningAgeGateReturnsFalseWithoutPersistingConfirmation() async throws {
        let model = try makeModel()
        let url = URL(string: "https://fixture.invalid/index.json")!
        let repository = try await model.composition.installer.addRepository(at: url)
        let sourceID = ExtensionInstaller.qualifiedID(repositoryID: repository.id, localId: "fixture")
        let install = Task { try await model.composition.installer.install(localId: "fixture", from: repository.id) }
        for _ in 0..<100 where model.pendingAcknowledgement == nil { await Task.yield() }
        XCTAssertEqual(model.pendingAcknowledgement?.acknowledgement.classification, .mixed)
        XCTAssertEqual(model.pendingAcknowledgement?.asksForAge, true)
        model.answerAgeGate(false)
        do {
            _ = try await install.value
            XCTFail("declining the age gate must stop installation")
        } catch {
            XCTAssertEqual(error as? ExtensionInstallError, .adultAcknowledgementDeclined(localId: "fixture"))
        }
        XCTAssertNil(model.composition.repositories.source(sourceID))
        XCTAssertFalse(defaults.bool(forKey: RepositorySettingsViewModel.declaredAgeKey))
    }

    func testInstallNoticeIsOneSentenceOnInstallsAndAbsentOnUpdates() {
        func acknowledgement(_ adult: AdultClassification, isUpdate: Bool) -> AdultInstallAcknowledgement {
            AdultInstallAcknowledgement(sourceName: "Plain Source", repositoryName: "Repo",
                                        classification: adult, isUpdate: isUpdate)
        }
        for adult in [AdultClassification.none, .mixed, .adultOnly] {
            XCTAssertEqual(RepositorySettingsViewModel.installNotice(for: acknowledgement(adult, isUpdate: false)),
                           "Plain Source will receive your searches, the titles you open, and "
                           + "titles from your library that Etoki looks up there.")
            XCTAssertNil(RepositorySettingsViewModel.installNotice(for: acknowledgement(adult, isUpdate: true)))
        }
        let plain = acknowledgement(.none, isUpdate: false)
        XCTAssertEqual(RepositorySettingsViewModel.ageConfirmationCopy(for: plain, asksForAge: false), "")
        XCTAssertEqual(RepositorySettingsViewModel.acknowledgementTitle(
            for: .init(acknowledgement: plain, asksForAge: false)), "Install this Source?")
    }

    func testAcknowledgementTitleNamesTheStrongestDisclosure() {
        func title(_ adult: AdultClassification = .none, reports: Bool = false, open: Bool = false,
                   previous: AdultClassification? = nil, asksForAge: Bool = false) -> String {
            RepositorySettingsViewModel.acknowledgementTitle(for: .init(
                acknowledgement: AdultInstallAcknowledgement(
                    sourceName: "S", repositoryName: "R", classification: adult, sendsImageLoadReports: reports,
                    loadsFromOpenOrigins: open, previousClassification: previous), asksForAge: asksForAge))
        }
        XCTAssertEqual(title(.mixed, asksForAge: true), "Confirm your age")
        XCTAssertEqual(title(.mixed, previous: AdultClassification.none), "Source classification changed")
        XCTAssertEqual(title(.mixed, reports: true), "Adult Source")
        XCTAssertEqual(title(reports: true, open: true), "Open image origins")
        XCTAssertEqual(title(reports: true), "Image-load reports")
    }

    func testCancellingAnOrdinaryInstallAddsNothingAndConfirmingInstallsWithoutAnAgeAnswer() async throws {
        let composition = AppComposition(defaults: defaults, directory: directory, repositoryTransport:
            AppComposition.RepositorySettingsUITestTransport(includesPlainSource: true))
        let model = RepositorySettingsViewModel(composition: try XCTUnwrap(composition.extensions), defaults: defaults)
        let repository = try await model.composition.installer.addRepository(
            at: URL(string: "https://fixture.invalid/index.json")!)
        let sourceID = ExtensionInstaller.qualifiedID(repositoryID: repository.id, localId: "plain")

        model.install(localId: "plain", from: repository.id)
        for _ in 0..<200 where model.pendingAcknowledgement == nil { await Task.yield() }
        XCTAssertEqual(model.pendingAcknowledgement?.asksForAge, false)
        model.answerAgeGate(false)
        for _ in 0..<200 where model.errorMessage == nil { await Task.yield() }
        XCTAssertEqual(model.errorMessage, "The install was cancelled. Nothing was added.")
        XCTAssertNil(model.composition.repositories.source(sourceID))

        model.install(localId: "plain", from: repository.id)
        for _ in 0..<200 where model.pendingAcknowledgement == nil { await Task.yield() }
        model.answerAgeGate(true)
        for _ in 0..<200 where model.composition.repositories.source(sourceID) == nil { await Task.yield() }
        let record = try XCTUnwrap(model.composition.repositories.source(sourceID))
        XCTAssertFalse(defaults.bool(forKey: RepositorySettingsViewModel.declaredAgeKey),
                       "an ordinary install must not count as an age answer")

        let report = model.problemReport(for: record, appVersion: "1.0 (3)")
        XCTAssertEqual(report.source, .init(name: "Plain Source", id: "plain", version: 1))
        XCTAssertFalse(report.body.contains(repository.id.uuidString.lowercased()))
        XCTAssertFalse(report.body.contains("fixture.invalid"))
    }

    func testConfirmingAgeOncePersistsForLaterAcknowledgements() async throws {
        let model = try makeModel()
        let acknowledgement = AdultInstallAcknowledgement(sourceName: "Adult Source",
                                                          repositoryName: "Fixture Repo", classification: .mixed)
        let first = Task { await model.composition.adultAcknowledgement.acknowledge(acknowledgement) }
        await Task.yield()
        model.answerAgeGate(true)
        let firstAccepted = await first.value
        XCTAssertTrue(firstAccepted)
        XCTAssertTrue(defaults.bool(forKey: RepositorySettingsViewModel.declaredAgeKey))

        // Format design §7.1: a confirmed reader still sees the sheet name the Source and
        // its class, but is not asked again.
        let second = Task { await model.composition.adultAcknowledgement.acknowledge(acknowledgement) }
        for _ in 0..<100 where model.pendingAcknowledgement == nil { await Task.yield() }
        let pending = try XCTUnwrap(model.pendingAcknowledgement)
        XCTAssertEqual(pending.acknowledgement, acknowledgement)
        XCTAssertFalse(pending.asksForAge, "confirmed once per device; the sheet names, it does not ask")
        let copy = RepositorySettingsViewModel.ageConfirmationCopy(for: acknowledgement, asksForAge: false)
        XCTAssertTrue(copy.contains("Adult Source"))
        XCTAssertFalse(copy.contains("18 or over"))
        model.answerAgeGate(true)
        let secondAccepted = await second.value
        XCTAssertTrue(secondAccepted)
        XCTAssertNil(model.pendingAcknowledgement)
    }

    func testOverlappingAgeGateRequestsBothComplete() async throws {
        let model = try makeModel()
        let firstAcknowledgement = AdultInstallAcknowledgement(sourceName: "First Source",
                                                                repositoryName: "Fixture Repo",
                                                                classification: .mixed)
        let secondAcknowledgement = AdultInstallAcknowledgement(sourceName: "Second Source",
                                                                 repositoryName: "Fixture Repo",
                                                                 classification: .adultOnly)

        let first = Task { await model.composition.adultAcknowledgement.acknowledge(firstAcknowledgement) }
        for _ in 0..<100 where model.pendingAcknowledgement == nil { await Task.yield() }
        XCTAssertEqual(model.pendingAcknowledgement?.acknowledgement, firstAcknowledgement)

        let firstFinished = XCTestExpectation(description: "the replaced acknowledgement completes")
        let firstResult = Task {
            let result = await first.value
            firstFinished.fulfill()
            return result
        }
        let second = Task { await model.composition.adultAcknowledgement.acknowledge(secondAcknowledgement) }
        for _ in 0..<100 where model.pendingAcknowledgement?.acknowledgement != secondAcknowledgement {
            await Task.yield()
        }
        await fulfillment(of: [firstFinished], timeout: 1)
        let firstAccepted = await firstResult.value
        XCTAssertFalse(firstAccepted)

        model.answerAgeGate(true)
        let secondAccepted = await second.value
        XCTAssertTrue(secondAccepted)
    }

    func testAdultToggleRequiresBothAgeConfirmationAndRegisteredAdultSource() {
        let visible = RepositorySettingsViewModel.shouldShowAdultSourcesToggle(isConfirmed: true, hasRegisteredAdultSource: true)
        XCTAssertTrue(visible)
        XCTAssertFalse(RepositorySettingsViewModel.shouldShowAdultSourcesToggle(isConfirmed: false, hasRegisteredAdultSource: true))
        XCTAssertFalse(RepositorySettingsViewModel.shouldShowAdultSourcesToggle(isConfirmed: true, hasRegisteredAdultSource: false))
        XCTAssertFalse(RepositorySettingsViewModel.shouldShowAdultSourcesToggle(isConfirmed: false, hasRegisteredAdultSource: false))
    }

    func testTurningOffAdultSourcesPreferenceClearsAgeConfirmation() {
        defaults.set(true, forKey: RepositorySettingsViewModel.declaredAgeKey)
        RepositorySettingsViewModel.setAdultSourcesVisible(false, defaults: defaults)
        XCTAssertFalse(defaults.bool(forKey: RepositorySettingsViewModel.declaredAgeKey))
        XCTAssertFalse(defaults.bool(forKey: RepositorySettingsViewModel.showAdultSourcesKey))
    }

    func testAgeQuestionNamesUpdateOnAnUpdate() {
        func copy(isUpdate: Bool) -> String {
            RepositorySettingsViewModel.ageConfirmationCopy(for: AdultInstallAcknowledgement(
                sourceName: "S", repositoryName: "R", classification: .adultOnly,
                sendsImageLoadReports: true, isUpdate: isUpdate))
        }
        XCTAssertTrue(copy(isUpdate: false).hasSuffix("Confirm that you are 18 or over to install it."))
        XCTAssertTrue(copy(isUpdate: true).hasSuffix("Confirm that you are 18 or over to update it."))
    }

    func testGateCopyNamesTheDeclarationWithoutImplyingModeration() {
        let acknowledgement = AdultInstallAcknowledgement(sourceName: "Reader's Choice",
                                                          repositoryName: "Community Index", classification: .adultOnly)
        let copy = RepositorySettingsViewModel.ageConfirmationCopy(for: acknowledgement)
        XCTAssertTrue(copy.contains("Reader's Choice"))
        XCTAssertTrue(copy.contains("Community Index"))
        XCTAssertTrue(copy.contains("adult-only"), "the class is a word, not an enum case")
        XCTAssertTrue(copy.contains("18 or over"))
        XCTAssertTrue(copy.hasPrefix("Community Index declares"),
                      "the repository is named as the one classifying, not the developer")
        XCTAssertFalse(copy.localizedCaseInsensitiveContains("moderated"))
        XCTAssertFalse(copy.localizedCaseInsensitiveContains("approved"))
        XCTAssertFalse(copy.localizedCaseInsensitiveContains("is classified"),
                       "passive voice leaves the classifier unnamed")
    }

    func testReportCopyForGeneralSourceHasNoAgeOrClassificationSentence() {
        let acknowledgement = AdultInstallAcknowledgement(sourceName: "Image Source",
                                                          repositoryName: "Community Index",
                                                          classification: .none,
                                                          sendsImageLoadReports: true)
        let copy = RepositorySettingsViewModel.ageConfirmationCopy(for: acknowledgement,
                                                                    asksForAge: false)
        XCTAssertTrue(copy.contains("Image Source may have Etoki send page-loading statistics"))
        XCTAssertTrue(copy.contains("No cookies or identifiers are sent."))
        XCTAssertFalse(copy.contains("general content"))
        XCTAssertFalse(copy.contains("18 or over"))
        XCTAssertFalse(copy.contains("already confirmed"))
    }

    func testReportCopyOnlyAppearsWhenAcknowledgementRequestsIt() {
        let without = AdultInstallAcknowledgement(sourceName: "Source", repositoryName: "Repo",
                                                   classification: .none)
        XCTAssertFalse(RepositorySettingsViewModel.ageConfirmationCopy(for: without).contains("page-loading statistics"))
    }

    func testOpenAssetOriginsCopyUsesDesignDisclosure() {
        let acknowledgement = AdultInstallAcknowledgement(sourceName: "Reader's Choice",
                                                            repositoryName: "Community Index",
                                                            classification: .none,
                                                            loadsFromOpenOrigins: true)
        let copy = RepositorySettingsViewModel.ageConfirmationCopy(for: acknowledgement)
        XCTAssertEqual(copy, RepositorySettingsViewModel.openAssetOriginsCopy)
        XCTAssertTrue(copy.contains("Those sites see your IP address and which pages you open."))
        XCTAssertTrue(copy.contains("Etoki checks each address but cannot vet the sites."))
    }
}

extension RepositorySettingsViewModelTests {
    func testRefererDisclosureNamesExactOriginAndDestinationsWithAdultContext() throws {
        let policy = try imageRefererFixture(destinations: ["https://other.test", "https://cdn.test"]).referer
        for classification in [AdultClassification.none, .mixed] {
            let acknowledgement = AdultInstallAcknowledgement(sourceName: "Site", repositoryName: "Repo",
                classification: classification, imageReferer: policy, isUpdate: true)
            let copy = RepositorySettingsViewModel.ageConfirmationCopy(for: acknowledgement)
            XCTAssertTrue(copy.contains("https://site.test/"))
            XCTAssertTrue(copy.contains("https://cdn.test"))
            XCTAssertTrue(copy.contains("https://other.test"))
            XCTAssertTrue(copy.contains("No chapter address or cookies"))
            XCTAssertEqual(copy.contains("18 or over"), classification == .mixed)
            XCTAssertFalse(copy.contains("page-loading statistics"))
        }
    }

    func testRefererDisclosureSaysCoversAreIncludedOnlyWhenOptedIn() throws {
        for covers in [true, false] {
            let policy = try imageRefererFixture(covers: covers).referer
            let copy = RepositorySettingsViewModel.ageConfirmationCopy(for: AdultInstallAcknowledgement(
                sourceName: "Site", repositoryName: "Repo", classification: .none, imageReferer: policy))
            XCTAssertEqual(copy.contains("when loading pages and covers from its declared image hosts"), covers)
            XCTAssertEqual(copy.contains("when loading pages from its declared image hosts"), !covers)
            XCTAssertTrue(copy.contains("No chapter address or cookies"))
        }
    }
}
