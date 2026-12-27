import Foundation

/// How the reader lays out a chapter. A Work's own mode beats the default (ADR-0026).
enum ReadingMode: String, CaseIterable, Identifiable {
    case leftToRight, rightToLeft, vertical

    var id: String { rawValue }

    var label: String {
        switch self {
        case .leftToRight: return "Left to Right"
        case .rightToLeft: return "Right to Left"
        case .vertical:    return "Webtoon (Vertical)"
        }
    }

    var symbol: String {
        switch self {
        case .leftToRight: return "arrow.right"
        case .rightToLeft: return "arrow.left"
        case .vertical:    return "arrow.down"
        }
    }

    var isPaged: Bool { self != .vertical }
}

extension ReadingMode {
    /// Vertical when a Source tags the title as one long strip, else nil: no tag says which way
    /// pages turn. "Manhwa" and "Web Comic" are left out because many of those have pages.
    static func hinted(byTags names: [String]) -> ReadingMode? {
        let strip: Set<String> = ["long strip", "webtoon", "webtoons"]
        let isStrip = names.contains { strip.contains($0.trimmingCharacters(in: .whitespaces).lowercased()) }
        return isStrip ? .vertical : nil
    }
}
