import SwiftUI
import UIKit

/// Draws the lock in a window of its own. An overlay in the app's own window would sit below any
/// sheet or full-screen cover, and leave a title page or an open chapter readable.
///
/// Each app window gets its own cover: an iPad can show several, and covering only one would leave
/// the Library readable in the others.
struct AppLockCover: ViewModifier {
    @ObservedObject var lock: AppLock
    let colorScheme: ColorScheme?
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            // The window appears a moment after the first frame, which must not show the Library.
            .overlay { if isCovered { Ink.background.ignoresSafeArea() } }
            .background(LockWindowAnchor(lock: lock, isCovered: isCovered, colorScheme: colorScheme))
            .onAppear { becameActive(scenePhase) }
            .onChange(of: scenePhase) { _, phase in becameActive(phase) }
    }

    /// This window as well as the app: with two open, the one put away is pictured in the app
    /// switcher while the other keeps the app active.
    private var isCovered: Bool { lock.isCovered || (lock.isEnabled && scenePhase != .active) }

    /// One active window makes the app active. The other phases come from the app as a whole.
    private func becameActive(_ phase: ScenePhase) {
        guard phase == .active else { return }
        lock.phaseChanged(.active)
        Task { await lock.askOnce() }
    }
}

/// Knows which scene it is in, which SwiftUI does not say, and keeps the cover window there.
private struct LockWindowAnchor: UIViewRepresentable {
    let lock: AppLock
    let isCovered: Bool
    let colorScheme: ColorScheme?

    func makeUIView(context: Context) -> Anchor { Anchor(lock: lock) }

    func updateUIView(_ view: Anchor, context: Context) {
        view.style = colorScheme.map { $0 == .dark ? .dark : .light } ?? .unspecified
        view.isCovered = isCovered
        view.update()
    }

    static func dismantleUIView(_ view: Anchor, coordinator: ()) {
        view.isCovered = false
        view.update()
    }

    final class Anchor: UIView {
        var isCovered = false
        var style = UIUserInterfaceStyle.unspecified
        private let lock: AppLock
        private var cover: UIWindow?

        init(lock: AppLock) {
            self.lock = lock
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("not used from a storyboard") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            update()
        }

        func update() {
            guard isCovered else {
                guard let cover else { return }
                cover.isHidden = true
                self.cover = nil
                window?.makeKey()
                return
            }
            guard cover == nil, let scene = window?.windowScene else { return }
            scene.windows.forEach { $0.endEditing(true) }
            let host = UIHostingController(rootView: AppLockView(lock: lock).tint(Ink.seal))
            host.view.accessibilityViewIsModal = true
            let window = UIWindow(windowScene: scene)
            window.windowLevel = .alert + 1
            window.rootViewController = host
            window.overrideUserInterfaceStyle = style
            // Key, so a hardware keyboard cannot turn pages or type behind the lock.
            window.makeKeyAndVisible()
            cover = window
        }
    }
}

private struct AppLockView: View {
    @ObservedObject var lock: AppLock

    var body: some View {
        ZStack {
            Ink.background.ignoresSafeArea()
            if lock.isLocked {
                VStack(spacing: 20) {
                    Image(systemName: "lock.fill")
                        .font(.largeTitle)
                        .foregroundStyle(Ink.secondary)
                        .accessibilityHidden(true)
                    Text("Etoki is locked")
                        .font(.system(.title2, design: .serif).weight(.bold))
                        .foregroundStyle(Ink.primary)
                    Button("Unlock") { Task { await lock.unlock() } }
                        .buttonStyle(.borderedProminent)
                        .tint(Ink.sealFill)
                        .controlSize(.large)
                        .accessibilityIdentifier("appLock.unlock")
                }
                .padding(Gutter.page)
            }
        }
    }
}
