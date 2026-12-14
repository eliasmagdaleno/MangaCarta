//
//  RepositoryIndexVerifier.swift
//  MangaCarta
//
//  The signature check in front of the format-2 parser. Verification is a type: only this
//  file can create a `VerifiedRepositoryDocument`, and
//  `RepositoryIndexValidator.validate(verified:)` takes nothing else, so a format-2 index
//  cannot be parsed without passing here. Pure: the transport owns fetching, and whether the
//  key is *trusted* is a later decision, made by the installer.
//

import Foundation

/// Evidence that a signature check passed. Only this file can create one.
struct RepositoryIndexSigning: Equatable, Sendable {
    /// The key that signed the index. Named by the index itself, so not yet a trusted one.
    let key: RepositoryPublicKey
    /// Every statement is valid and leads directly to `key`.
    let rotations: [RepositoryRotationStatement]
    /// Raised by the maintainer for each published index, so an older one can be told apart.
    let sequence: Int

    fileprivate init(key: RepositoryPublicKey, rotations: [RepositoryRotationStatement], sequence: Int) {
        self.key = key
        self.rotations = rotations
        self.sequence = sequence
    }
}

/// A format-2 document whose exact bytes were signed by the key it names.
struct VerifiedRepositoryDocument: Equatable, Sendable {
    let json: JSONValue
    let signing: RepositoryIndexSigning

    fileprivate init(json: JSONValue, signing: RepositoryIndexSigning) {
        self.json = json
        self.signing = signing
    }
}

enum RepositoryIndexVerifier {

    private static let signedFormat = 2
    private static let maximumRotations = 8
    private static let maximumReasonScalars = 200
    private static let rotationKeys: Set<String> = ["publicKey", "replacement", "reason", "signature"]

    /// Reads only `format`, to choose between the unsigned and the signed path.
    static func declaredFormat(of data: Data) -> Result<Int, RepositoryIndexError> {
        catching { try format(of: decodedRoot(data).root) }
    }

    /// `.sig` is appended to the path: a query stays as it is and a fragment is dropped. `nil`
    /// when the address names no file.
    static func signatureURL(for indexURL: URL) -> URL? {
        guard var components = URLComponents(url: indexURL, resolvingAgainstBaseURL: true),
              !components.percentEncodedPath.isEmpty,
              !components.percentEncodedPath.hasSuffix("/") else { return nil }
        components.percentEncodedPath += ".sig"
        components.fragment = nil
        return components.url
    }

    /// `document` must be the body exactly as received. The key is inside the document it
    /// verifies, so the bytes are decoded first, but only `format` and `publicKey` are read
    /// before the signature passes.
    static func verify(document: Data,
                       signature: Data) -> Result<VerifiedRepositoryDocument, RepositoryIndexError> {
        catching {
            let (json, root) = try decodedRoot(document)
            let format = try format(of: root)
            guard format == signedFormat else {
                throw RepositoryIndexError.unsupportedFormat(path: "format", value: format)
            }
            let key = try publicKey(root, key: "publicKey", at: "")
            guard let signature = RepositorySignature(encoded: signature) else {
                throw RepositoryIndexError.malformedSignature
            }
            guard key.verifies(signature, over: document) else { throw RepositoryIndexError.invalidSignature }

            let sequence = try RepositoryIndexValidator.positiveInteger(root, key: "sequence", at: "", kind: .sequence)
            let signing = RepositoryIndexSigning(key: key,
                                                 rotations: try rotations(root, replacing: key),
                                                 sequence: sequence)
            return VerifiedRepositoryDocument(json: json, signing: signing)
        }
    }

    // MARK: Rotation statements

    private static func rotations(_ root: [String: JSONValue],
                                  replacing indexKey: RepositoryPublicKey) throws -> [RepositoryRotationStatement] {
        guard root["previousKeys"] != nil else { return [] }
        let values = try RepositoryIndexValidator.array(root, key: "previousKeys", at: "")
        guard values.count <= maximumRotations else {
            throw RepositoryIndexError.invalidRotation(
                path: "previousKeys", reason: "at most \(maximumRotations) statements are allowed")
        }
        var seen: Set<RepositoryPublicKey> = []
        return try values.enumerated().map { index, value in
            let path = "previousKeys.\(index)"
            let statement = try rotation(value, at: path, replacing: indexKey)
            guard seen.insert(statement.previousKey).inserted else {
                throw RepositoryIndexError.invalidRotation(path: "\(path).publicKey",
                                                           reason: "this key already has a statement")
            }
            return statement
        }
    }

    private static func rotation(_ value: JSONValue, at path: String,
                                 replacing indexKey: RepositoryPublicKey) throws -> RepositoryRotationStatement {
        guard let entry = value.objectValue else {
            throw RepositoryIndexError.wrongType(path: path, expected: "object")
        }
        try RepositoryIndexValidator.rejectUnknownKeys(in: entry, allowed: rotationKeys, at: path)
        let previousKey = try publicKey(entry, key: "publicKey", at: path)
        let replacement = try publicKey(entry, key: "replacement", at: path)
        guard replacement == indexKey else {
            throw RepositoryIndexError.invalidRotation(path: "\(path).replacement",
                                                       reason: "it must be the key that signed this index")
        }
        let reason = try RepositoryIndexValidator.string(entry, key: "reason", at: path)
        guard !reason.isEmpty, reason == reason.trimmingCharacters(in: .whitespacesAndNewlines),
              reason.unicodeScalars.count <= maximumReasonScalars else {
            throw RepositoryIndexError.invalidRotation(
                path: "\(path).reason",
                reason: "it must be trimmed text of 1 to \(maximumReasonScalars) Unicode scalar values")
        }
        let statement = RepositoryRotationStatement(previousKey: previousKey, replacement: replacement, reason: reason)
        let encoded = try RepositoryIndexValidator.string(entry, key: "signature", at: path)
        guard let signature = RepositorySignature(encoded: encoded),
              previousKey.verifies(signature, over: statement.signedPayload) else {
            throw RepositoryIndexError.invalidRotation(path: "\(path).signature",
                                                       reason: "it is not the old key's signature of this statement")
        }
        return statement
    }

    // MARK: Reading

    private static func decodedRoot(_ data: Data) throws -> (json: JSONValue, root: [String: JSONValue]) {
        let json = try RepositoryIndexValidator.decode(data)
        guard let root = json.objectValue else { throw RepositoryIndexError.notAnObject(path: "") }
        return (json, root)
    }

    private static func format(of root: [String: JSONValue]) throws -> Int {
        try RepositoryIndexValidator.positiveInteger(root, key: "format", at: "", kind: .format)
    }

    private static func publicKey(_ dictionary: [String: JSONValue], key: String,
                                  at parent: String) throws -> RepositoryPublicKey {
        let encoded = try RepositoryIndexValidator.string(dictionary, key: key, at: parent)
        guard let publicKey = RepositoryPublicKey(encoded: encoded) else {
            throw RepositoryIndexError.invalidPublicKey(path: RepositoryIndexValidator.path(parent, key))
        }
        return publicKey
    }

    private static func catching<Value>(_ body: () throws -> Value) -> Result<Value, RepositoryIndexError> {
        do {
            return .success(try body())
        } catch let error as RepositoryIndexError {
            return .failure(error)
        } catch {
            return .failure(.malformedJSON(error.localizedDescription))
        }
    }
}
