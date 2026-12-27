import Foundation

enum OtherNames {
    /// What else a title is called, each spelling once and without the one shown. Names in the
    /// Latin alphabet come first: the app is in English, and a Source may send forty names.
    static func list(_ names: [String]?, title: String) -> [String] {
        var seen: Set<String> = [key(title)]
        let unique = (names ?? [])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert(key($0)).inserted }
        return unique.filter(isLatin) + unique.filter { !isLatin($0) }
    }

    /// Case and punctuation do not make another name. A name of only symbols is compared as it is.
    private static func key(_ name: String) -> String {
        let normalized = MALTitleMatcher.normalize(name)
        return normalized.isEmpty ? name : normalized
    }

    private static func isLatin(_ name: String) -> Bool {
        // Up to Latin Extended-B, plus the additional block Vietnamese uses.
        name.unicodeScalars.allSatisfy { scalar in
            !scalar.properties.isAlphabetic || scalar.value < 0x250 || (0x1E00...0x1EFF).contains(scalar.value)
        }
    }
}
