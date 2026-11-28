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
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .task { await prepare() }
    }

    private func prepare() async {
        guard model == nil, let resolver, let coordinator else { return }
        var items: [LocalItemRecord] = []
        if let local = registry.source(id: LocalSource.sourceID) as? LocalSource {
            for listing in work.listings where listing.sourceId == LocalSource.sourceID {
                items.append(contentsOf: await local.store.records(forMangaID: listing.mangaId))
            }
        }
        let evidence = LocalTitleEvidence(items: items)
        let viewModel = LocalMatchViewModel(
            workID: workID, work: work, evidence: evidence,
            searchCandidates: { candidateWork in try await resolver.candidates(for: candidateWork) },
            confirm: { id, ids, title, matchEvidence, combine in
                coordinator.confirm(localWorkID: id, ids: ids, providerTitle: title,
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
            }

            if let message = model.completionMessage {
                Section {
                    Text(message)
                    Button { dismiss() } label: { Text("Done").frame(minHeight: 44, alignment: .leading) }
                }
            }
        }
        .alert("Combine Works?", isPresented: $showingCombineWarning) {
            Button("Combine") { model.combineSelection() }
            Button("Cancel", role: .cancel) { model.cancelCombine() }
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
        let alternate = candidate.titles.first { $0 != candidate.matchedTitle }
        let ambiguity = candidate.isAmbiguous ? "Ambiguous" : ""
        let selected = model.selectedID == candidate.malID
        return Button {
            model.select(candidate.malID)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(candidate.matchedTitle).font(.headline)
                    if let alternate {
                        Text("Alternate spelling: \(alternate)")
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
        .accessibilityLabel(accessibilityLabel(candidate, alternate: alternate, ambiguity: ambiguity))
        .accessibilityValue(selected ? "Selected" : "Not selected")
    }

    private func accessibilityLabel(_ candidate: MALEntityResolver.ScoredCandidate,
                                    alternate: String?, ambiguity: String) -> String {
        let alternateDescription = alternate.map { ", alternate spelling \($0)" } ?? ""
        let ambiguityDescription = ambiguity.isEmpty ? "" : ", \(ambiguity)"
        return "MAL, \(candidate.matchedTitle)\(alternateDescription), " +
            "ID \(String(candidate.malID))\(ambiguityDescription)"
    }
}
