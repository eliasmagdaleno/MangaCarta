//
//  SettingsReaderPage.swift
//  Etoki
//
//  Settings > Reader: how pages are turned and shown, for every title.
//

import SwiftUI

struct ReaderSettingsPage: View {
    @AppStorage(ReaderSettingsKey.keepScreenOn) private var keepScreenOn = true
    @AppStorage(ReaderSettingsKey.tapSidesToTurn) private var tapSidesToTurn = false
    @AppStorage(ReaderSettingsKey.background) private var background = ReaderBackground.paper
    @AppStorage(ReaderSettingsKey.dimPages) private var dimPages = false
    @AppStorage(ReaderSettingsKey.cropBorders) private var cropBorders = false
    @AppStorage(ReaderSettingsKey.twoPages) private var twoPages = false
    @AppStorage(ReaderSettingsKey.firstPageAlone) private var firstPageAlone = true
    @AppStorage(ReaderSettingsKey.rotation) private var rotation = ReaderRotation.automatic

    var body: some View {
        SettingsList {
            Section {
                SettingsToggle(title: "Tap the sides to turn pages", isOn: $tapSidesToTurn)
                    .accessibilityIdentifier("tapSidesToggle")
            } footer: {
                SettingsFooter("Works in the two paged modes. The middle still shows and hides the controls.")
            }
            Section {
                SettingsToggle(title: "Two pages in landscape", isOn: $twoPages)
                    .accessibilityIdentifier("twoPagesToggle")
                if twoPages {
                    SettingsToggle(title: "First page on its own", isOn: $firstPageAlone)
                }
            } footer: {
                SettingsFooter("Shows two pages side by side in the paged modes, like an open book. A cover stays on its own.")
            }
            Section {
                SettingsToggle(title: "Crop empty borders", isOn: $cropBorders)
                    .accessibilityIdentifier("cropBordersToggle")
            } footer: {
                SettingsFooter("Leaves out the blank margin around a single page in the paged modes. PDFs keep theirs.")
            }
            Section {
                Picker(selection: $background) {
                    ForEach(ReaderBackground.allCases) { Text($0.label).tag($0) }
                } label: {
                    Text("Page background").foregroundStyle(Ink.primary)
                }
                .tint(Ink.secondary)
                .accessibilityIdentifier("readerBackgroundPicker")
                if ReaderRotation.isOffered {
                    Picker(selection: $rotation) {
                        ForEach(ReaderRotation.allCases) { Text($0.label).tag($0) }
                    } label: {
                        Text("Screen rotation").foregroundStyle(Ink.primary)
                    }
                    .tint(Ink.secondary)
                    .accessibilityIdentifier("readerRotationPicker")
                }
                SettingsToggle(title: "Dim pages", isOn: $dimPages)
                SettingsToggle(title: "Keep the screen on while reading", isOn: $keepScreenOn)
            }
        }
        .navigationTitle("Reader")
        .navigationBarTitleDisplayMode(.inline)
    }
}
