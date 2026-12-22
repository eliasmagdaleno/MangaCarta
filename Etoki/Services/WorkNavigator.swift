import Foundation

/// The navigation sink a new-chapter notification routes into. The composition hands `open`
/// to the notifier as its `openWork`; the Library tab observes `requestedWork` and pushes
/// Updates focused on the Work (Updates spec, owner decision 2). It never opens a chapter
/// (ADR-0021).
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
