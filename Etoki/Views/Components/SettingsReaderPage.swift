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
    @AppStorage(ReaderSettingsKey.twoPages) private var twoPages: Bool?
    @AppStorage(FoldLayout.deviceFoldsKey) private var deviceFolds = false
    @AppStorage(ReaderSettingsKey.firstPageAlone) private var firstPageAlone = true
    @AppStorage(ReaderSettingsKey.rotation) private var rotation = ReaderRotation.automatic

    /// Off until chosen, except where the screen opens like a book.
    private var showsTwoPages: Binding<Bool> {
        Binding(get: { twoPages ?? deviceFolds }, set: { twoPages = $0 })
    }

    var body: some View {
        SettingsList {
            SideTapsSection()
            Section {
                SettingsToggle(title: "Two pages in landscape", isOn: showsTwoPages)
                    .accessibilityIdentifier("twoPagesToggle")
                if showsTwoPages.wrappedValue {
                    SettingsToggle(title: "First page on its own", isOn: $firstPageAlone)
                }
            } footer: {
                SettingsFooter("Shows two pages side by side in the paged modes, like an open book. A cover stays on its own.")
            }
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
