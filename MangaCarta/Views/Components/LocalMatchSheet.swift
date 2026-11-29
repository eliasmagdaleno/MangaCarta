import SwiftUI

struct LocalMatchSheet: View {
    let workID: WorkID
    let work: Work
    let resolver: MALEntityResolver?
    let coordinator: LocalMatchingCoordinator?
    @EnvironmentObject private var registry: SourceRegistry
    @Environment(\.dismiss) private var dismiss
    @State private var model: LocalMatchViewModel?

    var body: some View {
        NavigationStack {
            Group {
                if let model {
                    LocalMatchSheetContent(model: model)
                } else {
                    ProgressView("Searching…")
                }
            }
            .navigationTitle("Match title")
            .toolbar {
                if !isDone {
                    ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                    }
                }
            }
        }
        .accessibilityIdentifier("localMatchSheet")
        .task { await prepare() }
    }

    private var isDone: Bool {
        guard let model else { return false }
        if case .done = model.state { return true }
        return false
    }

    private func prepare() async {
        guard model == nil else { return }
        var items: [LocalItemRecord] = []
        if let local = registry.source(id: LocalSource.sourceID) as? LocalSource {
            for listing in work.listings where listing.sourceId == LocalSource.sourceID {
                items.append(contentsOf: await local.store.records(forMangaID: listing.mangaId))
            }
        }
        let evidence = LocalTitleEvidence(items: items)
        let viewModel = LocalMatchViewModel(
            workID: workID, work: work, evidence: evidence,
            searchCandidates: { candidateWork in
                guard let resolver else { throw LocalMatchSheetError.unavailable }
                return try await resolver.candidates(for: candidateWork)
            },
            confirm: { id, ids, title, matchEvidence, combine in
                guard let coordinator else { return .failed("Couldn't search right now") }
                return coordinator.confirm(localWorkID: id, ids: ids, providerTitle: title,
                                           evidence: matchEvidence, combine: combine)
            })
        model = viewModel
        await viewModel.load()
    }
}

@MainActor
private struct LocalMatchSheetContent: View {
    @ObservedObject var model: LocalMatchViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showingCombineWarning = false

    var body: some View {
        List {
            switch model.state {
            case .searching:
                ProgressView("Searching…")
            case .results:
                if let message = model.completionMessage {
                    Section { Text(message) }
                }
                Section("Candidates") {
                    ForEach(model.candidates, id: \.malID) { candidate in
                        candidateRow(candidate)
                    }
                }
                Section {
                    Button { model.confirmSelection() } label: {
                        Text("Use this match").frame(minHeight: 44, alignment: .leading)
                    }
                    .disabled(model.selectedID == nil)
                    titleSearchEditor
                    Button { Task { await model.searchAgain() } } label: {
                        Text("Search again").frame(minHeight: 44, alignment: .leading)
                    }
                    .disabled(model.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            case .noConfidentMatch:
                Section {
                    Text("No confident match")
                        .font(.headline)
                    Text("No change was made.")
                    titleSearchEditor
                    Button { Task { await model.searchAgain() } } label: {
                        Text("Search by another title…").frame(minHeight: 44, alignment: .leading)
                    }
                    .disabled(model.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button { dismiss() } label: { Text("Done").frame(minHeight: 44, alignment: .leading) }
                }
            case .failed(let message):
                Section {
                    Text(message)
                    Button { Task { await model.searchAgain() } } label: {
                        Text("Retry").frame(minHeight: 44, alignment: .leading)
                    }
                    Button { dismiss() } label: { Text("Cancel").frame(minHeight: 44, alignment: .leading) }
                }
            case .done(let message):
                Section {
                    Text(message)
                    Button { dismiss() } label: { Text("Done").frame(minHeight: 44, alignment: .leading) }
                }
            }
        }
        .accessibilityIdentifier("localMatchSheetContent")
        .alert("Combine Works?", isPresented: $showingCombineWarning) {
            Button("Combine") { model.combineSelection() }
            Button("Cancel", role: .cancel) {
                model.cancelCombine()
                dismiss()
            }
        } message: {
            Text(model.combineWarning ?? "")
        }
        .onChange(of: model.combineWarning) { _, warning in
            showingCombineWarning = warning != nil
        }
    }

    private var titleSearchEditor: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Search by another title…").font(.headline)
            TextEditor(text: $model.searchText)
                .frame(minHeight: 88)
                .accessibilityLabel("Title spellings to search")
        }
    }

    private func candidateRow(_ candidate: MALEntityResolver.ScoredCandidate) -> some View {
        let providerTitle = model.providerTitle(for: candidate)
        let matchedSpelling = candidate.matchedTitle == providerTitle ? nil : candidate.matchedTitle
        let ambiguity = candidate.isAmbiguous ? "Ambiguous" : ""
        let selected = model.selectedID == candidate.malID
        return Button {
            model.select(candidate.malID)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(providerTitle).font(.headline)
                    if let matchedSpelling {
                        Text("Matched spelling: \(matchedSpelling)")
                    }
                    Text("MAL · ID \(String(candidate.malID))")
                        .font(.caption.monospaced())
                    if candidate.isAmbiguous { Text("Ambiguous") }
                }
                Spacer(minLength: 4)
                if selected { Image(systemName: "checkmark").foregroundStyle(Ink.seal) }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel(candidate, title: providerTitle,
                                                matchedSpelling: matchedSpelling, ambiguity: ambiguity))
        .accessibilityValue(selected ? "Selected" : "Not selected")
        .accessibilityIdentifier("localMatchCandidate-\(candidate.malID)")
    }

    private func accessibilityLabel(_ candidate: MALEntityResolver.ScoredCandidate,
                                    title: String, matchedSpelling: String?, ambiguity: String) -> String {
        let matchedDescription = matchedSpelling.map { ", matched spelling \($0)" } ?? ""
        let ambiguityDescription = ambiguity.isEmpty ? "" : ", \(ambiguity)"
        return "MAL, \(title)\(matchedDescription), " +
            "ID \(String(candidate.malID))\(ambiguityDescription)"
    }
}

private enum LocalMatchSheetError: Error { case unavailable }
