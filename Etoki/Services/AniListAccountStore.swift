import Foundation

/// The reader's AniList account on this device, and what the progress queue asks of it.
@MainActor
final class AniListAccountStore: ObservableObject {
    enum State: Equatable {
        case signedOut
        case signingIn
        case signedIn(MALUserIdentity)
        /// The year is over, or AniList refused the token. The queue is kept.
        case signInAgain(MALUserIdentity)
    }

    private enum Key {
        static let syncs = "anilist.sync-enabled"
        static let adds = "anilist.adds-titles"
    }

    @Published private(set) var state: State = .signedOut
    @Published private(set) var summary = MALSyncSummary.empty
    @Published private(set) var message: String?
    @Published var syncsProgress: Bool {
        didSet {
            defaults.set(syncsProgress, forKey: Key.syncs)
            if syncsProgress { retryDelivery() }
        }
    }
    @Published var addsTitles: Bool { didSet { defaults.set(addsTitles, forKey: Key.adds) } }

    /// False when the build has no client ID; Settings then does not offer AniList at all.
    var isAvailable: Bool { !clientID.isEmpty }

    private let clientID: String
    private let presenter: any MALAuthPresenting
    private let credentials: AniListCredentialStore
    private let defaults: UserDefaults
    private let outbox: any MALProgressOutboxProtocol
    private let fetchUser: (String) async throws -> MALUserIdentity
    private let now: () -> Date
    private let retryDelivery: () -> Void
    private var credential: AniListCredential?
    private var skipped = 0

    init(clientID: String, presenter: any MALAuthPresenting, credentials: AniListCredentialStore,
         defaults: UserDefaults, outbox: any MALProgressOutboxProtocol,
         fetchUser: @escaping (String) async throws -> MALUserIdentity,
         now: @escaping () -> Date = Date.init, retryDelivery: @escaping () -> Void) {
        self.clientID = clientID
        self.presenter = presenter
        self.credentials = credentials
        self.defaults = defaults
        self.outbox = outbox
        self.fetchUser = fetchUser
        self.now = now
        self.retryDelivery = retryDelivery
        syncsProgress = defaults.object(forKey: Key.syncs) as? Bool ?? true
        addsTitles = defaults.object(forKey: Key.adds) as? Bool ?? true
    }

    var token: String? {
        guard case .signedIn = state, let credential, credential.expiresAt > now() else { return nil }
        return credential.token
    }

    func restore() {
        guard isAvailable, state == .signedOut, let stored = credentials.load() else { return }
        credential = stored
        state = stored.expiresAt > now() ? .signedIn(stored.user) : .signInAgain(stored.user)
        refreshSummary()
    }

    func signIn() async {
        guard state != .signingIn, let url = AniListSignIn.authorizationURL(clientID: clientID) else { return }
        let previous = state
        state = .signingIn
        message = nil
        do {
            let callback = try await presenter.authenticate(url: url, callbackScheme: AniListSignIn.callbackScheme)
            let answer = try AniListSignIn.token(from: callback, now: now())
            let new = AniListCredential(token: answer.token, expiresAt: answer.expiresAt,
                                        user: try await fetchUser(answer.token))
            try credentials.save(new)
            credential = new
            skipped = 0
            state = .signedIn(new.user)
            refreshSummary()
            retryDelivery()
        } catch {
            state = previous
            message = Self.message(for: error)
        }
    }

    func signOut() {
        do {
            try credentials.delete()
        } catch {
            message = "Your AniList sign-in could not be removed from this device. Please try again."
            return
        }
        // What is still queued stays under this account's id, so it can only ever go to this account.
        credential = nil
        message = nil
        state = .signedOut
        summary = .empty
    }

    func retryNow() {
        retryDelivery()
        refreshSummary()
    }

    func refreshSummary() {
        guard let userID = credential?.user.id else { summary = .empty; return }
        let queue = outbox.summary(userID: userID)
        summary = MALSyncSummary(pending: queue.pending, failed: queue.blocked,
                                 waiting: queue.deferred, skipped: skipped)
    }

    private static func message(for error: Error) -> String? {
        switch error {
        // Closing the sheet or saying no is an answer, not a problem.
        case MALAuthPresentationError.cancelled, AniListSignIn.Failure.declined: return nil
        case is MALCredentialStoreError: return "Your AniList sign-in could not be saved on this device. Please try again."
        default: return "Couldn't sign in to AniList. Check your connection and try again."
        }
    }
}

extension AniListAccountStore: MALSyncAccount {
    var syncUserID: Int? {
        guard syncsProgress, case .signedIn(let user) = state else { return nil }
        return user.id
    }
    var syncEnabled: Bool { syncUserID != nil }
    var automaticallyAddsTitles: Bool { addsTitles }

    func reauthorizationRequired() {
        guard case .signedIn(let user) = state else { return }
        state = .signInAgain(user)
    }

    func syncActivityChanged(skipped: Int) {
        self.skipped = skipped
        refreshSummary()
    }
}
