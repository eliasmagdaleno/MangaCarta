//
//  LibraryImportReview.swift
//  Etoki
//
//  The second and third steps of an import: what was found, and what was added.
//

import SwiftUI

struct LibraryImportReview: View {
    @ObservedObject var model: LibraryImportModel
    let progressText: String
    @State private var picking: PickedRow?

    private struct PickedRow: Identifiable { let id: Int }

    private struct SectionAction {
        let title: String
        let run: () -> Void
    }

    var body: some View {
        SettingsList {
            progressSection
            rowSections
        }
        .safeAreaInset(edge: .bottom) { addBar }
        .sheet(item: $picking) { LibraryImportPicker(model: model, id: $0.id) }
    }

    private var progressSection: some View {
        Section {
            HStack {
                Text(progressText).foregroundStyle(Ink.primary).accessibilityIdentifier("import.progress")
                Spacer()
                if model.isSearching {
                    Button("Stop") { model.stop() }.accessibilityIdentifier("import.stop")
                } else if model.count(.waiting) > 0 {
                    Button("Continue") { model.resumeSearch() }.accessibilityIdentifier("import.continue")
                }
            }
            .buttonStyle(.borderless)
        } footer: {
            if model.stoppedAnswering {
                SettingsFooter("\(model.selectedSource?.name ?? "The Source") stopped answering, "
                               + "so Etoki stopped asking. Try again later.")
            }
        }
    }

    @ViewBuilder private var rowSections: some View {
        section("Ready", .ready)
        section("Check these", .needsCheck, action: tickAll)
        section("Not found", .notFound)
        section("Could not check", .couldNotCheck, action: retry)
        section("Already in your Library", .alreadySaved)
        section("Added", .added)
        section("A different title in your Library", .refused)
    }

    private var tickAll: SectionAction? {
        let hasUnticked = model.rows.contains { $0.state == .needsCheck && $0.chosen != nil && !$0.isTicked }
        return hasUnticked ? SectionAction(title: "Tick all") { model.tickAllChecked() } : nil
    }

    private var retry: SectionAction? {
        model.isSearching ? nil : SectionAction(title: "Retry") { model.retryFailed() }
    }

    private var addBar: some View {
        LibraryImportBar {
            if let problem = model.problem { Text(problem).font(.footnote).foregroundStyle(Ink.primary) }
            if model.addableCount > 0 || model.isSearching || model.isAdding {
                Button(LibraryImportWording.add(model.addableCount)) { Task { await model.addTicked() } }
                    .buttonStyle(SealFillButtonStyle())
                    .disabled(model.addableCount == 0 || model.isAdding)
                    .opacity(model.addableCount == 0 || model.isAdding ? 0.5 : 1)
                    .accessibilityIdentifier("import.add")
            } else {
                Button("Finish") { model.showResults() }
                    .buttonStyle(SealFillButtonStyle())
                    .accessibilityIdentifier("import.finish")
            }
        }
    }

    @ViewBuilder
    private func section(_ title: String, _ state: LibraryImportRow.State, action: SectionAction? = nil) -> some View {
        let rows = model.rows.filter { $0.state == state }
        if !rows.isEmpty {
            Section {
                ForEach(rows) { row in
                    LibraryImportRowView(row: row, model: model) { picking = PickedRow(id: row.id) }
                }
            } header: {
                HStack {
                    SettingsHeader("\(title) (\(rows.count.formatted()))").accessibilityAddTraits(.isHeader)
                    Spacer()
                    if let action {
                        Button(action: action.run) {
                            Text(action.title).frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(Rectangle())
                        }
                        .font(.subheadline)
                        .textCase(nil)
                    }
                }
            }
        }
    }
}

private struct LibraryImportRowView: View {
    let row: LibraryImportRow
    let model: LibraryImportModel
    let pick: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if dynamicTypeSize.isAccessibilitySize {
                // Large text gets the whole width, under the covers and the tick.
                if row.isOpen {
                    HStack(alignment: .top, spacing: 12) {
                        cover
                        Spacer()
                        if row.chosen != nil { tick }
                    }
                }
                words
            } else {
                HStack(alignment: .top, spacing: 12) {
                    if row.isOpen { cover }
                    words
                    if row.isOpen, row.chosen != nil { tick }
                }
            }
            if row.isOpen, case .endsEarly(_, let numbered)? = row.marks, !numbered.isEmpty {
                SettingsToggle(title: "Mark all \(numbered.count) as read", isOn: Binding(
                    get: { row.marksAnyway }, set: { model.setMarksAnyway($0, for: row.id) }))
                    .font(.subheadline)
                    .accessibilityLabel("Mark all \(numbered.count) chapters of \(row.title.entry.title) as read")
            }
            if row.state == .notFound || row.isOpen {
                Button(action: pick) {
                    Text(pickTitle).font(.subheadline).multilineTextAlignment(.leading).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("\(pickTitle) for \(row.title.entry.title)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("import.row.\(row.id)")
    }

    private var pickTitle: String {
        row.state == .notFound ? "Search by hand" : row.chosen == nil ? "Choose a match" : "Choose another"
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(row.title.entry.title).foregroundStyle(Ink.primary)
            detail
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        // Read before the tick, which large text puts above it.
        .accessibilitySortPriority(1)
    }

    @ViewBuilder private var detail: some View {
        if let chosen = row.chosen, row.isOpen {
            if chosen.manga.title != row.title.entry.title {
                Text("Found as \(chosen.manga.title)").font(.footnote).foregroundStyle(Ink.secondary)
            }
            Text(LibraryImportWording.marks(row)).font(.footnote).foregroundStyle(Ink.secondary)
        } else if row.state == .needsCheck {
            Text("\(row.choices.count) possible matches").font(.footnote).foregroundStyle(Ink.secondary)
        }
    }

    /// Both covers for a match that needs a look, so the reader can compare them.
    @ViewBuilder private var cover: some View {
        if row.state == .needsCheck { LibraryImportCover(url: row.title.entry.coverURL, sourceID: nil) }
        if let chosen = row.chosen { LibraryImportCover(url: chosen.manga.coverURL, sourceID: chosen.manga.sourceId) }
    }

    private var tick: some View {
        Button { model.toggleTick(row.id) } label: {
            Image(systemName: row.isTicked ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(row.isTicked ? Ink.seal : Ink.secondary)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Add \(row.title.entry.title)")
        .accessibilityAddTraits(row.isTicked ? .isSelected : [])
        .accessibilityIdentifier("import.tick.\(row.id)")
    }
}

private struct LibraryImportCover: View {
    let url: URL?
    let sourceID: String?
    @EnvironmentObject private var registry: SourceRegistry

    var body: some View {
        CachedAsyncImage(url: url, pagePolicy: sourceID.flatMap { registry.coverImagePolicy(for: $0) }) { phase in
            if case .success(let image) = phase {
                image.resizable().scaledToFill()
            } else {
                CoverPlaceholder(showsSpinner: false)
            }
        }
        .frame(width: 38, height: 54)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .accessibilityHidden(true)
    }
}

/// The results for one title, and a search by hand.
private struct LibraryImportPicker: View {
    @ObservedObject var model: LibraryImportModel
    let id: Int
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var results: [AddSourceRow]?
    @State private var isSearching = false
    @State private var failed = false

    var body: some View {
        NavigationStack {
            SettingsList {
                Section {
                    TextField("Title", text: $text)
                        .submitLabel(.search)
                        .onSubmit { Task { await search() } }
                        .accessibilityIdentifier("import.picker.field")
                    SettingsActionRow(title: "Search") { Task { await search() } }
                        .disabled(isSearching || text.trimmingCharacters(in: .whitespaces).isEmpty)
                } footer: {
                    SettingsFooter("Looks on \(model.selectedSource?.name ?? "the Source").")
                }
                Section {
                    if isSearching { ProgressView() }
                    if failed { Text("The Source did not answer. Try again.").foregroundStyle(Ink.primary) }
                    ForEach(shown) { choice in choiceRow(choice) }
                    if results?.isEmpty == true, !isSearching, !failed {
                        Text("Nothing found.").foregroundStyle(Ink.primary)
                    }
                }
            }
            .navigationTitle("Choose a match")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .onAppear { if text.isEmpty { text = model.row(id)?.title.entry.title ?? "" } }
        .challengeSheets(nested: true)
    }

    private var shown: [AddSourceRow] { results ?? model.row(id)?.choices ?? [] }

    private func choiceRow(_ choice: AddSourceRow) -> some View {
        let isDifferent = choice.grade == .differentEntry
        return Button {
            model.pick(choice, for: id)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                LibraryImportCover(url: choice.manga.coverURL, sourceID: choice.manga.sourceId)
                SettingsRow(title: choice.manga.title, subtitle: isDifferent ? "A different title on MyAnimeList" : nil)
            }
            .contentShape(Rectangle())
        }
        .disabled(isDifferent)
        .accessibilityIdentifier("import.choice.\(choice.manga.id)")
    }

    private func search() async {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, !isSearching else { return }
        isSearching = true; failed = false
        let found = await model.searchByHand(query, for: id)
        results = found ?? []; failed = found == nil
        isSearching = false
    }
}

struct LibraryImportResults: View {
    @ObservedObject var model: LibraryImportModel
    let canUndo: Bool
    let undo: () -> Void
    let done: () -> Void

    var body: some View {
        SettingsList {
            Section {
                Text("\(LibraryImportWording.titles(model.count(.added))) added")
                    .font(.headline).foregroundStyle(Ink.primary)
                    .accessibilityIdentifier("import.added")
                line(model.count(.alreadySaved), "already in your Library")
                line(model.count(.ready) + model.count(.needsCheck), "found but not added")
                line(model.count(.notFound), "not found on \(model.selectedSource?.name ?? "the Source")")
                line(model.count(.refused), "saved as a different title")
                line(model.count(.couldNotCheck) + model.count(.waiting), "not checked")
            } footer: {
                SettingsFooter("To look for the rest later, run this again. Titles you already have are skipped.")
            }
            Section {
                if model.count(.couldNotCheck) + model.count(.waiting) > 0 {
                    SettingsActionRow(title: "Try those again") { model.retryFailed() }
                }
                if model.count(.ready) + model.count(.needsCheck) + model.count(.notFound) > 0 {
                    SettingsActionRow(title: "Back to the list") { model.backToChecking() }
                }
                if canUndo {
                    LibraryImportUndoRow(title: "Undo import", undo: undo)
                }
                SettingsActionRow(title: "Done", action: done).accessibilityIdentifier("import.done")
            }
        }
    }

    @ViewBuilder private func line(_ count: Int, _ text: String) -> some View {
        if count > 0 { Text("\(count.formatted()) \(text)").foregroundStyle(Ink.primary) }
    }
}
