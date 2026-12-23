import Foundation

/// The email draft behind "Report a problem". The reader sees it in their own mail app and
/// sends it themselves; Etoki sends nothing and stores nothing.
///
/// Only what is listed here goes in. Library titles, reading history, the analytics ID and
/// the repository's address are left out on purpose: a report about an adult Source must not
/// carry more than the reader chose to say.
struct ProblemReport: Equatable, Sendable {
    /// The address `docs/app-store/privacy-policy.md` publishes.
    static let address = "eliasrmagdaleno@gmail.com"

    struct Source: Equatable, Sendable {
        let name: String
        /// The declaration's own `localId`. The qualified id also carries this device's random
        /// repository UUID, which means nothing to the developer and would link reports.
        let id: String
        /// `nil` when the bundle is no longer on the device.
        let version: Int?
    }

    let source: Source?
    let appVersion: String

    var subject: String {
        guard let source else { return "Etoki problem report" }
        return "Etoki problem report: \(Self.singleLine(source.name))"
    }

    var body: String {
        var lines = ["What went wrong?", "", "", "Please do not include passwords or personal details.", ""]
        if let source {
            lines.append("Source: \(Self.singleLine(source.name))")
            lines.append("Source ID: \(Self.singleLine(source.id))")
            lines.append("Source version: \(source.version.map(String.init) ?? "not installed")")
        } else {
            lines.append("If this is about a Source, which one?")
        }
        lines.append("Etoki version: \(appVersion)")
        return lines.joined(separator: "\n")
    }

    /// Every reserved character is escaped, so a Source's name cannot add a recipient or
    /// another header to the draft. Line breaks are CRLF, as RFC 6068 requires.
    var mailURL: URL? {
        let encodedBody = Self.encoded(body.replacingOccurrences(of: "\n", with: "\r\n"))
        return URL(string: "mailto:\(Self.address)?subject=\(Self.encoded(subject))&body=\(encodedBody)")
    }

    private static let unreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    private static func encoded(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
    }

    /// A Source names itself, so a line break in its name must not forge a line of the report.
    private static func singleLine(_ text: String) -> String {
        text.components(separatedBy: CharacterSet.newlines.union(.controlCharacters))
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}
