//
//  LocalDetailsViews.swift
//  Etoki
//
//  Covers and details for imported files (ADR-0025 Amendment 3): the one question asked before
//  the first lookup, the guess on a title's page, and the reader's own corrections.
//

import SwiftUI

struct LocalDetailsPrompt: View {
    static let explanation = "Etoki searches MyAnimeList for the name of each title you import, to add a cover, "
        + "a summary and genres, and to improve your recommendations. Your files are never sent."

    let answer: (Bool) -> Void
    @Environment(\.dynamicTypeSize) private var textSize

    /// One layout that changes, so the buttons stay the same buttons at every text size.
    private var buttonLayout: AnyLayout {
        textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: 24))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Find covers and details for your files?")
                .font(.headline)
                .foregroundStyle(Ink.primary)
                .accessibilityAddTraits(.isHeader)
            Text("Etoki searches MyAnimeList for each title's name. Your files are never sent.")
                .font(.subheadline)
                .foregroundStyle(Ink.secondary)
            buttonLayout { buttons }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Ink.surface))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Ink.hairline))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("localDetailsPrompt")
    }

    @ViewBuilder private var buttons: some View {
        Button { answer(true) } label: {
            Text("Find details").frame(minHeight: 44).contentShape(Rectangle())
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Ink.seal)
        Button { answer(false) } label: {
            Text("Not now").frame(minHeight: 44).contentShape(Rectangle())
        }
        .font(.subheadline)
        .foregroundStyle(Ink.secondary)
    }
}

/// A guess, and the reader's say on it.
struct LocalFoundDetailsView: View {
    let found: FoundDetails
    let mangaID: String
    let workID: WorkID
    @EnvironmentObject private var localDetails: LocalDetailsCoordinator
    @Environment(\.localMatchingCoordinator) private var matching
    @State private var combineWarning: String?
    @State private var problem: String?

    var body: some View {
        Text("Showing details for \(credit), found on MyAnimeList.")
            .foregroundStyle(Ink.primary)
            .accessibilityIdentifier("localFoundDetails")
        Text("Is this the right title? Reading progress syncs only after you confirm.")
            .font(.footnote)
            .foregroundStyle(Ink.secondary)
        Button { confirm(combine: false) } label: {
            Text("Yes, this is it").frame(minHeight: 44, alignment: .leading)
        }
        .accessibilityIdentifier("confirmFoundDetails")
        .alert("Combine these titles?", isPresented: Binding(get: { combineWarning != nil }, set: { if !$0 { combineWarning = nil } })) {
            Button("Combine") { confirm(combine: true) }
            Button("Cancel", role: .cancel) {}
        } message: { Text(combineWarning ?? "") }
        Button { Task { await localDetails.reject(found.malID, for: mangaID) } } label: {
            Text("Not this one").frame(minHeight: 44, alignment: .leading)
        }
        .accessibilityIdentifier("rejectFoundDetails")
        .alert("Couldn't match this title", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(problem ?? "") }
    }

    private var credit: String {
        found.authors.isEmpty ? found.title : "\(found.title) by \(found.authors.formatted(.list(type: .and)))"
    }

    private func confirm(combine: Bool) {
        let evidence = [LocalMatchEvidence(titleSpelling: found.title, candidateID: String(found.malID), score: 1)]
        switch matching?.confirm(localWorkID: workID, ids: ExternalIDs(mal: found.malID, anilist: nil),
                                 providerTitle: found.title, evidence: evidence, combine: combine) {
        case .confirmed: break
        case .combineRequired(_, let warning): combineWarning = warning
        case .failed(let message): problem = message
        case nil: problem = "Try again."
        }
    }
}

struct LocalDetailsEditor: View {
    let mangaID: String
    @State var title: String
    @State var author: String
    @EnvironmentObject private var details: LocalDetailsStore
    @EnvironmentObject private var localDetails: LocalDetailsCoordinator
    @Environment(\.dismiss) private var dismiss
    @State private var usesFileCover = false
    @State private var saving = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Title") {
                        TextField("As in the file", text: $title, axis: .vertical)
                            .autocorrectionDisabled()
                            .accessibilityLabel("Title")
                            .accessibilityIdentifier("localDetailsTitle")
                    }
                    LabeledContent("Author") {
                        TextField("Not set", text: $author, axis: .vertical)
                            .textContentType(.name)
                            .autocorrectionDisabled()
                            .accessibilityLabel("Author")
                            .accessibilityIdentifier("localDetailsAuthor")
                    }
                } footer: {
                    Text(localDetails.isOn == true
                         ? """
                         Etoki looks again with these. The author helps when several titles share a name. \
                         Leave a field empty to use what the file says.
                         """
                         : "Leave a field empty to use what the file says. Your file is not changed.")
                }
                if details[mangaID]?.found?.coverURL != nil {
                    Section { Toggle("Use the cover from my file", isOn: $usesFileCover).tint(Ink.sealFill) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Ink.background)
            .navigationTitle("Title and author")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saving = true
                        Task {
                            await localDetails.edit(mangaID, title: title, author: author, usesFileCover: usesFileCover)
                            dismiss()
                        }
                    }
                    .disabled(saving)
                }
            }
        }
        .onAppear { usesFileCover = details[mangaID]?.usesFileCover ?? false }
    }
}
