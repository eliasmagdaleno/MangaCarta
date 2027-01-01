//
//  SettingsReaderPage.swift
//  Etoki
//
//  Settings > Reader: how pages are turned and shown, for every title. The
//  settings the reader also offers are in ReaderComfortSettings.swift.
//

import SwiftUI

struct ReaderSettingsPage: View {
    @AppStorage(ReaderSettingsKey.keepScreenOn) private var keepScreenOn = true
    @AppStorage(ReaderSettingsKey.rotation) private var rotation = ReaderRotation.automatic

    var body: some View {
        SettingsList {
            SideTapsSection()
            TwoPagesSection()
            CropBordersSection()
            ClosedCoverSection()
            Section {
                PageBackgroundRow()
                if ReaderRotation.isOffered {
                    Picker(selection: $rotation) {
                        ForEach(ReaderRotation.allCases) { Text($0.label).tag($0) }
                    } label: {
                        Text("Screen rotation").foregroundStyle(Ink.primary)
                    }
                    .tint(Ink.secondary)
                    .accessibilityIdentifier("readerRotationPicker")
                }
                DimPagesRow()
                SettingsToggle(title: "Keep the screen on while reading", isOn: $keepScreenOn)
            }
        }
        .navigationTitle("Reader")
        .navigationBarTitleDisplayMode(.inline)
    }
}
