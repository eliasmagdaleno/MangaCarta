import Foundation

/// `etoki://add-repository?url=<https address>`: a web page's way to fill in "Add a repository".
/// It only fills in the address; the reader still taps to add it (ADR-0003 Amendment 21).
enum RepositoryLink {
    static func isRepositoryLink(_ url: URL) -> Bool { url.scheme?.lowercased() == "etoki" }

    /// `nil` for anything but one plain HTTPS address.
    static func address(from url: URL) -> URL? {
        guard let link = URLComponents(url: url, resolvingAgainstBaseURL: false),
              link.scheme?.lowercased() == "etoki",
              link.host == "add-repository", link.path.isEmpty,
              link.user == nil, link.password == nil, link.port == nil, link.fragment == nil,
              let items = link.queryItems, items.count == 1, items[0].name == "url",
              let value = items[0].value,
              let address = URLComponents(string: value),
              address.scheme?.lowercased() == "https", let host = address.host, !host.isEmpty,
              address.user == nil, address.password == nil, address.fragment == nil else { return nil }
        return address.url
    }
}
