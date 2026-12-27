import SwiftUI
import UIKit

/// Hides the iPad tab sidebar while the view it sits behind is on screen, and brings it back
/// afterwards. `toolbar(.hidden, for: .tabBar)` hides the tab bar but leaves an open sidebar
/// beside the page. SwiftUI has no call for it, so this asks the tab bar controller.
///
/// The system also opens the sidebar by itself when an iPad is turned to landscape, so it is
/// hidden again after every change of size.
struct TabSidebarHider: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) {}

    final class Controller: UIViewController {
        private var didHide = false
        private var isShown = false

        override func loadView() {
            view = UIView()
            view.isUserInteractionEnabled = false
            view.isAccessibilityElement = false
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            isShown = true
            hide()
        }

        override func viewWillTransition(to size: CGSize, with coordinator: any UIViewControllerTransitionCoordinator) {
            super.viewWillTransition(to: size, with: coordinator)
            coordinator.animate(alongsideTransition: { _ in self.hide() }, completion: { _ in self.hide() })
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            hide()
        }

        private func hide() {
            guard #available(iOS 18.0, *), isShown, let sidebar = tabBarController?.sidebar, !sidebar.isHidden else { return }
            sidebar.isHidden = true
            didHide = true
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            isShown = false
            guard #available(iOS 18.0, *), didHide, let tabs = tabBarController else { return }
            didHide = false
            // In portrait the sidebar would open over the page being returned to.
            if tabs.view.bounds.width > tabs.view.bounds.height { tabs.sidebar.isHidden = false }
        }
    }
}
