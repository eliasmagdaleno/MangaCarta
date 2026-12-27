import Foundation

/// Which pages stand side by side on a wide screen. Pure, in reading order; the view mirrors a
/// pair for right-to-left.
struct ReaderSpreads: Equatable {
    /// Every page once, in order, one or two at a time.
    let groups: [Range<Int>]

    /// - Parameters:
    ///   - firstAlone: the first page is a cover, so pairs are 2–3, 4–5, as in a printed book.
    ///   - wide: pages already drawn as a spread. Each stands alone, and pairing starts again after it.
    init(pageCount: Int, paired: Bool, firstAlone: Bool, wide: Set<Int> = []) {
        var groups: [Range<Int>] = []
        var page = 0
        while page < pageCount {
            let next = page + 1
            let pairs = paired && next < pageCount && !(page == 0 && firstAlone)
                && !wide.contains(page) && !wide.contains(next)
            groups.append(page..<(pairs ? page + 2 : next))
            page = groups[groups.count - 1].upperBound
        }
        self.groups = groups
    }

    /// The pages on screen together with `page`. A position off the pages (a chapter card) is itself.
    func group(of page: Int) -> Range<Int> {
        groups.first { $0.contains(page) } ?? page..<(page + 1)
    }

    var starts: [Int] { groups.map(\.lowerBound) }
}
