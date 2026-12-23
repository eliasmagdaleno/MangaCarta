//
//  RepositorySettingsHost.swift
//  Etoki
//
//  Owns the one repository view model every Settings page shares, and shows the questions the
//  installer asks. They are attached here, around the navigation container, because a page
//  can be covered or popped while the installer is still waiting for the answer.
//

import SwiftUI

struct RepositorySettingsHost<Content: View>: View {
    @StateObject private var model: RepositorySettingsViewModel
    private let content: (RepositorySettingsViewModel) -> Content

    init(composition: AppComposition.ExtensionComposition,
         listingCounts: ListingCountCache,
         @ViewBuilder content: @escaping (RepositorySettingsViewModel) -> Content) {
        _model = StateObject(wrappedValue: RepositorySettingsViewModel(composition: composition,
                                                                       listingCounts: listingCounts))
        self.content = content
    }

    var body: some View {
        content(model)
            .task { model.refreshStoreStatus() }
            // Leaving Settings declines trust.
            .onDisappear { model.answerTrust(false) }
            .sheet(item: Binding(get: { model.pendingTrust },
                                 set: { if $0 == nil { model.answerTrust(false) } })) { request in
                RepositoryTrustSheet(request: request, answer: model.answerTrust)
            }
            .sheet(item: Binding(get: { model.pendingAcknowledgement },
                                 set: { if $0 == nil { model.answerAgeGate(false) } })) { item in
                InstallAcknowledgementSheet(item: item, answer: model.answerAgeGate)
            }
            .alert("Reconnect previous library data?",
                   isPresented: Binding(get: { model.pendingMigration != nil },
                                        set: { if !$0 { model.answerMigration(false) } })) {
                Button("Reconnect next launch") { model.answerMigration(true) }
                Button("Not now", role: .cancel) { model.answerMigration(false) }
            } message: {
                if let pending = model.pendingMigration {
                    Text("Move previous \(pending.record.localId) library, reading history and source choices "
                         + "to the Source installed from \(pending.repositoryName). Nothing is removed if you decline.")
                }
            }
    }
}

private struct InstallAcknowledgementSheet: View {
    let item: RepositorySettingsViewModel.PendingAcknowledgement
    let answer: (Bool) -> Void

    var body: some View {
        VStack(spacing: 16) {
            Text(RepositorySettingsViewModel.acknowledgementTitle(for: item))
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let notice = RepositorySettingsViewModel.installNotice(for: item.acknowledgement) {
                        Text(notice)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("repositorySettings.installNotice")
                    }
                    let disclosures = RepositorySettingsViewModel.ageConfirmationCopy(
                        for: item.acknowledgement, asksForAge: item.asksForAge, includeRefererAddresses: false)
                    if !disclosures.isEmpty {
                        Text(disclosures)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let referer = item.acknowledgement.imageReferer {
                        Text("Website address: \(referer.origin)/.")
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Image hosts:")
                        ForEach(referer.destinations, id: \.self) { origin in
                            Text(origin)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("repositorySettings.refererHost.\(origin)")
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .clipped()
            .accessibilityIdentifier("repositorySettings.acknowledgementContent")
            if item.asksForAge {
                Button("I am 18 or over") { answer(true) }
                    .buttonStyle(SealFillButtonStyle())
                    .accessibilityIdentifier("repositorySettings.confirmAge")
            } else {
                Button(item.acknowledgement.isUpdate ? "Update" : "Install") { answer(true) }
                    .buttonStyle(SealFillButtonStyle())
                    .accessibilityIdentifier("repositorySettings.continueInstall")
            }
            // The height goes on the label: outside the button it adds space, not a target.
            Button { answer(false) } label: {
                Text("Cancel")
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
        }
        .padding(24)
        .presentationDetents([.large])
    }
}
