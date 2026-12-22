import Foundation

enum WidgetDeepLink: Equatable {
    case work(UUID)
    case updates(UUID)
    case library

    var url: URL {
        let path: String
        switch self {
        case .work(let id): path = "work/\(id.uuidString)"
        case .updates(let id): path = "updates/\(id.uuidString)"
        case .library: path = "library"
        }
        return URL(string: "mangareader://widget/\(path)")!
    }

    static func parse(_ url: URL) -> Self? {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme == "mangareader", parts.host == "widget",
              parts.user == nil, parts.password == nil, parts.port == nil,
              parts.query == nil, parts.fragment == nil else { return nil }
        let segments = parts.percentEncodedPath.split(separator: "/", omittingEmptySubsequences: false)
        if segments == ["", "library"] { return .library }
        guard segments.count == 3, segments[0].isEmpty,
              let id = UUID(uuidString: String(segments[2])) else { return nil }
        switch segments[1] {
        case "work": return .work(id)
        case "updates": return .updates(id)
        default: return nil
        }
    }
}
