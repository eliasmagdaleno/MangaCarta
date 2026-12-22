import Foundation

/// Pure selection: resolving the production App Group remains the caller's job.
enum WidgetDirectory {
    static func select(directory: URL, locations: (applicationSupport: URL, group: URL?, temporary: URL),
                       arguments: [String], unitTestHost: Bool,
                       injected: URL? = nil) -> URL? {
        if let injected { return injected }
        if directory != locations.applicationSupport { return directory.appendingPathComponent("Widgets") }
        if unitTestHost { return locations.temporary.appendingPathComponent("WidgetUnitTestHost") }
        if arguments.contains(where: { $0.hasPrefix("-uitest-") }) { return directory.appendingPathComponent("Widgets") }
        return locations.group
    }
}
