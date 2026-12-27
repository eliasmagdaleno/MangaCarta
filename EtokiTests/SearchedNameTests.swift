import Foundation
import Testing
@testable import Etoki

struct SearchedNameTests {
    private func manga(_ title: String, _ others: [String]?) -> Manga {
        Manga(id: "1", sourceId: "s", title: title, description: "", status: "", year: nil,
              coverURL: nil, malId: nil, altTitles: others)
    }

    @Test(arguments: [
        ("solo leveling", "Na Honjaman Level-Up", ["Solo Leveling: Ragnarok", "Solo Leveling", "I Level Up Alone"], "Solo Leveling"),
        // Typed only in part, and with the curly apostrophe an iPhone keyboard gives.
        ("omniscient reader’s", "Jeonjijeok Dokja Sijeom", ["Omniscient Reader's Viewpoint"], "Omniscient Reader's Viewpoint"),
        ("葬送", "Sousou no Frieren", ["葬送のフリーレン"], "葬送のフリーレン"),
        // The name shown already answers the search.
        ("frieren", "Sousou no Frieren", ["Frieren: Beyond Journey's End"], nil),
        ("spy x family", "SPY×FAMILY", ["Spy x Family"], nil),
        // Found some other way, so there is no name to give.
        ("your lie in april", "Kono Gomi o Nanto Yobu", ["What Do You Call This Trash"], nil),
        ("", "Na Honjaman Level-Up", ["Solo Leveling"], nil),
        ("!", "Na Honjaman Level-Up", ["Solo Leveling"], nil)
    ] as [(String, String, [String], String?)])
    func givesTheNameThatMatched(query: String, title: String, others: [String], expected: String?) {
        #expect(SearchedName(query).alternate(for: manga(title, others)) == expected)
    }

    @Test func aSourceWithoutOtherNamesGivesNone() {
        #expect(SearchedName("solo").alternate(for: manga("Na Honjaman", nil)) == nil)
    }

    /// It runs while the results are drawn: twenty titles with forty names each.
    @Test func isQuickEnoughToRunWhileDrawing() {
        let titles = (0..<20).map { index in manga("Title \(index)", (0..<40).map { "Another longer name \($0) for it" }) }
        let name = SearchedName("another longer name 39")
        let time = ContinuousClock().measure { for title in titles { _ = name.alternate(for: title) } }
        print("SEARCHEDNAME", time)
        #expect(time < .seconds(1))
    }
}
