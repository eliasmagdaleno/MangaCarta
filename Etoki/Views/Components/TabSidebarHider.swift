import SwiftUI
import UIKit

/// Hides the iPad tab sidebar while the view it sits behind is on screen, and brings it back
/// afterwards. `toolbar(.hidden, for: .tabBar)` hides the tab bar but leaves an open sidebar
/// beside the page. SwiftUI has no call for it, so this asks the tab bar controller.
struct TabSidebarHider: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) {}

    final class Controller: UIViewController {
        private var didHide = false

        override func loadView() {
            view = UIView()
            view.isUserInteractionEnabled = false
            view.isAccessibilityElement = false
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            guard #available(iOS 18.0, *), let sidebar = tabBarController?.sidebar, !sidebar.isHidden else { return }
            sidebar.isHidden = true
            didHide = true
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            guard #available(iOS 18.0, *), didHide else { return }
            tabBarController?.sidebar.isHidden = false
            didHide = false
        }
    }
}
