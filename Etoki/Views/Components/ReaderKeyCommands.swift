//
//  ReaderKeyCommands.swift
//  Etoki
//
//  Arrow keys, space and Escape for a hardware keyboard. UIKit rather than hidden SwiftUI
//  buttons with `keyboardShortcut`: those stay in the accessibility tree as unnamed buttons
//  even when hidden, and SwiftUI's `onKeyPress` needs a focused view the reader does not have.
//

import SwiftUI
import UIKit

struct ReaderKeyCommands: UIViewControllerRepresentable {
    enum Key { case left, right, up, down, space, escape }

    let onPress: (Key) -> Void

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) { controller.onPress = onPress }

    final class Controller: UIViewController {
        var onPress: (Key) -> Void = { _ in }

        override var canBecomeFirstResponder: Bool { true }

        /// Nothing is typed here. Without this an iPad shows its on-screen keyboard under an open menu.
        private let noKeyboard = UIView()
        override var inputView: UIView? { noKeyboard }

        override var keyCommands: [UIKeyCommand]? {
            [(UIKeyCommand.inputLeftArrow, #selector(left)), (UIKeyCommand.inputRightArrow, #selector(right)),
             (UIKeyCommand.inputUpArrow, #selector(up)), (UIKeyCommand.inputDownArrow, #selector(down)),
             (" ", #selector(space)), (UIKeyCommand.inputEscape, #selector(escape))].map { input, action in
                let command = UIKeyCommand(input: input, modifierFlags: [], action: action)
                // Otherwise the arrows move the system's focus and never arrive here.
                command.wantsPriorityOverSystemBehavior = true
                return command
            }
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            becomeFirstResponder()
            // The app lock takes the keyboard away and gives the window back, not the first responder.
            NotificationCenter.default.addObserver(self, selector: #selector(windowBecameKey),
                                                   name: UIWindow.didBecomeKeyNotification, object: view.window)
        }

        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            NotificationCenter.default.removeObserver(self, name: UIWindow.didBecomeKeyNotification, object: nil)
        }

        @objc private func windowBecameKey() {
            if presentedViewController == nil { becomeFirstResponder() }
        }

        @objc private func left() { onPress(.left) }
        @objc private func right() { onPress(.right) }
        @objc private func up() { onPress(.up) }
        @objc private func down() { onPress(.down) }
        @objc private func space() { onPress(.space) }
        @objc private func escape() { onPress(.escape) }
    }
}
