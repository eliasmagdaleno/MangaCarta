//
//  SynopsisText.swift
//  Etoki
//
//  Sources send synopses as they store them, and MangaDex stores Markdown: about 40 of its 100
//  most-followed titles showed `**`, `---` or a bare link address. This turns that into text.
//

import Foundation

enum SynopsisText {
    /// Bold and italic stay. A link becomes its own words: it was written for a web page, and an
    /// address chosen by whoever edited the synopsis is not one the app should offer to open.
    static func readable(_ raw: String) -> AttributedString {
        let text = plainBlocks(raw)
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        guard var result = try? AttributedString(markdown: text, options: options) else { return AttributedString(text) }
        for run in result.runs where run.link != nil { result[run.range].link = nil }
        return result
    }

    /// Handles what works by line, which the inline parser leaves as typed.
    private static func plainBlocks(_ raw: String) -> String {
        var lines: [String] = []
        var isAfterRule = false
        for line in raw.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if isRule(trimmed) {
                isAfterRule = true
                lines.append("")
            } else if isAfterRule, holdsLink(trimmed) || isLabel(trimmed) {
                // Below the rule is a list of shops and official pages. Without their addresses
                // the names say nothing.
                continue
            } else if let item = trimmed.firstMatch(of: /^[-*+]\s+(.+)$/) {
                lines.append("• " + item.1)
            } else if let heading = trimmed.firstMatch(of: /^#{1,6}\s+(.+)$/) {
                lines.append(String(heading.1))
            } else {
                lines.append(line)
            }
        }
        return lines.joined(separator: "\n")
            .replacing(/\n{3,}/, with: "\n\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isRule(_ line: String) -> Bool { line.wholeMatch(of: /-{3,}|_{3,}|\*{3,}/) != nil }

    private static func holdsLink(_ line: String) -> Bool { line.contains(/\]\(\s*https?:/) }

    /// A line that only announces what follows, such as `**Links:**`.
    private static func isLabel(_ line: String) -> Bool {
        line.trimmingCharacters(in: CharacterSet(charactersIn: "*_ ")).hasSuffix(":")
    }
}
