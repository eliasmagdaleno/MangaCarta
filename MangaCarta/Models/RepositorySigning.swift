//
//  RepositorySigning.swift
//  MangaCarta
//
//  The key, signature and rotation-statement values of a signed (format 2) repository.
//  The repository format 2 design owns the wire shapes. Nothing here decides whether a key
//  is trusted: these types only say whether a signature is well formed and correct.
//

import CryptoKit
import Foundation

/// An Ed25519 public key as a repository spells it.
struct RepositoryPublicKey: Hashable, Sendable {
    /// Canonical unpadded base64url, 43 characters.
    let encoded: String
    private let raw: Data

    /// Refuses any other spelling of the key, and the small-order keys no maintainer can hold.
    init?(encoded: String) {
        guard let raw = CanonicalBase64URL.decode(encoded, byteCount: 32),
              !Self.isSmallOrder(raw),
              (try? Curve25519.Signing.PublicKey(rawRepresentation: raw)) != nil else { return nil }
        self.encoded = encoded
        self.raw = raw
    }

    /// Lowercase hex SHA-256 of the 32 raw key bytes: what the reader compares.
    var fingerprint: String {
        SHA256.hash(data: raw).map { byte in
            let hex = String(byte, radix: 16)
            return byte < 16 ? "0" + hex : hex
        }.joined()
    }

    var shortFingerprint: String {
        let full = fingerprint
        return full.prefix(8) + "…" + full.suffix(8)
    }

    func verifies(_ signature: RepositorySignature, over message: Data) -> Bool {
        guard let key = try? Curve25519.Signing.PublicKey(rawRepresentation: raw) else { return false }
        return key.isValidSignature(signature.raw, for: message)
    }

    /// CryptoKit accepts points whose order divides 8. For those, one fixed signature can verify
    /// many messages — for the identity point, every message — so a repository naming one would
    /// look signed while proving nothing. These are all their encodings, sign bit cleared.
    private static func isSmallOrder(_ raw: Data) -> Bool {
        var bytes = [UInt8](raw)
        bytes[31] &= 0x7f
        return smallOrderEncodings.contains(bytes)
    }

    private static let smallOrderEncodings: Set<[UInt8]> = [
        [UInt8](repeating: 0, count: 32),
        [1] + [UInt8](repeating: 0, count: 31),
        [0x26, 0xe8, 0x95, 0x8f, 0xc2, 0xb2, 0x27, 0xb0, 0x45, 0xc3, 0xf4, 0x89, 0xf2, 0xef, 0x98, 0xf0,
         0xd5, 0xdf, 0xac, 0x05, 0xd3, 0xc6, 0x33, 0x39, 0xb1, 0x38, 0x02, 0x88, 0x6d, 0x53, 0xfc, 0x05],
        [0xc7, 0x17, 0x6a, 0x70, 0x3d, 0x4d, 0xd8, 0x4f, 0xba, 0x3c, 0x0b, 0x76, 0x0d, 0x10, 0x67, 0x0f,
         0x2a, 0x20, 0x53, 0xfa, 0x2c, 0x39, 0xcc, 0xc6, 0x4e, 0xc7, 0xfd, 0x77, 0x92, 0xac, 0x03, 0x7a],
        [0xec] + [UInt8](repeating: 0xff, count: 30) + [0x7f],
        [0xed] + [UInt8](repeating: 0xff, count: 30) + [0x7f],
        [0xee] + [UInt8](repeating: 0xff, count: 30) + [0x7f]
    ]
}

/// A detached Ed25519 signature: 64 bytes, spelled as exactly 86 base64url characters.
struct RepositorySignature: Equatable, Sendable {
    fileprivate let raw: Data

    /// A `.sig` file as served: the 86 characters and nothing else, not even a newline.
    init?(encoded: Data) {
        guard encoded.count == 86, let text = String(bytes: encoded, encoding: .utf8) else { return nil }
        self.init(encoded: text)
    }

    init?(encoded: String) {
        guard let raw = CanonicalBase64URL.decode(encoded, byteCount: 64) else { return nil }
        self.raw = raw
    }
}

/// One signed step from an old key to its replacement.
struct RepositoryRotationStatement: Equatable, Sendable {
    let previousKey: RepositoryPublicKey
    let replacement: RepositoryPublicKey
    let reason: String

    /// The exact bytes the old key signs: the design's canonical JSON, rebuilt from the three
    /// values. A statement signed over any other order, spacing or escaping does not verify.
    var signedPayload: Data {
        Data(("{\"publicKey\":" + Self.jsonString(previousKey.encoded)
            + ",\"replacement\":" + Self.jsonString(replacement.encoded)
            + ",\"reason\":" + Self.jsonString(reason) + "}").utf8)
    }

    /// RFC 8259 with one spelling per character: short escapes where they exist, lowercase
    /// `\u00xx` for other controls, and everything else as itself.
    private static func jsonString(_ text: String) -> String {
        var result = "\""
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x22: result += "\\\""
            case 0x5c: result += "\\\\"
            case 0x08: result += "\\b"
            case 0x09: result += "\\t"
            case 0x0a: result += "\\n"
            case 0x0c: result += "\\f"
            case 0x0d: result += "\\r"
            case 0..<0x20:
                let hex = String(scalar.value, radix: 16)
                result += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
            default: result.unicodeScalars.append(scalar)
            }
        }
        return result + "\""
    }
}

/// base64url without padding, accepting only the one spelling an encoder would produce.
private enum CanonicalBase64URL {
    static func decode(_ text: String, byteCount: Int) -> Data? {
        let standard = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let padding = String(repeating: "=", count: (4 - standard.utf8.count % 4) % 4)
        guard let data = Data(base64Encoded: standard + padding), data.count == byteCount else { return nil }
        // Foundation ignores unused trailing bits and knows only the standard alphabet, so
        // re-encoding is what proves the spelling.
        guard encode(data) == text else { return nil }
        return data
    }

    private static func encode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
