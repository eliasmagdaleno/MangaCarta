//
//  WindowControlsClearance.swift
//  Etoki
//
//  An iPad window that is not full screen has its close, minimise and full-screen dots in the top
//  leading corner, over the app. A navigation bar moves aside for them; our own bars have to ask.
//

import SwiftUI

extension View {
    /// Moves a top bar's leading end clear of the window's own buttons. Full screen, nothing moves.
    @ViewBuilder func clearOfWindowControls() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            containerCornerOffset(.leading, sizeToFit: true)
        } else {
            self
        }
        #else
        self
        #endif
    }
}
