import Foundation

/// One pending Library-stack destination. Notifications keep the focused Updates route;
/// widget requests also carry the detail destination and their distinct origin.
@MainActor
final class WorkNavigator: ObservableObject {
    enum Destination: Hashable { case detail, updates }
    enum Origin: Hashable { case notification, widget }
    struct Request: Hashable {
        let work: WorkID
        let destination: Destination
        let origin: Origin
    }
    @Published var request: Request?
    /// Notification compatibility for existing consumers and composition tests.
    var requestedWork: WorkID? {
        get { request?.work }
        set {
            request = newValue.map { Request(work: $0, destination: .updates, origin: .notification) }
        }
    }

    func open(_ workId: WorkID) {
        request = Request(work: workId, destination: .updates, origin: .notification)
    }
}
