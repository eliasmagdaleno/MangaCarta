//
//  RepositoryIndexSignatureTests.swift
//  MangaCartaTests
//
//  Format-2 acceptance criterion 1: an index and its detached Ed25519 signature verify over
//  the exact served bytes before anything is parsed. The repository format 2 design owns the
//  wire shape; its plan's sections 3 and 5.1 own the rules these tests name.
//
//  CryptoKit signatures differ on every call, so no test compares signature bytes it made.
//

import CryptoKit
import Network
import XCTest
@testable import MangaCarta

// MARK: - Fixtures

/// Test keys come from fixed, public byte seeds. They must never sign a real repository.
enum RepositorySigningFixture {
    static let oldKey = signingKey(firstByte: 0x00)
    static let newKey = signingKey(firstByte: 0x20)
    static let otherKey = signingKey(firstByte: 0x40)

    static let indexURL = URL(string: "https://repo.example/index.json")!
    static let signatureURL = URL(string: "https://repo.example/index.json.sig")!

    private static func signingKey(firstByte: UInt8) -> Curve25519.Signing.PrivateKey {
        let seed = Data((0..<32).map { firstByte + UInt8($0) })
        guard let key = try? Curve25519.Signing.PrivateKey(rawRepresentation: seed) else {
            preconditionFailure("a 32-byte seed is always a valid Ed25519 private key")
        }
        return key
    }

    static func base64url(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func encodedPublicKey(_ key: Curve25519.Signing.PrivateKey) -> String {
        base64url(key.publicKey.rawRepresentation)
    }

    static func sign(_ document: Data, with key: Curve25519.Signing.PrivateKey = newKey) throws -> Data {
        Data(base64url(try key.signature(for: document)).utf8)
    }

    static let declaration: [String: Any] = [
        "localId": "example", "name": "Example", "engine": "madara",
        "configuration": ["baseURL": "https://example.test"],
        "adult": "none",
        "capabilities": ["search": true, "popular": true, "detail": true,
                         "chapters": true, "pages": true],
        "languages": ["mode": "fixed", "values": ["en"]],
        "network": ["httpOrigins": ["https://example.test"]],
        "hostAPI": ["minimum": "1.0", "maximumExclusive": "2.0"]
    ]

    static func format1Root() -> [String: Any] {
        ["format": 1, "name": "Example Repository",
         "bundles": [["id": "example-engine", "version": 1, "script": "engine.js",
                      "scriptSHA256": String(repeating: "a", count: 64),
                      "sources": [declaration]]]]
    }

    static func format2Root() -> [String: Any] {
        var root = format1Root()
        root["format"] = 2
        root["publicKey"] = encodedPublicKey(newKey)
        root["sequence"] = 7
        return root
    }

    static func data(_ root: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: root)
    }

    static func rotationEntry(from old: Curve25519.Signing.PrivateKey = oldKey,
                              to new: Curve25519.Signing.PrivateKey = newKey,
                              reason: String = "planned rotation") throws -> [String: Any] {
        let payload = "{\"publicKey\":\"\(encodedPublicKey(old))\",\"replacement\":\"\(encodedPublicKey(new))\","
            + "\"reason\":\"\(reason)\"}"
        return ["publicKey": encodedPublicKey(old), "replacement": encodedPublicKey(new), "reason": reason,
                "signature": base64url(try old.signature(for: Data(payload.utf8)))]
    }

    struct RotationVector: Decodable {
        let oldKeySeedHex: String
        let oldPublicKey: String
        let oldFingerprint: String
        let newPublicKey: String
        let newFingerprint: String
        let payloadHex: String
        let signature: String

        var payload: Data {
            Data(stride(from: 0, to: payloadHex.count, by: 2).compactMap { offset in
                let start = payloadHex.index(payloadHex.startIndex, offsetBy: offset)
                return UInt8(payloadHex[start..<payloadHex.index(start, offsetBy: 2)], radix: 16)
            })
        }
    }

    static func rotationVector() throws -> RotationVector {
        let url = URL(fileURLWithPath: "\(#filePath)")
            .deletingLastPathComponent()
            .appendingPathComponent("__Fixtures__/repository-signing/rotation-vector.json")
        return try JSONDecoder().decode(RotationVector.self, from: Data(contentsOf: url))
    }
}

/// Answers by exact URL and records every request, from a public peer.
final class ScriptedRepositoryFetcher: URLSessionDataFetching, @unchecked Sendable {
    struct Answer {
        var status = 200
        var body = Data()
        var headers: [String: String] = [:]
    }

    private let lock = NSLock()
    private let answers: [URL: Answer]
    private var recorded: [URL] = []

    var requests: [URL] { lock.withLock { recorded } }

    init(_ answers: [URL: Answer]) { self.answers = answers }

    func fetch(_ request: URLRequest) async throws -> URLSessionFetchResult {
        guard let url = request.url else { throw URLError(.badURL) }
        lock.withLock { recorded.append(url) }
        guard let answer = answers[url],
              let response = HTTPURLResponse(url: url, statusCode: answer.status,
                                             httpVersion: "HTTP/1.1", headerFields: answer.headers) else {
            throw URLError(.cannotConnectToHost)
        }
        return URLSessionFetchResult(data: answer.body, response: response,
                                     connectedPeerAddress: "93.184.216.34", resourceFetchType: .networkLoad)
    }
}

struct PublicRepositoryResolver: HostNameResolving {
    func addresses(for host: String) async throws -> [String] { ["93.184.216.34"] }
}

// MARK: - Tests

final class RepositoryIndexSignatureTests: XCTestCase {
    private typealias Fixture = RepositorySigningFixture
    private typealias Answer = ScriptedRepositoryFetcher.Answer

    private func transport(_ fetcher: any URLSessionDataFetching) -> URLSessionRepositoryTransport {
        URLSessionRepositoryTransport(resolver: PublicRepositoryResolver(), fetcher: fetcher,
                                      supportedFormats: [1, 2])
    }

    private func verify(_ document: Data, signature: Data? = nil) throws
        -> Result<VerifiedRepositoryDocument, RepositoryIndexError> {
        RepositoryIndexVerifier.verify(document: document,
                                       signature: try signature ?? Fixture.sign(document))
    }

    /// Verifies and then parses, as the transport does, so a rule may live in either step.
    private func parse(_ root: [String: Any]) throws -> Result<RepositoryIndex, RepositoryIndexError> {
        try verify(Fixture.data(root)).flatMap {
            RepositoryIndexValidator.validate(verified: $0, indexURL: Fixture.indexURL)
        }
    }

    private func assertFetchFails(_ expected: RepositoryIndexError, from fetcher: any URLSessionDataFetching,
                                  file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await transport(fetcher).fetchIndex(at: Fixture.indexURL)
            XCTFail("expected \(expected)", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? RepositoryIndexError, expected, "got \(error)", file: file, line: line)
        }
    }

    // MARK: Exact bytes

    /// Spacing, key order and escapes no encoder would reproduce. Only the served bytes verify.
    private func oddlyWrittenDocument() -> Data {
        Data("""
        {  "sequence" : 7 ,
          "bundles":[ ],"name"\t: "Caf\\u00e9 \\/ Sources",
            "publicKey":"\(Fixture.encodedPublicKey(Fixture.newKey))",   "format":2 }

        """.utf8)
    }

    func testSignedIndexVerifiesOverExactServedBytes() async throws {
        let document = oddlyWrittenDocument()
        let fetcher = ScriptedRepositoryFetcher([
            Fixture.indexURL: Answer(body: document),
            Fixture.signatureURL: Answer(body: try Fixture.sign(document))
        ])

        let outcome = try await transport(fetcher).fetchIndex(at: Fixture.indexURL)

        guard case .index(let index) = outcome else { return XCTFail("expected an index, got \(outcome)") }
        XCTAssertEqual(index.format, 2)
        XCTAssertEqual(index.name, "Café / Sources")
        XCTAssertEqual(index.signing?.key.encoded, Fixture.encodedPublicKey(Fixture.newKey))
        XCTAssertEqual(index.signing?.sequence, 7)
        XCTAssertEqual(index.signing?.rotations, [])
        XCTAssertEqual(fetcher.requests, [Fixture.indexURL, Fixture.signatureURL])
    }

    func testOneChangedByteAnywhereIsRefused() throws {
        let document = oddlyWrittenDocument()
        let signature = try Fixture.sign(document)
        XCTAssertNoThrow(try verify(document, signature: signature).get())

        for index in document.indices {
            var changed = document
            changed[index] ^= 0x01
            guard case .failure = try verify(changed, signature: signature) else {
                return XCTFail("a change at byte \(index) was accepted")
            }
        }
        // A change that leaves the document's meaning alone can only be caught by the signature.
        XCTAssertEqual(try verify(document + Data("\n".utf8), signature: signature), .failure(.invalidSignature))
    }

    func testSignatureFromAnotherKeyIsRefused() throws {
        let document = try Fixture.data(Fixture.format2Root())
        XCTAssertEqual(try verify(document, signature: Fixture.sign(document, with: Fixture.otherKey)),
                       .failure(.invalidSignature))
    }

    func testMalformedSignaturesAreRefused() throws {
        let document = try Fixture.data(Fixture.format2Root())
        // A signature whose encoding uses both URL-safe characters, so the standard alphabet differs.
        var raw = Data()
        repeat {
            raw = try Fixture.newKey.signature(for: document)
        } while !(Fixture.base64url(raw).contains("-") && Fixture.base64url(raw).contains("_"))
        let good = Fixture.base64url(raw)
        XCTAssertEqual(good.utf8.count, 86)
        XCTAssertNoThrow(try verify(document, signature: Data(good.utf8)).get())

        // 64 bytes leave four unused bits in the last character, so "R" spells the same bytes as "Q".
        let spare: [Character: Character] = ["A": "B", "Q": "R", "g": "h", "w": "x"]
        let last = try XCTUnwrap(good.last)
        let malformed = [
            "padding": good + "==",
            "trailing newline": good + "\n",
            "leading space": " " + good,
            "63 bytes": Fixture.base64url(raw.dropLast()),
            "65 bytes": Fixture.base64url(raw + Data([0])),
            "standard alphabet": good.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/"),
            "spare bits set": try good.dropLast() + String(XCTUnwrap(spare[last])),
            "empty": ""
        ]
        for (name, text) in malformed {
            XCTAssertEqual(try verify(document, signature: Data(text.utf8)), .failure(.malformedSignature), name)
        }
        XCTAssertEqual(try verify(document, signature: raw), .failure(.malformedSignature), "raw bytes")
    }

    /// A document that is unsigned *and* invalid says so about its signature: nothing in an
    /// unverified document is read beyond the format and the key.
    func testBadSignatureReportsSignatureNotParserError() throws {
        var root = Fixture.format2Root()
        root["future"] = true
        root["name"] = 4
        root["sequence"] = "soon"
        root["previousKeys"] = "none"
        let document = try Fixture.data(root)

        XCTAssertEqual(try verify(document, signature: Fixture.sign(document, with: Fixture.otherKey)),
                       .failure(.invalidSignature))
        guard case .failure(let signedError) = try parse(root) else { return XCTFail("still invalid when signed") }
        XCTAssertNotEqual(signedError, .invalidSignature)
    }

    // MARK: Fetching the signature

    func testMissingOrRedirectedSignatureRefusesTheIndex() async throws {
        let document = try Fixture.data(Fixture.format2Root())
        let signature = try Fixture.sign(document)
        let elsewhere = try XCTUnwrap(URL(string: "https://elsewhere.example/index.json.sig"))

        for status in [404, 500, 301, 302, 308] {
            let fetcher = ScriptedRepositoryFetcher([
                Fixture.indexURL: Answer(body: document),
                // The right signature in the wrong answer is still not an answer.
                Fixture.signatureURL: Answer(status: status, body: signature,
                                             headers: ["Location": elsewhere.absoluteString]),
                elsewhere: Answer(body: signature)
            ])
            await assertFetchFails(.signatureUnavailable, from: fetcher)
            XCTAssertEqual(fetcher.requests, [Fixture.indexURL, Fixture.signatureURL], "HTTP \(status)")
        }
    }

    func testOversizedSignatureAndIndexBodiesAreRefused() async throws {
        let document = try Fixture.data(Fixture.format2Root())
        let signature = try Fixture.sign(document)
        await assertFetchFails(.malformedSignature, from: ScriptedRepositoryFetcher([
            Fixture.indexURL: Answer(body: document),
            Fixture.signatureURL: Answer(body: signature + Data(repeating: 0x41, count: 1_024))
        ]))

        let maximum = RepositoryFormatLimits.maximumIndexBytes
        let padded = document + Data(repeating: 0x20, count: maximum + 1 - document.count)
        let fetcher = ScriptedRepositoryFetcher([
            Fixture.indexURL: Answer(body: padded),
            Fixture.signatureURL: Answer(body: try Fixture.sign(padded))
        ])
        await assertFetchFails(.exceedsSizeLimit(path: "<document>", actualBytes: maximum + 1, maximumBytes: maximum),
                               from: fetcher)
        XCTAssertEqual(fetcher.requests, [Fixture.indexURL])
        XCTAssertEqual(try verify(padded),
                       .failure(.exceedsSizeLimit(path: "<document>", actualBytes: maximum + 1,
                                                  maximumBytes: maximum)))
    }

    func testSignatureURLKeepsQueryAndDropsFragment() throws {
        let cases = [
            "https://h.example/p/index.json": "https://h.example/p/index.json.sig",
            "https://h.example/a%20b/index.json?ref=main&t=a%2Bb#x":
                "https://h.example/a%20b/index.json.sig?ref=main&t=a%2Bb",
            "https://h.example:8443/a%2Fb": "https://h.example:8443/a%2Fb.sig"
        ]
        for (index, expected) in cases {
            let url = try XCTUnwrap(URL(string: index))
            XCTAssertEqual(RepositoryIndexVerifier.signatureURL(for: url)?.absoluteString, expected)
        }
    }

    func testSignatureURLRefusesDirectoryPath() async throws {
        let document = try Fixture.data(Fixture.format2Root())
        for address in ["https://h.example", "https://h.example/", "https://h.example/p/", "https://h.example/p/?a=b"] {
            let url = try XCTUnwrap(URL(string: address))
            XCTAssertNil(RepositoryIndexVerifier.signatureURL(for: url), address)

            let fetcher = ScriptedRepositoryFetcher([url: Answer(body: document)])
            do {
                _ = try await transport(fetcher).fetchIndex(at: url)
                XCTFail("\(address) cannot be signed")
            } catch {
                XCTAssertEqual(error as? RepositoryIndexError, .addressCannotBeSigned)
            }
            XCTAssertEqual(fetcher.requests, [url])
        }
    }

    /// The signature covers the body after HTTP content decoding. A real URLSession undoes the
    /// gzip layer, and the bytes it hands over must be the file's.
    func testGzipEncodedResponseVerifiesOverDecodedBytes() async throws {
        let document = oddlyWrittenDocument()
        let compressed = try GzipLoopbackServer.gzip(document)
        XCTAssertNotEqual(compressed, document)
        let server = try GzipLoopbackServer(body: compressed)
        let port = try await server.start()
        defer { server.stop() }

        let outcome = try await transport(IndexOverLoopbackFetcher(
            port: port, signature: Fixture.sign(document))).fetchIndex(at: Fixture.indexURL)

        guard case .index(let index) = outcome else { return XCTFail("expected an index, got \(outcome)") }
        XCTAssertEqual(index.signing?.sequence, 7)
    }

    // MARK: Keys

    /// For the identity point one fixed signature verifies any message, so no small-order
    /// encoding can be allowed to act as a maintainer's key.
    func testSmallOrderPublicKeysAreRefused() throws {
        let zeros = String(repeating: "00", count: 31)
        let ones = String(repeating: "ff", count: 30)
        let encodings = [
            "00" + zeros, "01" + zeros,
            "26e8958fc2b227b045c3f489f2ef98f0d5dfac05d3c63339b13802886d53fc05",
            "c7176a703d4dd84fba3c0b760d10670f2a2053fa2c39ccc64ec7fd7792ac037a",
            "ec" + ones + "7f", "ed" + ones + "7f", "ee" + ones + "7f"
        ]
        for hex in encodings {
            for signBit in [UInt8(0), 0x80] {
                var raw = try Self.bytes(hex)
                raw[31] |= signBit
                XCTAssertNil(RepositoryPublicKey(encoded: Fixture.base64url(raw)), "\(hex), sign bit \(signBit)")
            }
        }

        // The attack the refusal prevents: no private key exists, yet CryptoKit says yes.
        let identity = try Self.bytes("01" + zeros)
        let forged = identity + Data(count: 32)
        var root = Fixture.format2Root()
        root["publicKey"] = Fixture.base64url(identity)
        let document = try Fixture.data(root)
        XCTAssertTrue(try Curve25519.Signing.PublicKey(rawRepresentation: identity)
            .isValidSignature(forged, for: document))
        XCTAssertEqual(try verify(document, signature: Data(Fixture.base64url(forged).utf8)),
                       .failure(.invalidPublicKey(path: "publicKey")))
    }

    func testPublicKeysMustBeCanonicalUnpaddedBase64url() throws {
        let good = Fixture.encodedPublicKey(Fixture.newKey)
        XCTAssertEqual(RepositoryPublicKey(encoded: good)?.encoded, good)
        // 32 bytes leave two unused bits in the last character: "c" and "d" spell the same key.
        XCTAssertEqual(good.last, "c")
        for bad in [good + "=", good + "\n", String(good.dropLast()) + "d", good.replacingOccurrences(of: "_", with: "/"),
                    String(good.dropLast()), good + "A", ""] {
            XCTAssertNil(RepositoryPublicKey(encoded: bad), bad)
        }
    }

    // MARK: The rotation vector shared with the engines repository

    func testRotationPayloadMatchesSharedVector() throws {
        let vector = try Fixture.rotationVector()
        let old = try XCTUnwrap(RepositoryPublicKey(encoded: vector.oldPublicKey))
        let new = try XCTUnwrap(RepositoryPublicKey(encoded: vector.newPublicKey))
        XCTAssertEqual(Fixture.encodedPublicKey(Fixture.oldKey), vector.oldPublicKey)
        XCTAssertEqual(old.fingerprint, vector.oldFingerprint)
        XCTAssertEqual(new.fingerprint, vector.newFingerprint)
        XCTAssertEqual(new.shortFingerprint, "24f6ed6a…bec5de28")

        let statement = RepositoryRotationStatement(previousKey: old, replacement: new,
                                                    reason: "planned \"rotation\" \\ a/b\té 新\u{1}")
        XCTAssertEqual(statement.signedPayload, vector.payload)
        let signature = try XCTUnwrap(RepositorySignature(encoded: vector.signature))
        XCTAssertTrue(old.verifies(signature, over: statement.signedPayload))
        XCTAssertFalse(new.verifies(signature, over: statement.signedPayload))
    }

    func testRotationPayloadEscapesEveryControlCharacter() throws {
        let controls = String(String.UnicodeScalarView((0...0x1f).compactMap { Unicode.Scalar($0 as UInt32) }))
        let key = try XCTUnwrap(RepositoryPublicKey(encoded: Fixture.encodedPublicKey(Fixture.newKey)))
        let payload = RepositoryRotationStatement(previousKey: key, replacement: key,
                                                  reason: controls + "\u{7f}").signedPayload
        let expected = "\\u0000\\u0001\\u0002\\u0003\\u0004\\u0005\\u0006\\u0007\\b\\t\\n\\u000b\\f\\r\\u000e\\u000f"
            + "\\u0010\\u0011\\u0012\\u0013\\u0014\\u0015\\u0016\\u0017\\u0018\\u0019\\u001a\\u001b\\u001c\\u001d"
            + "\\u001e\\u001f\u{7f}"
        XCTAssertTrue(String(bytes: payload, encoding: .utf8)?.hasSuffix(",\"reason\":\"\(expected)\"}") == true)
    }

    // MARK: Format-2 root rules

    private func root(_ key: String, _ value: Any?) -> [String: Any] {
        var root = Fixture.format2Root()
        root[key] = value
        return root
    }

    func testEveryFormat2RootKeyRuleNamesItsPath() throws {
        XCTAssertNoThrow(try parse(Fixture.format2Root()).get())

        for key in ["format", "name", "publicKey", "sequence", "bundles"] {
            XCTAssertEqual(try parse(root(key, nil)), .failure(.missingKey(path: key)))
        }
        XCTAssertEqual(try parse(root("future", true)), .failure(.unknownKey(path: "", key: "future")))
        XCTAssertEqual(try parse(root("format", "2")), .failure(.wrongType(path: "format", expected: "integer")))
        XCTAssertEqual(try parse(root("format", 1)), .failure(.unsupportedFormat(path: "format", value: 1)))
        XCTAssertEqual(try parse(root("format", 3)), .failure(.unsupportedFormat(path: "format", value: 3)))
        XCTAssertEqual(try parse(root("name", " ")), .failure(.invalidRepositoryName(reason: .empty)))
        XCTAssertEqual(try parse(root("publicKey", 4)), .failure(.wrongType(path: "publicKey", expected: "string")))
        XCTAssertEqual(try parse(root("publicKey", "AAAA")), .failure(.invalidPublicKey(path: "publicKey")))
        XCTAssertEqual(try parse(root("sequence", "7")), .failure(.wrongType(path: "sequence", expected: "integer")))
        XCTAssertEqual(try parse(root("sequence", 0)), .failure(.invalidSequence(path: "sequence", value: 0)))
        XCTAssertEqual(try parse(root("sequence", 9_007_199_254_740_992)),
                       .failure(.invalidSequence(path: "sequence", value: 9_007_199_254_740_992)))
        XCTAssertEqual(try parse(root("sequence", 9_007_199_254_740_991)).get().signing?.sequence,
                       9_007_199_254_740_991)
        XCTAssertEqual(try parse(root("previousKeys", "none")),
                       .failure(.wrongType(path: "previousKeys", expected: "array")))
        XCTAssertEqual(try parse(root("bundles", "none")), .failure(.wrongType(path: "bundles", expected: "array")))
        XCTAssertEqual(try verify(Data("[]".utf8)), .failure(.notAnObject(path: "")))
    }

    func testValidRotationStatementsAreCarriedByTheIndex() throws {
        let entries = [try Fixture.rotationEntry(), try Fixture.rotationEntry(from: Fixture.otherKey)]
        let signing = try XCTUnwrap(try parse(root("previousKeys", entries)).get().signing)

        XCTAssertEqual(signing.rotations.map(\.previousKey.encoded),
                       [Fixture.encodedPublicKey(Fixture.oldKey), Fixture.encodedPublicKey(Fixture.otherKey)])
        XCTAssertEqual(Set(signing.rotations.map(\.replacement)), [signing.key])
        XCTAssertEqual(signing.rotations.first?.reason, "planned rotation")
        XCTAssertEqual(try parse(root("previousKeys", [Any]())).get().signing?.rotations, [])
    }

    /// One bad entry rejects the whole index, wherever it is in the list.
    private func assertRotationRefused(_ changes: [String: Any?], at path: String,
                                       file: StaticString = #filePath, line: UInt = #line) throws {
        var entry = try Fixture.rotationEntry(from: Fixture.otherKey)
        for (key, value) in changes { entry[key] = value }
        let result = try parse(root("previousKeys", [try Fixture.rotationEntry(), entry]))
        guard case .failure(.invalidRotation(let refused, _)) = result else {
            return XCTFail("expected a rotation refusal, got \(result)", file: file, line: line)
        }
        XCTAssertEqual(refused, path, file: file, line: line)
    }

    func testEveryRotationRuleNamesItsPath() throws {
        for key in ["publicKey", "replacement", "reason", "signature"] {
            var entry = try Fixture.rotationEntry()
            entry[key] = nil
            XCTAssertEqual(try parse(root("previousKeys", [entry])),
                           .failure(.missingKey(path: "previousKeys.0.\(key)")))
        }
        var unknown = try Fixture.rotationEntry()
        unknown["date"] = "today"
        XCTAssertEqual(try parse(root("previousKeys", [unknown])),
                       .failure(.unknownKey(path: "previousKeys.0", key: "date")))
        XCTAssertEqual(try parse(root("previousKeys", ["no"])),
                       .failure(.wrongType(path: "previousKeys.0", expected: "object")))
        var badKey = try Fixture.rotationEntry()
        badKey["publicKey"] = "AAAA"
        XCTAssertEqual(try parse(root("previousKeys", [badKey])),
                       .failure(.invalidPublicKey(path: "previousKeys.0.publicKey")))

        // Signed by the right key, but not a step to this index's key.
        let elsewhere = try Fixture.rotationEntry(from: Fixture.otherKey, to: Fixture.oldKey)
        try assertRotationRefused(elsewhere, at: "previousKeys.1.replacement")
        // The same old key twice is ambiguous, even when both statements are valid.
        try assertRotationRefused(try Fixture.rotationEntry(reason: "again"), at: "previousKeys.1.publicKey")

        for reason in ["", " padded", "padded\n", String(repeating: "é", count: 201)] {
            try assertRotationRefused(try Fixture.rotationEntry(from: Fixture.otherKey, reason: reason),
                                      at: "previousKeys.1.reason")
        }
        let longest = try Fixture.rotationEntry(reason: String(repeating: "é", count: 200))
        XCTAssertNoThrow(try parse(root("previousKeys", [longest])).get())

        try assertRotationRefused(["signature": "AAAA"], at: "previousKeys.1.signature")
        // Any other signature, or a statement edited after it was signed, proves nothing.
        try assertRotationRefused(["signature": try Fixture.rotationEntry()["signature"]],
                                  at: "previousKeys.1.signature")
        try assertRotationRefused(["reason": "edited"], at: "previousKeys.1.signature")

        // Eight entries are allowed and nine are not. Repeats are refused later, so nine
        // identical ones can only be refused for their number.
        let nine = Array(repeating: try Fixture.rotationEntry(), count: 9)
        guard case .failure(.invalidRotation("previousKeys", _)) = try parse(root("previousKeys", nine)) else {
            return XCTFail("nine statements must be refused")
        }
        let eight = Array(nine.dropLast())
        guard case .failure(.invalidRotation("previousKeys.1.publicKey", _)) = try parse(root("previousKeys", eight)) else {
            return XCTFail("eight statements pass the count check")
        }
    }

    func testSigningRefusalsHaveReadableSentences() {
        let errors: [RepositoryIndexError] = [
            .signatureUnavailable, .malformedSignature, .invalidSignature, .invalidPublicKey(path: "publicKey"),
            .invalidRotation(path: "previousKeys.0.reason", reason: "it is empty"),
            .invalidSequence(path: "sequence", value: 0), .addressCannotBeSigned
        ]
        XCTAssertEqual(Set(errors.map(\.message)).count, errors.count)
        // Pages caches the two files separately, so a mismatch right after a release fixes itself.
        XCTAssertTrue(RepositoryIndexError.invalidSignature.message.contains("try again"))
    }

    private static func bytes(_ hex: String) throws -> Data {
        let data = Data(stride(from: 0, to: hex.count, by: 2).compactMap { offset in
            let start = hex.index(hex.startIndex, offsetBy: offset)
            return UInt8(hex[start..<hex.index(start, offsetBy: 2)], radix: 16)
        })
        XCTAssertEqual(data.count, 32)
        return data
    }
}

// MARK: - A gzip-speaking loopback server

/// Serves the index through the production URLSession adapter from a loopback server, and the
/// signature directly. A loopback peer is never public, so the peer is replaced here; the peer
/// rule has its own tests in `ExtensionInstallerTests`.
private struct IndexOverLoopbackFetcher: URLSessionDataFetching {
    let port: UInt16
    let signature: Data

    func fetch(_ request: URLRequest) async throws -> URLSessionFetchResult {
        guard let url = request.url else { throw URLError(.badURL) }
        if url == RepositorySigningFixture.signatureURL {
            return try result(url: url, data: signature)
        }
        let real = URLSessionRepositoryTransport.makeFetcher(
            configuration: URLSessionRepositoryTransport.sessionConfiguration())
        var loopback = request
        loopback.url = URL(string: "http://127.0.0.1:\(port)/index.json")
        let fetched = try await real.fetch(loopback)
        guard (fetched.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Encoding") == "gzip" else {
            throw URLError(.badServerResponse)
        }
        return try result(url: url, data: fetched.data)
    }

    private func result(url: URL, data: Data) throws -> URLSessionFetchResult {
        guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil) else {
            throw URLError(.badServerResponse)
        }
        return URLSessionFetchResult(data: data, response: response,
                                     connectedPeerAddress: "93.184.216.34", resourceFetchType: .networkLoad)
    }
}

private final class GzipLoopbackServer: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "RepositoryIndexSignatureTests.loopback")
    private let response: Data

    init(body: Data) throws {
        listener = try NWListener(using: .tcp)
        response = Data(("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Encoding: gzip\r\n"
            + "Content-Length: \(body.count)\r\nConnection: close\r\n\r\n").utf8) + body
    }

    func start() async throws -> UInt16 {
        listener.newConnectionHandler = { [queue, response] connection in
            connection.start(queue: queue)
            connection.receive(minimumIncompleteLength: 1, maximumLength: 8_192) { _, _, _, _ in
                connection.send(content: response, completion: .contentProcessed { _ in connection.cancel() })
            }
        }
        return try await withCheckedThrowingContinuation { continuation in
            listener.stateUpdateHandler = { [weak listener] state in
                switch state {
                case .ready: continuation.resume(returning: listener?.port?.rawValue ?? 0)
                case .failed(let error): continuation.resume(throwing: error)
                default: break
                }
            }
            listener.start(queue: queue)
        }
    }

    func stop() { listener.cancel() }

    /// RFC 1952 around Foundation's raw DEFLATE stream.
    static func gzip(_ data: Data) throws -> Data {
        let deflated = try (data as NSData).compressed(using: .zlib) as Data
        var crc = UInt32.max
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 { crc = (crc >> 1) ^ (crc & 1 == 1 ? 0xEDB8_8320 : 0) }
        }
        let trailer = [~crc, UInt32(data.count)].flatMap { value in
            (0..<4).map { UInt8(truncatingIfNeeded: value >> (8 * UInt32($0))) }
        }
        return Data([0x1f, 0x8b, 8, 0, 0, 0, 0, 0, 0, 0xff]) + deflated + Data(trailer)
    }
}
