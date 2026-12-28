//
//  LibraryImportPage.swift
//  Etoki
//
//  Settings › MyAnimeList › Import my list, and the link in an empty Library (ADR-0036). What it
//  decides is in `LibraryImportModel`; this file is layout and wording.
//

import SwiftUI

struct LibraryImportPage: View {
    @EnvironmentObject private var importer: LibraryImporter
    @EnvironmentObject private var registry: SourceRegistry
    @Environment(\.readMALList) private var readMALList

    var body: some View {
        LibraryImportContent(importer: importer, registry: registry, readList: readMALList)
            .navigationTitle("Import from MyAnimeList")
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// The page on its own, for the empty Library.
struct LibraryImportSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            LibraryImportPage()
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .challengeSheets(nested: true)
    }
}

private struct LibraryImportContent: View {
    @ObservedObject var importer: LibraryImporter
    @EnvironmentObject private var account: MALAccountStore
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.selectAppTab) private var selectAppTab
    @Environment(\.dismiss) private var dismiss
    @AppStorage("settings.showAdultSources") private var showAdultSources = false
    @StateObject private var model: LibraryImportModel
    @State private var undone: LibraryImportUndo?

    init(importer: LibraryImporter, registry: SourceRegistry, readList: @escaping () async throws -> MALList) {
        self.importer = importer
        _model = StateObject(wrappedValue: LibraryImportModel(importer: importer, registry: registry, readList: readList))
    }

    private var signedInID: Int? {
        switch account.stableState {
        case .signedIn(let profile, _, _), .refreshing(let profile): return profile.id
        default: return nil
        }
    }

    var body: some View {
        page
            .keepsScreenOn(model.isSearching)
            // A stray swipe down would lose a search that can take minutes. Close still works.
            .interactiveDismissDisabled(model.step == .check)
            .onAppear { library.holdFirstSavePrompt() }
            .onDisappear { model.stop(); library.releaseFirstSavePrompt() }
            .task(id: signedInID) { if signedInID != nil, model.list == .notLoaded { await model.loadList() } }
            .onChange(of: signedInID) { old, _ in if old != nil { model.reset() } }
            .onChange(of: showAdultSources) { _, _ in
                model.reset()
                if signedInID != nil { Task { await model.loadList() } }
            }
            .onChange(of: model.checkedCount) { _, count in
                if model.isSearching, count > 0, count.isMultiple(of: 25) { announce(progressText) }
            }
            .onChange(of: model.isSearching) { was, isSearching in if was, !isSearching { announce(progressText) } }
    }

    @ViewBuilder private var page: some View {
        if let undone {
            undoneList(undone)
        } else {
            switch model.step {
            case .choose: chooseList
            case .check: LibraryImportReview(model: model, progressText: progressText)
            case .done: LibraryImportResults(model: model, canUndo: importer.receipt != nil,
                                             undo: undoImport, done: { dismiss() })
            }
        }
    }

    private func undoImport() { undone = importer.undo(); model.reset() }

    private var progressText: String { "\(model.checkedCount) of \(model.rows.count) checked" }

    private func announce(_ text: String) { AccessibilityNotification.Announcement(text).post() }

    // MARK: - Before the search

    private var chooseList: some View {
        SettingsList {
            if let problem = model.sourceProblem {
                sourceProblem(problem)
            } else {
                accountSections
            }
            undoSection
        }
        .safeAreaInset(edge: .bottom) { if canChoose { findBar } }
    }

    private var canChoose: Bool {
        guard model.sourceProblem == nil, signedInID != nil, case .loaded(let list) = model.list else { return false }
        return !list.titles.isEmpty
    }

    private var findBar: some View {
        LibraryImportBar {
            Button(LibraryImportWording.find(model.chosenTitles.count)) { model.startSearch() }
                .buttonStyle(SealFillButtonStyle())
                .disabled(model.chosenTitles.isEmpty)
                .opacity(model.chosenTitles.isEmpty ? 0.5 : 1)
                .accessibilityIdentifier("import.find")
        }
    }

    private func sourceProblem(_ problem: LibraryImportModel.SourceProblem) -> some View {
        Section {
            Text(problem == .noSource
                 ? "Etoki needs somewhere to find your titles. Add a Source or your own server in Settings, then come back."
                 : "None of your Sources can be searched, so Etoki cannot look for your titles. Add one that can, then come back.")
                .foregroundStyle(Ink.primary)
                .accessibilityIdentifier("import.noSource")
            SettingsActionRow(title: "Open Settings") { dismiss(); selectAppTab(.settings) }
        }
    }

    @ViewBuilder private var accountSections: some View {
        if case .error(let message, _) = account.state {
            Section { Text(message).font(.footnote).foregroundStyle(Ink.primary) }
        }
        switch account.stableState {
        case .signedOut: signIn("Sign in to MyAnimeList",
                                footer: "Etoki reads your manga list once, when you ask. It changes nothing on MyAnimeList.")
        case .reauthorizationRequired: signIn("Sign in again", footer: "MyAnimeList needs you to sign in again.")
        case .authorizing: Section { busy("Signing in…") }
        case .signedIn(let profile, let syncEnabled, _): signedIn(profile, syncEnabled: syncEnabled)
        case .refreshing(let profile): signedIn(profile, syncEnabled: account.syncToggles.syncEnabled)
        case .error: EmptyView()
        }
    }

    private func signIn(_ title: String, footer: String) -> some View {
        Section {
            SettingsActionRow(title: title) { Task { await account.signIn(startsSync: false) } }
                .accessibilityIdentifier("import.signIn")
        } footer: {
            SettingsFooter(footer)
        }
    }

    private func busy(_ text: String) -> some View {
        HStack(spacing: 12) {
            ProgressView()
            Text(text).foregroundStyle(Ink.primary)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func signedIn(_ profile: MALUserIdentity, syncEnabled: Bool) -> some View {
        switch model.list {
        case .notLoaded, .loading:
            Section { busy("Reading your list…") } header: { SettingsHeader("Signed in as \(profile.name)") }
        case .failed(let message):
            Section {
                Text(message).foregroundStyle(Ink.primary).accessibilityIdentifier("import.listFailed")
                SettingsActionRow(title: "Try again") { Task { await model.loadList() } }
            }
        case .loaded(let list) where list.titles.isEmpty:
            Section {
                Text(list.isEmpty ? "Your MyAnimeList list has no manga in it." : "There is nothing on your list to import.")
                    .foregroundStyle(Ink.primary)
                    .accessibilityIdentifier("import.emptyList")
            } footer: { leftOut(list) }
        case .loaded(let list):
            choices(list, profile: profile, syncEnabled: syncEnabled)
        }
    }

    @ViewBuilder private func choices(_ list: LibraryImportList, profile: MALUserIdentity, syncEnabled: Bool) -> some View {
        Section {
            ForEach(LibraryImportStatus.allCases) { status in
                statusRow(status, count: list.count(status))
            }
        } header: { SettingsHeader("Signed in as \(profile.name)") } footer: { leftOut(list) }
        Section {
            Picker("Look on", selection: Binding(get: { model.selectedSource?.id }, set: { model.sourceID = $0 })) {
                ForEach(model.sources) { Text($0.name).tag(Optional($0.id)) }
            }
            .foregroundStyle(Ink.primary)
            .accessibilityIdentifier("import.source")
        } footer: {
            SettingsFooter("\(model.selectedSource?.name ?? "The Source") will see the titles you search for.")
        }
        Section {
            SettingsToggle(title: "Sync reading progress", isOn: Binding(
                get: { syncEnabled }, set: { account.setSyncEnabled($0) }))
        } footer: {
            SettingsFooter("Sends chapters you finish in Etoki to MyAnimeList. Importing never sends anything.")
        }
    }

    private func statusRow(_ status: LibraryImportStatus, count: Int) -> some View {
        let isSelected = model.statuses.contains(status)
        return Button { model.toggle(status) } label: {
            HStack {
                SettingsRow(title: status.title, value: count.formatted())
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? Ink.seal : Ink.secondary)
            }
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(status.title), \(count == 1 ? "1 title" : "\(count) titles")")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("import.status.\(status.rawValue)")
    }

    private func leftOut(_ list: LibraryImportList) -> some View {
        let parts = [
            showAdultSources ? nil : "Adult titles are left out while “Show adult content” is off.",
            list.novelCount == 0 ? nil : list.novelCount == 1 ? "1 novel is left out." : "\(list.novelCount) novels are left out.",
            list.isCutShort ? "Only the first \(MALListReader.maximumTitles.formatted()) titles are shown." : nil
        ]
        return SettingsFooter(parts.compactMap { $0 }.joined(separator: " "))
    }

    // MARK: - Undo

    @ViewBuilder private var undoSection: some View {
        if let receipt = importer.receipt {
            Section {
                LibraryImportUndoRow(title: "Undo last import", undo: undoImport)
            } footer: {
                SettingsFooter("Your last import added \(LibraryImportWording.titles(receipt.titles.count)).")
            }
        }
    }

    private func undoneList(_ result: LibraryImportUndo) -> some View {
        SettingsList {
            Section {
                Text("\(LibraryImportWording.titles(result.removedCount)) removed.")
                    .foregroundStyle(Ink.primary)
                    .accessibilityIdentifier("import.undone")
            }
            if !result.kept.isEmpty {
                Section {
                    ForEach(Array(result.kept.enumerated()), id: \.offset) { Text($1).foregroundStyle(Ink.primary) }
                } header: { SettingsHeader("Kept, because you read or changed them") }
            }
            Section { SettingsActionRow(title: "Done") { dismiss() } }
        }
    }
}

/// Asks before undoing. The question belongs to the row, so it opens next to what was tapped.
struct LibraryImportUndoRow: View {
    let title: String
    let undo: () -> Void
    @State private var isConfirming = false

    var body: some View {
        SettingsActionRow(title: title, role: .destructive) { isConfirming = true }
            .accessibilityIdentifier("import.undo")
            .confirmationDialog("Undo the last import?", isPresented: $isConfirming, titleVisibility: .visible) {
                Button("Undo Import", role: .destructive, action: undo)
                    .accessibilityIdentifier("import.undo.confirm")
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes the titles it added and the chapters it marked as read. "
                     + "Titles you have read or changed since are kept.")
            }
    }
}

/// The main button, held at the bottom of the page.
struct LibraryImportBar<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 8) { content }
            .padding(.horizontal, Gutter.page)
            .padding(.vertical, 10)
            .background(Ink.background)
    }
}

enum LibraryImportWording {
    static func titles(_ count: Int) -> String { count == 1 ? "1 title" : "\(count.formatted()) titles" }
    static func find(_ count: Int) -> String { "Find \(titles(count))" }
    static func add(_ count: Int) -> String { "Add \(titles(count))" }

    /// What adding the row will do to its chapters.
    static func marks(_ row: LibraryImportRow) -> String {
        guard let chapters = row.loadedChapters, let marks = row.marks else { return "Loading chapters…" }
        let count = marks.chapters(markingAnyway: row.marksAnyway).count
        if case .endsEarly(let last, _) = marks {
            guard let last else { return "MyAnimeList says \(row.title.entry.chaptersRead). This Source has no numbered chapters." }
            return "MyAnimeList says \(row.title.entry.chaptersRead). This Source stops at \(last.value)."
        }
        return count == 0 ? "No chapters marked as read" : "Marks \(count) of \(chapters.count) chapters as read"
    }
}
