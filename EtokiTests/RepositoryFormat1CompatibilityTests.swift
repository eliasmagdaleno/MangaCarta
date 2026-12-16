//
//  RepositoryFormat1CompatibilityTests.swift
//  MangaCartaTests
//
//  Format-2 acceptance criterion 2: unsigned repositories, and what is already saved about
//  them, keep working while signing is added around them.
//

import XCTest
@testable import MangaCarta

final class RepositoryFormat1CompatibilityTests: XCTestCase {
    private typealias Fixture = RepositorySigningFixture
    private typealias Answer = ScriptedRepositoryFetcher.Answer

    private func fetch(_ document: Data, supportedFormats: Set<Int>? = nil) async
        -> (Result<RepositoryIndexFetchOutcome, Error>, [URL]) {
        let fetcher = ScriptedRepositoryFetcher([
            Fixture.indexURL: Answer(body: document),
            Fixture.signatureURL: Answer(body: (try? Fixture.sign(document)) ?? Data())
        ])
        let transport = supportedFormats.map {
            URLSessionRepositoryTransport(resolver: PublicRepositoryResolver(), fetcher: fetcher, supportedFormats: $0)
        } ?? URLSessionRepositoryTransport(resolver: PublicRepositoryResolver(), fetcher: fetcher)
        do {
            return (.success(try await transport.fetchIndex(at: Fixture.indexURL)), fetcher.requests)
        } catch {
            return (.failure(error), fetcher.requests)
        }
    }

    func testFormat1MakesOneRequestAndHasNoSigning() async throws {
        let document = try Fixture.data(Fixture.format1Root())
        for formats in [nil, [1, 2]] as [Set<Int>?] {
            let (result, requests) = await fetch(document, supportedFormats: formats)
            guard case .index(let index) = try result.get() else { return XCTFail("expected an index") }
            XCTAssertEqual(index.format, 1)
            XCTAssertEqual(index.name, "Example Repository")
            XCTAssertEqual(index.bundles.map(\.id), ["example-engine"])
            XCTAssertNil(index.signing)
            XCTAssertEqual(requests, [Fixture.indexURL])
        }
    }

    /// Format-1 refusals are the parser's own, whichever formats the transport accepts.
    func testFormat1RefusalsAreUnchanged() async throws {
        var signedKeys = Fixture.format1Root()
        signedKeys["publicKey"] = Fixture.encodedPublicKey(Fixture.newKey)
        var noFormat = Fixture.format1Root()
        noFormat["format"] = nil
        let cases: [(Data, RepositoryIndexError)] = [
            (try Fixture.data(signedKeys), .unknownKey(path: "", key: "publicKey")),
            (try Fixture.data(noFormat), .missingKey(path: "format")),
            (Data("[]".utf8), .notAnObject(path: ""))
        ]
        for (document, expected) in cases {
            for formats in [nil, [1, 2]] as [Set<Int>?] {
                let (result, requests) = await fetch(document, supportedFormats: formats)
                guard case .failure(let error) = result else { return XCTFail("expected \(expected)") }
                XCTAssertEqual(error as? RepositoryIndexError, expected)
                XCTAssertEqual(requests, [Fixture.indexURL])
            }
        }
    }

    /// Slice 2 of the format 2 plan reverses this, together with the trust sheet.
    func testDefaultTransportStillRefusesFormat2() async throws {
        let document = try Fixture.data(Fixture.format2Root())
        let (result, requests) = await fetch(document)
        guard case .failure(let error) = result else { return XCTFail("format 2 must stay off") }
        XCTAssertEqual(error as? RepositoryIndexError, .unsupportedFormat(path: "format", value: 2))
        XCTAssertEqual(requests, [Fixture.indexURL])

        // And without a signature check there is no way into the parser at all.
        guard case .failure = RepositoryIndexValidator.validate(json: document, indexURL: Fixture.indexURL) else {
            return XCTFail("the unsigned parser must refuse format 2")
        }
    }

    /// `repositories-format1.json` is what `RepositoryStore` wrote on 2026-12-09, before any
    /// signing field existed. Later slices add fields; this file must always load.
    @MainActor
    func testRecordsWrittenByTheCurrentBuildStillDecode() throws {
        let directory = makeTestDirectory("RepositoryFormat1Compatibility")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fixture = URL(fileURLWithPath: "\(#filePath)").deletingLastPathComponent()
            .appendingPathComponent("__Fixtures__/repository-signing/repositories-format1.json")
        try FileManager.default.copyItem(at: fixture, to: directory.appendingPathComponent("repositories.json"))

        let store = RepositoryStore(directory: directory)

        XCTAssertNoThrow(try store.loadIfNeeded())
        let active = try XCTUnwrap(store.repositories.first { $0.state == .active })
        XCTAssertEqual(active.id, UUID(uuidString: "11111111-1111-4111-8111-111111111111"))
        XCTAssertEqual(active.indexURL, Fixture.indexURL)
        XCTAssertEqual(active.format, 1)
        XCTAssertNil(active.boundKey)
        XCTAssertEqual(store.repositories.filter { $0.state == .removed }.count, 1)

        let bundle = try XCTUnwrap(store.snapshot.bundles.values.first)
        XCTAssertEqual(bundle.version, 3)
        XCTAssertEqual(bundle.scriptSHA256, String(repeating: "a", count: 64))
        XCTAssertEqual(store.snapshot.bundles.count, 1)

        let sources = store.snapshot.sources.values.sorted { $0.localId < $1.localId }
        XCTAssertEqual(sources.map(\.localId), ["elevated", "example"])
        XCTAssertEqual(sources.map(\.state), [.disabled, .registered])
        XCTAssertEqual(sources.map(\.localAdultElevation), [.mixed, nil])
        XCTAssertEqual(sources.map(\.displayName), ["Example", "Example"])
    }
}
