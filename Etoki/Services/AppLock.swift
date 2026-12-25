import Combine
import LocalAuthentication
import SwiftUI

/// Asks for Face ID, Touch ID or the device passcode before showing the app.
///
/// Two states, on purpose. *Locked* starts at launch and when the app goes to the background, and
/// ends only with authentication. *Covered* also includes any moment the app is not active, so the
/// app switcher never pictures the Library. Going inactive must not lock: the Face ID prompt itself
/// makes the app inactive, and locking then would ask forever.
@MainActor
final class AppLock: ObservableObject {
    enum Outcome { case unlocked, refused, unavailable }

    static let enabledKey = "privacy.appLock"

    @Published private(set) var isEnabled: Bool
    @Published private(set) var isLocked: Bool
    @Published private(set) var isCovered: Bool

    private let defaults: UserDefaults
    private let authenticate: (String) async -> Outcome
    private var isAsking = false
    private var hasAsked = false
    private var phase = ScenePhase.active

    init(defaults: UserDefaults = .standard,
         authenticate: @escaping (String) async -> Outcome = AppLock.askDevice) {
        self.defaults = defaults
        self.authenticate = authenticate
        let enabled = defaults.bool(forKey: Self.enabledKey)
        isEnabled = enabled
        isLocked = enabled
        isCovered = enabled
    }

    /// The whole app's phase, not one window's: an iPad can show two, and closing one of them must
    /// not leave the other covered.
    func phaseChanged(_ phase: ScenePhase) {
        self.phase = phase
        if isEnabled, phase == .background {
            isLocked = true
            hasAsked = false
        }
        updateCover()
    }

    /// Asks by itself, once each time the app is locked and in front. Refusing makes the app active
    /// again, so asking on every activation would never stop; after that there is the button.
    func askOnce() async {
        guard isLocked, phase == .active, !hasAsked else { return }
        hasAsked = true
        await unlock()
    }

    func unlock() async {
        guard isLocked, !isAsking else { return }
        isAsking = true
        defer { isAsking = false }
        switch await authenticate("Unlock Etoki") {
        // Without a passcode the device can no longer ask, and staying locked would lose the
        // Library for good. Removing a passcode needs the passcode.
        case .unlocked, .unavailable: isLocked = false
        case .refused: break
        }
        updateCover()
    }

    /// Turning it on or off both ask first: on proves the reader can get back in, and off is the
    /// step someone else holding the phone would take. Returns whether this device can lock.
    func setEnabled(_ enabled: Bool) async -> Bool {
        guard enabled != isEnabled, !isAsking else { return true }
        isAsking = true
        defer { isAsking = false }
        let outcome = await authenticate(enabled ? "Turn on the lock" : "Turn off the lock")
        guard outcome == .unlocked || (outcome == .unavailable && !enabled) else {
            // The switch already moved under the finger; this puts it back.
            objectWillChange.send()
            return outcome != .unavailable
        }
        isEnabled = enabled
        defaults.set(enabled, forKey: Self.enabledKey)
        if !enabled { isLocked = false }
        updateCover()
        return true
    }

    private func updateCover() {
        let covered = isEnabled && (isLocked || phase != .active)
        if covered != isCovered { isCovered = covered }
    }

    private static func askDevice(reason: String) async -> Outcome {
        let context = LAContext()
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) ? .unlocked : .refused
        } catch {
            return (error as? LAError)?.code == .passcodeNotSet ? .unavailable : .refused
        }
    }
}
