//
//  ReaderComfortSettings.swift
//  Etoki
//
//  Dimming, background, two pages, side taps and cropping: the rows Settings › Reader and the reader itself
//  share, and the panel the reader shows them in. One stored value each, for every title.
//

import SwiftUI

struct DimPagesRow: View {
    @AppStorage(ReaderSettingsKey.dimPages) private var dimPages = false

    var body: some View {
        SettingsToggle(title: "Dim pages", isOn: $dimPages)
            .accessibilityIdentifier("dimPagesToggle")
    }
}

struct PageBackgroundRow: View {
    @AppStorage(ReaderSettingsKey.background) private var background = ReaderBackground.paper

    var body: some View {
        Picker(selection: $background) {
            ForEach(ReaderBackground.allCases) { Text($0.label).tag($0) }
        } label: {
            Text("Page background").foregroundStyle(Ink.primary)
        }
        .pickerStyle(.menu)
        .tint(Ink.secondary)
        .accessibilityIdentifier("readerBackgroundPicker")
    }
}

/// A section, because its note belongs under it wherever it is shown.
struct SideTapsSection: View {
    var showing: ReaderShowing?
    @AppStorage(ReaderSettingsKey.tapSidesToTurn) private var tapSidesToTurn = false

    var body: some View {
        Section {
            SettingsToggle(title: "Tap the sides to turn pages", isOn: $tapSidesToTurn)
                .accessibilityIdentifier("tapSidesToggle")
        } footer: {
            SettingsFooter(ReaderSettingNote.sideTaps(showing))
        }
    }
}

struct TwoPagesSection: View {
    var showing: ReaderShowing?
    @AppStorage(ReaderSettingsKey.twoPages) private var twoPages: Bool?
    @AppStorage(FoldLayout.deviceFoldsKey) private var deviceFolds = false
    @AppStorage(ReaderSettingsKey.firstPageAlone) private var firstPageAlone = true

    /// Off until chosen, except where the screen opens like a book.
    private var showsTwoPages: Binding<Bool> {
        Binding(get: { twoPages ?? deviceFolds }, set: { twoPages = $0 })
    }

    var body: some View {
        Section {
            SettingsToggle(title: "Two pages in landscape", isOn: showsTwoPages)
                .accessibilityIdentifier("twoPagesToggle")
            if showsTwoPages.wrappedValue {
                SettingsToggle(title: "First page on its own", isOn: $firstPageAlone)
            }
        } footer: {
            SettingsFooter(ReaderSettingNote.twoPages(showing))
        }
    }
}

struct CropBordersSection: View {
    var showing: ReaderShowing?
    @AppStorage(ReaderSettingsKey.cropBorders) private var cropBorders = false

    var body: some View {
        Section {
            SettingsToggle(title: "Crop empty borders", isOn: $cropBorders)
                .accessibilityIdentifier("cropBordersToggle")
        } footer: {
            SettingsFooter(ReaderSettingNote.cropBorders(showing))
        }
    }
}

/// Only on a device seen to fold; empty anywhere else. The reader's menu has the same switch.
struct ClosedCoverSection: View {
    @AppStorage(FoldLayout.deviceFoldsKey) private var deviceFolds = false
    @AppStorage(ReaderSettingsKey.coverWhenClosed) private var coverWhenClosed = false

    var body: some View {
        if deviceFolds {
            Section {
                SettingsToggle(title: "Show the cover when closed", isOn: $coverWhenClosed)
                    .accessibilityIdentifier("coverWhenClosedToggle")
            } footer: {
                SettingsFooter("Closing the phone while you read shows the cover and your page on the outer screen. Tap it to continue.")
            }
        }
    }
}

/// The reader's own copy of those settings, small enough to leave the page in view: a half-height
/// sheet on a phone held upright, a popover on its side and on iPad. The page is neither dimmed nor
/// blocked by the sheet, so what a setting does can be seen, and side taps tried, straight away.
struct ReaderComfortPanel: View {
    let showing: ReaderShowing
    /// A phone on its side: small enough to hang below its button, clear of most of the page.
    /// Any wider or taller and it is placed beside the button instead, on top of the page.
    var isShort = false
    /// Two pages need a wide screen. Anywhere else they come last, so the rows that do something
    /// fit in the half-height panel without growing it over the page.
    var isLandscape = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            SettingsList {
                Section {
                    DimPagesRow()
                    PageBackgroundRow()
                } header: {
                    SettingsHeader("For every title")
                }
                if isLandscape { TwoPagesSection(showing: showing) }
                SideTapsSection(showing: showing)
                CropBordersSection(showing: showing)
                if !isLandscape { TwoPagesSection(showing: showing) }
            }
            .listSectionSpacing(.compact)
            .navigationTitle("Page settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .tint(Ink.seal)
                        .accessibilityIdentifier("pageSettingsDone")
                }
            }
        }
        .frame(minWidth: 300, idealWidth: isShort ? 344 : 380, minHeight: 260, idealHeight: isShort ? 290 : 440)
        .presentationDetents([.medium, .large])
        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        .presentationCompactAdaptation(horizontal: .sheet, vertical: .popover)
    }
}

#Preview {
    ReaderComfortPanel(showing: ReaderShowing(mode: .vertical, isPair: false, isPDF: false))
}
