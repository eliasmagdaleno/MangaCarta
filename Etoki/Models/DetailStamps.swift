//
//  DetailStamps.swift
//  Etoki
//

/// The short facts under a title's Source. A status nobody gave is left out: "Unknown" tells the
/// reader nothing.
enum DetailStamps {
    static func texts(year: Int?, status: String, rating: String?) -> [String] {
        let known = status.lowercased() == "unknown" ? "" : status
        return [year.map { String($0) } ?? "", known.capitalized, (rating ?? "").capitalized].filter { !$0.isEmpty }
    }
}
