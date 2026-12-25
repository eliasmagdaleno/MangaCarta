import SwiftUI

/// Which way up the reader stays on iPhone, for every title.
enum ReaderRotation: String, CaseIterable, Identifiable {
    case automatic, upright, sideways

    var id: String { rawValue }

    var label: String {
        switch self {
        case .automatic: return "Turn with the phone"
        case .upright: return "Upright"
        case .sideways: return "Sideways"
        }
    }

    var symbol: String {
        switch self {
        case .automatic: return "rotate.right"
        case .upright: return "iphone"
        case .sideways: return "iphone.landscape"
        }
    }

    var mask: UIInterfaceOrientationMask {
        switch self {
        case .automatic: return .allButUpsideDown
        case .upright: return .portrait
        case .sideways: return .landscape
        }
    }

    /// iPad windows can be any shape and iPadOS does not honour a lock, so it is not offered there.
    @MainActor static var isOffered: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    /// How to turn the screen back once the lock is gone. `nil` leaves it as it is: a phone really
    /// held sideways, or a lock that never turned anything.
    static func returning(from held: ReaderRotation, device: UIDeviceOrientation) -> UIInterfaceOrientationMask? {
        held == .sideways && !device.isLandscape ? .portrait : nil
    }
}

/// UIKit asks the app delegate which ways up are allowed, and SwiftUI has no other place to say so.
@MainActor
final class ReaderRotationLock: NSObject, UIApplicationDelegate {
    private static var held = ReaderRotation.automatic

    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        ReaderRotation.isOffered ? Self.held.mask : .all
    }

    /// `.automatic` lets go, which the reader does when it closes.
    static func hold(_ rotation: ReaderRotation) {
        guard ReaderRotation.isOffered, rotation != held else { return }
        let target = rotation == .automatic
            ? ReaderRotation.returning(from: held, device: UIDevice.current.orientation) : rotation.mask
        held = rotation
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows {
                var controller = window.rootViewController
                while let current = controller {
                    current.setNeedsUpdateOfSupportedInterfaceOrientations()
                    controller = current.presentedViewController
                }
            }
            if let target { scene.requestGeometryUpdate(.iOS(interfaceOrientations: target)) }
        }
    }
}
