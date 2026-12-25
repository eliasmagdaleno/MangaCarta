import SwiftUI

struct LocalMatchSheet: View {
    let workID: WorkID
    let work: Work
    let resolver: MALEntityResolver?
    let coordinator: LocalMatchingCoordinator?
    @EnvironmentObject private var registry: SourceRegistry
    @EnvironmentObject private var details: LocalDetailsStore
    @AppStorage("settings.showAdultSources") private var showAdultSources = false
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
        }
        .accessibilityIdentifier("localMatchSheet")
        .task { await prepare() }
        .onDisappear { model?.dismiss() }
        .onChange(of: showAdultSources) { _, _ in model?.dismiss(); dismiss() }
    }

    private func prepare() async {
        guard model == nil else { return }
        var items: [LocalItemRecord] = []
        if let local = registry.source(id: LocalSource.sourceID) as? LocalSource {
            for listing in work.listings where listing.sourceId == LocalSource.sourceID {
                items.append(contentsOf: await local.store.records(forMangaID: listing.mangaId))
            }
        }
        let evidence = LocalTitleEvidence(
            items: items,
            edited: work.listings.filter { $0.sourceId == LocalSource.sourceID }.compactMap { details[$0.mangaId]?.title }.first)
        let viewModel = LocalMatchViewModel(
            workID: workID, work: work, evidence: evidence,
            searchCandidates: { candidateWork in
                guard let resolver else { throw LocalMatchSheetError.unavailable }
                return try await resolver.candidates(for: candidateWork)
            },
            searchSources: { titles in
                await SourceTitleSearch(registry: registry, showAdultContent: AdultContentSetting.current())
                    .search(spellings: titles)
            },
            listingOwnership: { malID, manga in
                guard let coordinator else { return .linkable }
                return coordinator.listingOwnership(localWorkID: workID,
                                                    ids: ExternalIDs(mal: malID, anilist: nil), candidate: manga)
            },
            confirm: { id, ids, title, matchEvidence, combine, remoteListing in
                guard let coordinator else { return .failed("Couldn't search right now") }
                return coordinator.confirm(localWorkID: id, ids: ids, remoteListing: remoteListing,
                                           providerTitle: title, evidence: matchEvidence, combine: combine)
            })
        model = viewModel
        await viewModel.load()
    }
}

@MainActor
private struct LocalMatchSheetContent: View {
    @ObservedObject var model: LocalMatchViewModel
    @EnvironmentObject private var registry: SourceRegistry
    @Environment(\.dismiss) private var dismiss
    @State private var showingCombineWarning = false

    var body: some View {
        ScrollViewReader { proxy in
        List {
            switch model.state {
            case .searching:
                ProgressView("Searching…")
                Button { model.dismiss(); dismiss() } label: { Text("Cancel").frame(minHeight: 44, alignment: .leading) }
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
                    Button { Task { await model.confirmSelection() } } label: {
                        Text("Use this match").frame(minHeight: 44, alignment: .leading)
                    }
                    .disabled(model.selectedID == nil)
                    titleSearchEditor
                    Button { Task { await model.searchAgain() } } label: {
                        Text("Search again").frame(minHeight: 44, alignment: .leading)
                    }
                    .disabled(model.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button { model.dismiss(); dismiss() } label: { Text("Cancel").frame(minHeight: 44, alignment: .leading) }
                }
            case .readingSource:
                if model.unreadableRatings { InkNotice(MangaListingPage.ratingNotice) }
                if let message = model.completionMessage {
                    Section { Text(message).id("localMatchStatus").accessibilityIdentifier("localMatchStatus") }
                }
                Section("Reading source") {
                    if !hasReadingSources {
                        Text("No reading source is installed. Add one from Settings to choose a copy.")
                    } else if model.sourceSearchPending {
                        ProgressView("Searching reading sources…")
                    } else if model.sourceRows.isEmpty {
                        Text("No matching copies found.")
                    }
                    ForEach(model.sourceRows) { row in sourceRow(row) }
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
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if model.state == .readingSource {
                HStack(spacing: 12) {
                    if hasReadingSources {
                        Button { model.useSelectedListing() } label: {
                            Text("Use this copy")
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }
                        .accessibilityIdentifier("localMatchSourceUse")
                        .disabled(model.selectedListing == nil)
                    }
                    Button { model.skipSource() } label: {
                        Text("Skip").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .accessibilityIdentifier("localMatchSourceSkip")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(.regularMaterial)
            }
        }
        .toolbar {
            if model.state == .readingSource, hasReadingSources {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { model.dismiss(); dismiss() } label: {
                        Image(systemName: "xmark")
                    }
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                        .accessibilityLabel("Cancel")
                        .accessibilityIdentifier("localMatchSourceCancel")
                }
            }
        }
        .onChange(of: model.completionMessage) { _, message in
            if message != nil, model.state == .readingSource {
                proxy.scrollTo("localMatchStatus", anchor: .top)
            }
        }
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
    }

    private var hasReadingSources: Bool {
        !registry.visibleSources(includeAdult: AdultContentSetting.current())
            .filter { $0.id != LocalSource.sourceID }.isEmpty
    }

    @ViewBuilder
    private func sourceRow(_ row: LocalMatchViewModel.SourceRow) -> some View {
        switch row {
        case .listing(let manga, let reason, let enabled):
            Button { model.selectListing(manga) } label: {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(manga.title).font(.headline)
                        Text(registry.source(id: manga.sourceId)?.name ?? manga.sourceId)
                        if !reason.isEmpty { Text(reason) }
                    }
                    Spacer(minLength: 4)
                    if model.selectedListing == manga {
                        Image(systemName: "checkmark").foregroundStyle(Ink.seal)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!enabled)
            .accessibilityElement(children: .combine)
            .accessibilityLabel([manga.title, registry.source(id: manga.sourceId)?.name ?? manga.sourceId, reason]
                .filter { !$0.isEmpty }.joined(separator: ", "))
            .accessibilityValue(model.selectedListing == manga ? "Selected" : "Not selected")
            .accessibilityIdentifier("localMatchSourceRow-\(manga.sourceId)-\(manga.id)")
        case .timedOut(let sourceId, let sourceName):
            Label("\(sourceName) timed out", systemImage: "clock")
                .frame(minHeight: 44, alignment: .leading)
                .accessibilityIdentifier("localMatchSourceRow-\(sourceId)-timeout")
        case .failed(let sourceId, let sourceName):
            Label("\(sourceName) search failed", systemImage: "exclamationmark.triangle")
                .frame(minHeight: 44, alignment: .leading)
                .accessibilityIdentifier("localMatchSourceRow-\(sourceId)-failed")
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
