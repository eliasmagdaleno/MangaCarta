//
//  AppIconPage.swift
//  Etoki
//
//  Settings > App icon. iOS shows its own alert after each change.
//

import SwiftUI

struct AppIconPage: View {
    @State private var choice = AppIconChoice(alternateName: UIApplication.shared.alternateIconName)
    @State private var didFail = false

    var body: some View {
        SettingsList {
            Section {
                ForEach(AppIconChoice.allCases) { icon in
                    SettingsChoiceRow(title: icon.title, subtitle: icon.subtitle, image: icon.previewImage,
                                      isSelected: choice == icon, identifier: "appIcon.\(icon.rawValue)") {
                        select(icon)
                    }
                }
            } footer: {
                if didFail { SettingsFooter("The icon couldn't be changed. Try again.") }
            }
        }
        .navigationTitle("App icon")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func select(_ icon: AppIconChoice) {
        guard icon != choice else { return }
        Task {
            do {
                try await UIApplication.shared.setAlternateIconName(icon.alternateName)
                didFail = false
            } catch {
                didFail = true
            }
            choice = AppIconChoice(alternateName: UIApplication.shared.alternateIconName)
        }
    }
}
