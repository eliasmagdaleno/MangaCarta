import Foundation
import Testing
@testable import Etoki

/// The shapes are from MangaDex, with made-up words.
struct SynopsisTextTests {
    private func plain(_ raw: String) -> String { String(SynopsisText.readable(raw).characters) }

    @Test(arguments: [
        ("A quiet town.", "A quiet town."),
        ("One.\n\nTwo.", "One.\n\nTwo."),
        ("From [*The Book*](https://example.com/a) by her.", "From The Book by her."),
        ("End.\n\n---\n**Links:**\n\n- Official [<Shop>](https://example.com/a-(b)_1) | [Two](https://example.com)", "End."),
        ("End.\n___\n**Alt Official Raw:** [Site](http://example.com/1)", "End."),
        ("End.\r\n\r\n---\r\n**Links:**\r\n- [Shop](https://example.com)", "End."),
        ("End.\n\n---\nWon the 2023 prize.\n\n**Links:**\n- [Shop](https://example.com)", "End.\n\nWon the 2023 prize."),
        ("Contains:\n- Tea\n* Cake", "Contains:\n• Tea\n• Cake"),
        ("# Story\nIt begins.", "Story\nIt begins."),
        ("***Winner of a prize.***", "Winner of a prize."),
        // Not formatting, so left as typed.
        ("Rated 5 * out of 5 * by all", "Rated 5 * out of 5 * by all"),
        ("[Written by a fan]", "[Written by a fan]"),
        ("snake_case_name", "snake_case_name"),
        ("-Prelude-", "-Prelude-"),
        ("", "")
    ])
    func readsAsText(raw: String, expected: String) {
        #expect(plain(raw) == expected)
    }

    @Test func emphasisStaysAndLinksGo() throws {
        let text = SynopsisText.readable("It is **bold**, says [him](https://example.com) and https://example.com/bare")
        #expect(text.runs.allSatisfy { $0.link == nil })
        let bold = try #require(text.runs.first { $0.inlinePresentationIntent == .stronglyEmphasized })
        #expect(String(text[bold.range].characters) == "bold")
    }

    /// A synopsis is text from outside: a long or odd one must come back, and quickly.
    @Test func hostileTextIsHarmless() {
        let odd = String(repeating: "[", count: 5_000) + String(repeating: "*a_", count: 5_000) + "\u{0}\u{202E}"
        let clock = ContinuousClock()
        #expect(clock.measure { _ = SynopsisText.readable(odd) } < .seconds(2))
    }
}
