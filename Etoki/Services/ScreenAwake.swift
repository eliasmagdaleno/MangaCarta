//
//  ScreenAwake.swift
//  Etoki
//
//  iOS has one switch for "don't turn the screen off", shared by the whole app. Screens ask here
//  instead of setting it, so one that closes cannot switch it off for another that still needs it.
//

import SwiftUI
import UIKit

@MainActor
final class ScreenAwake {
    static let shared = ScreenAwake { UIApplication.shared.isIdleTimerDisabled = $0 }

    private var holders: Set<UUID> = []
    private let apply: (Bool) -> Void

    init(apply: @escaping (Bool) -> Void) {
        self.apply = apply
    }

    /// `holder` is one visible screen, so two iPad windows on the same page count separately.
    func set(_ isNeeded: Bool, for holder: UUID) {
        if isNeeded { holders.insert(holder) } else { holders.remove(holder) }
        apply(!holders.isEmpty)
    }
}

private struct KeepsScreenOn: ViewModifier {
    let isNeeded: Bool
    @State private var holder = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { ScreenAwake.shared.set(isNeeded, for: holder) }
            .onChange(of: isNeeded) { _, isNeeded in ScreenAwake.shared.set(isNeeded, for: holder) }
            .onDisappear { ScreenAwake.shared.set(false, for: holder) }
    }
}

extension View {
    /// Keeps the screen on while this view is showing and `isNeeded` is true.
    func keepsScreenOn(_ isNeeded: Bool) -> some View {
        modifier(KeepsScreenOn(isNeeded: isNeeded))
    }
}
