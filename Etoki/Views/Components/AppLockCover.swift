import SwiftUI
import UIKit

/// Draws the lock in a window of its own. An overlay in the app's own window would sit below any
/// sheet or full-screen cover, and leave a title page or an open chapter readable.
struct AppLockCover: ViewModifier {
    @ObservedObject var lock: AppLock
    let colorScheme: ColorScheme?
    @State private var window: UIWindow?
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            // The window appears a moment after the first frame, which must not show the Library.
            .overlay { if lock.isCovered { Ink.background.ignoresSafeArea() } }
            .onAppear { changed(to: scenePhase) }
            .onChange(of: lock.isCovered) { _, isCovered in update(isCovered) }
            .onChange(of: scenePhase) { _, phase in changed(to: phase) }
    }

    private func changed(to phase: ScenePhase) {
        lock.phaseChanged(phase)
        // A scene is not always connected yet at `onAppear`, so each phase tries again.
        update(lock.isCovered)
        Task { await lock.askOnce() }
    }

    private func update(_ isCovered: Bool) {
        guard isCovered else {
            window?.isHidden = true
            window = nil
            return
        }
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        scene.windows.forEach { $0.endEditing(true) }
        let host = UIHostingController(rootView: AppLockView(lock: lock).tint(Ink.seal))
        host.view.accessibilityViewIsModal = true
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.rootViewController = host
        window.overrideUserInterfaceStyle = colorScheme.map { $0 == .dark ? .dark : .light } ?? .unspecified
        window.isHidden = false
        self.window = window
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
                        .controlSize(.large)
                        .accessibilityIdentifier("appLock.unlock")
                }
                .padding(Gutter.page)
            }
        }
    }
}
