import Testing
@testable import Etoki

struct OtherNamesTests {
    @Test func latinNamesComeFirstAndTheOrderIsOtherwiseKept() {
        #expect(OtherNames.list(["나 혼자만 레벨업", "Solo Leveling", "俺だけレベルアップな件", "Tôi thăng cấp một mình"],
                                title: "Na Honjaman Level-Up")
                == ["Solo Leveling", "Tôi thăng cấp một mình", "나 혼자만 레벨업", "俺だけレベルアップな件"])
    }

    @Test func repeatsAndTheShownTitleAreLeftOut() {
        #expect(OtherNames.list(["ONE PIECE", "One-Piece", "Wan Pisu", " wan pisu ", "", "★", "★"], title: "One Piece")
                == ["Wan Pisu", "★"])
    }

    @Test func noNamesGiveNone() {
        #expect(OtherNames.list(nil, title: "A").isEmpty)
        #expect(OtherNames.list([], title: "A").isEmpty)
    }
}
