//
//  SettingsSourcePages.swift
//  Etoki
//
//  Settings > Sources: the installed sources, the repositories they come from, and a page for
//  each of them.
//

import SwiftUI

struct SourcesSettingsSection: View {
    let repositories: RepositorySettingsViewModel?
    let header: String?
    /// False beside the list of sources itself, where a link to it would repeat it.
    let linksToSources: Bool
    @AppStorage(RepositorySettingsViewModel.showAdultSourcesKey) private var showAdultSources = false
    @AppStorage(RepositorySettingsViewModel.declaredAgeKey) private var declaredAge = false
    @EnvironmentObject private var registry: SourceRegistry
    @EnvironmentObject private var preferences: SourcePreferenceStore
    @EnvironmentObject private var analytics: AnalyticsRecorder
    @Environment(\.serverSettings) private var serverSettings

    var body: some View {
        Section {
            if linksToSources {
                if let repositories {
                    InstalledSourcesLink(model: repositories, repositories: repositories.composition.repositories)
                } else {
                    SettingsLink(title: "Sources", destination: .sources, identifier: "settings.sources")
                }
            }
            if let serverSettings { ServerSettingsLink(model: serverSettings) }
            SettingsLink(title: "Preferred source", value: preferredSourceName,
                         destination: .preferredSource, identifier: "settings.preferredSource")
            // Hidden when nothing is registered for it to gate: a switch that changes nothing
            // invites a hunt for the behaviour it is supposed to control. The stored preference
            // is left alone, so this reappears with its previous value if an adult source is
            // ever registered. The switch filters adult titles, and hides whole Sources only
            // when they are adult throughout. See ADR-0022 Amendment 6.
            if RepositorySettingsViewModel.shouldShowAdultSourcesToggle(
                isConfirmed: declaredAge, hasRegisteredAdultSource: registry.hasAdultSource) {
                SettingsToggle(title: "Show adult content", isOn: $showAdultSources)
                    .onChange(of: showAdultSources) { _, visible in
                        analytics.settingChanged(.showAdult, .on(visible))
                        registry.enforceAdultGating(includeAdult: visible)
                        RepositorySettingsViewModel.setAdultSourcesVisible(visible, defaults: .standard)
                        declaredAge = UserDefaults.standard.bool(forKey: RepositorySettingsViewModel.declaredAgeKey)
                    }
            }
        } header: {
            if let header { SettingsHeader(header) }
        }
    }

    private var preferredSourceName: String {
        guard let id = preferences.primarySourceId else { return PreferredSourcePage.automaticTitle }
        return registry.visibleSources(includeAdult: showAdultSources).first { $0.id == id }?.name ?? "Unavailable"
    }
}

private struct InstalledSourcesLink: View {
    @ObservedObject var model: RepositorySettingsViewModel
    @ObservedObject var repositories: RepositoryStore

    var body: some View {
        SettingsLink(title: "Sources", value: status, destination: .sources, identifier: "settings.sources")
    }

    private var status: String {
        if model.storeUnreadable || repositories.repositories.contains(where: {
            $0.state == .active && repositories.needsAttention($0)
        }) { return "Needs attention" }
        let count = repositories.installedSources.count
        return count == 0 ? "None installed" : "\(count) installed"
    }
}

extension RepositoryStore {
    /// Every Source the reader has, turned off or not, in name order.
    var installedSources: [InstalledSourceRecord] {
        repositories.filter { $0.state == .active }
            .flatMap { sources(in: $0.id) }
            .filter { $0.state != .uninstalled }
            .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    func updateStatuses(in repositoryID: UUID, bundleId: String? = nil) -> [BundleUpdateStatus] {
        (snapshot.updateStatuses ?? []).filter {
            $0.repositoryID == repositoryID && (bundleId == nil || $0.bundleId == bundleId)
        }
    }

    /// Something on this repository's page is waiting for the reader.
    func needsAttention(_ repository: RepositoryRecord) -> Bool {
        (repository.rotationNotices ?? []).contains { !$0.acknowledged }
            || repository.lastAutomaticError != nil
            || updateStatuses(in: repository.id).contains { $0.kind == "pending" || $0.kind == "failed" }
    }
}

// MARK: - Sources

struct SourcesSettingsPage: View {
    let repositories: RepositorySettingsViewModel?

    var body: some View {
        SettingsList { SourceListSections(repositories: repositories) }
            .navigationTitle("Sources")
            .navigationBarTitleDisplayMode(.inline)
    }
}

struct SourceListSections: View {
    let repositories: RepositorySettingsViewModel?
    @Environment(\.extensionStorageError) private var extensionStorageError

    var body: some View {
        if let repositories {
            InstalledSourceSections(model: repositories, repositories: repositories.composition.repositories)
        } else {
            if let extensionStorageError {
                Section {
                    SettingsFooter(extensionStorageError)
                        .accessibilityIdentifier("repositorySettings.storeUnreadable")
                }
            }
            RegisteredSourcesSection(records: [], languages: { _ in nil }, status: { _ in nil })
        }
    }
}

private struct InstalledSourceSections: View {
    @ObservedObject var model: RepositorySettingsViewModel
    @ObservedObject var repositories: RepositoryStore
    @AppStorage("settings.automaticSourceUpdates") private var automaticUpdates = true

    var body: some View {
        if model.storeUnreadable {
            Section {
                SettingsFooter("Installed Sources could not be read. Nothing was removed.")
                    .accessibilityIdentifier("repositorySettings.storeUnreadable")
            }
        }
        RegisteredSourcesSection(records: repositories.installedSources,
                                 languages: model.languageSummary, status: updateStatus)
        Section {
            ForEach(repositories.repositories.filter { $0.state == .active }) { repository in
                SettingsLink(title: repository.name, subtitle: repository.indexURL.host,
                             value: status(of: repository), destination: .repository(repository.id),
                             identifier: "settings.repository.\(repository.name)")
            }
            NavigationLink(value: SettingsDestination.addRepository) {
                Text("Add a repository").foregroundStyle(Ink.seal)
            }
            .accessibilityIdentifier("settings.addRepository")
        } header: {
            SettingsHeader("Repositories")
        }
        Section {
            SettingsToggle(title: RepositorySettingsViewModel.automaticUpdatesTitle, isOn: $automaticUpdates)
                .accessibilityIdentifier("repositorySettings.automaticUpdates")
        }
    }

    private func updateStatus(_ source: InstalledSourceRecord) -> String? {
        let kinds = repositories.updateStatuses(in: source.repositoryID, bundleId: source.bundleId).map(\.kind)
        if kinds.contains("pending") { return RepositorySettingsViewModel.reviewUpdateTitle }
        if kinds.contains("failed") { return "Update failed" }
        return model.offeredUpdate(for: source) == nil ? nil : "Update"
    }

    private func status(of repository: RepositoryRecord) -> String {
        if repositories.needsAttention(repository) { return "Needs attention" }
        if let offered = model.listedSources(in: repository.id)?.count {
            return offered == 1 ? "1 source" : "\(offered) sources"
        }
        let installed = repositories.sources(in: repository.id).count { $0.state != .uninstalled }
        return "\(installed) installed"
    }
}

/// Installed Sources, then anything else that can be browsed and is not one of the reader's
/// servers, which have a page of their own.
private struct RegisteredSourcesSection: View {
    let records: [InstalledSourceRecord]
    let languages: (InstalledSourceRecord) -> String?
    let status: (InstalledSourceRecord) -> String?
    @AppStorage(RepositorySettingsViewModel.showAdultSourcesKey) private var showAdultSources = false
    @EnvironmentObject private var registry: SourceRegistry

    var body: some View {
        let others = otherSources
        if !records.isEmpty || !others.isEmpty {
            Section {
                ForEach(records, id: \.qualifiedId) { source in
                    SettingsLink(title: source.displayName, subtitle: subtitle(for: source),
                                 value: value(for: source), destination: .source(source.qualifiedId.rawValue),
                                 identifier: "settings.source.\(source.localId)")
                }
                ForEach(others, id: \.id) { source in
                    SettingsLink(title: source.name, value: isBrowsing(source.id) ? "Browsing" : nil,
                                 destination: .source(source.id), identifier: "settings.source.\(source.name)")
                }
            } header: {
                SettingsHeader("Installed")
            } footer: {
                SettingsFooter("Home and Search show the source marked Browsing.")
            }
        }
    }

    private var otherSources: [MangaSource] {
        let installed = Set(records.map(\.qualifiedId.rawValue))
        return registry.visibleSources(includeAdult: showAdultSources)
            .filter { !installed.contains($0.id) && !$0.id.hasPrefix("server:") }
    }

    private func isBrowsing(_ id: String) -> Bool { registry.activeSourceID == id }

    private func value(for source: InstalledSourceRecord) -> String? {
        if source.state == .disabled { return "Off" }
        return isBrowsing(source.qualifiedId.rawValue) ? "Browsing" : status(source)
    }

    /// Carries the update as well when the trailing value is taken by "Browsing" or "Off".
    private func subtitle(for source: InstalledSourceRecord) -> String? {
        let update = value(for: source) == status(source) ? nil : status(source)
        let parts = [languages(source), update].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

// MARK: - One source

struct SourceSettingsPage: View {
    let sourceID: String
    let repositories: RepositorySettingsViewModel?
    @AppStorage(RepositorySettingsViewModel.showAdultSourcesKey) private var showAdultSources = false
    @EnvironmentObject private var registry: SourceRegistry

    var body: some View {
        if let repositories, let record = repositories.composition.repositories.source(
            QualifiedSourceID(rawValue: sourceID)) {
            InstalledSourcePage(id: record.qualifiedId, model: repositories,
                                repositories: repositories.composition.repositories)
        } else if let source = registry.visibleSources(includeAdult: showAdultSources).first(where: { $0.id == sourceID }) {
            SettingsList {
                Section { BrowseSourceRow(sourceID: source.id, name: source.name) }
            }
            .navigationTitle(source.name)
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

private struct InstalledSourcePage: View {
    let id: QualifiedSourceID
    @ObservedObject var model: RepositorySettingsViewModel
    @ObservedObject var repositories: RepositoryStore
    @AppStorage(RepositorySettingsViewModel.showAdultSourcesKey) private var showAdultSources = false
    @EnvironmentObject private var registry: SourceRegistry
    @Environment(\.dismiss) private var dismiss

    @State private var confirmingUninstall = false

    private var source: InstalledSourceRecord? { repositories.source(id) }

    var body: some View {
        RepositoryMessageList(model: model) {
            if let source {
                Section {
                    if isBrowsable { BrowseSourceRow(sourceID: id.rawValue, name: source.displayName) }
                    languagePicker(source)
                } footer: {
                    SettingsFooter(origin(of: source))
                }
                updates(source)
                if model.canReconnect(source) {
                    Section {
                        SettingsActionRow(title: "Reconnect prior data") { model.offerMigration(for: source) }
                    }
                }
                Section {
                    ReportProblemButton(report: model.problemReport(
                        for: source, appVersion: SettingsView.currentVersion)) {
                        Text("Report a problem")
                            .foregroundStyle(Ink.seal)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Report a problem with \(source.displayName)")
                    .accessibilityIdentifier("repositorySettings.report.\(source.localId)")
                }
                Section { removal(source) }
            }
        }
        .navigationTitle(source?.displayName ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: isUninstalled) { _, isGone in
            if isGone { dismiss() }
        }
        .alert("Uninstall \(source?.displayName ?? "")?", isPresented: $confirmingUninstall) {
            Button("Uninstall", role: .destructive) {
                model.run { try model.composition.installer.uninstall(id) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(RepositorySettingsViewModel.uninstallCopy)
        }
    }

    private var isUninstalled: Bool {
        guard let source else { return false }
        return source.state == .uninstalled
    }

    private var isBrowsable: Bool {
        registry.visibleSources(includeAdult: showAdultSources).contains { $0.id == id.rawValue }
    }

    private func origin(of source: InstalledSourceRecord) -> String {
        var sentences: [String] = []
        if let repository = repositories.repository(source.repositoryID) {
            sentences.append("From \(repository.name).")
        }
        if let bundle = repositories.bundle(source.bundleId, in: source.repositoryID) {
            sentences.append("Version \(bundle.version).")
        }
        if source.state != .disabled, !showAdultSources, registry.source(id: id.rawValue)?.isNSFW == true {
            sentences.append("Hidden from Home and Search while adult content is off.")
        }
        return sentences.joined(separator: " ")
    }

    @ViewBuilder
    private func languagePicker(_ source: InstalledSourceRecord) -> some View {
        if let declaration = model.composition.installer.registry.declaration(for: source.qualifiedId),
           SourceLanguageSetting.pickerVisible(for: declaration.languages),
           let effective = model.effectiveLanguage(for: declaration) {
            Picker(selection: Binding(
                get: { model.effectiveLanguage(for: declaration) ?? effective },
                set: { model.setLanguage($0, for: declaration) })) {
                    ForEach(declaration.languages.tags, id: \.self) { tag in
                        Text(SourceLanguageSetting.displayName(for: tag)).tag(tag)
                    }
                } label: {
                    Text("Language").foregroundStyle(Ink.primary)
                }
                .tint(Ink.secondary)
                .accessibilityIdentifier("repositorySettings.language.\(source.localId)")
        }
    }

    @ViewBuilder
    private func updates(_ source: InstalledSourceRecord) -> some View {
        let statuses = repositories.updateStatuses(in: source.repositoryID, bundleId: source.bundleId)
        let offered = model.offeredUpdate(for: source)
        if !statuses.isEmpty || offered != nil {
            Section {
                UpdateStatusRows(statuses: statuses, review: model.reviewUpdate)
                // "Review update" is the same update, so it is not offered twice.
                if let offered, !statuses.contains(where: \.canReview) {
                    SettingsActionRow(title: "Update to version \(offered)") {
                        model.run {
                            try await model.composition.installer.updateBundle(source.bundleId, in: source.repositoryID)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func removal(_ source: InstalledSourceRecord) -> some View {
        let isOff = source.state == .disabled
        let title = isOff ? "Turn on" : "Turn off"
        let subtitle = isOff ? nil : "Keeps your library and history"
        Button {
            model.run {
                if isOff {
                    try model.composition.installer.enable(source.qualifiedId)
                } else {
                    try model.composition.installer.disable(source.qualifiedId)
                }
            }
        } label: {
            SettingsRow(title: title, subtitle: subtitle)
                .contentShape(Rectangle())
        }
        // Stated here, as in SettingsChoiceRow. Left to itself, the row stops being a button to
        // assistive technology when the tap takes its subtitle away.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(subtitle.map { "\(title), \($0)" } ?? title)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("repositorySettings.toggle.\(source.localId)")
        SettingsActionRow(title: "Uninstall", role: .destructive) { confirmingUninstall = true }
            .accessibilityIdentifier("repositorySettings.uninstall.\(source.localId)")
    }
}

private extension BundleUpdateStatus {
    var canReview: Bool { kind == "pending" || kind == "failed" }
}

private struct UpdateStatusRows: View {
    let statuses: [BundleUpdateStatus]
    let review: (BundleUpdateStatus) -> Void

    var body: some View {
        ForEach(statuses, id: \.bundleId) { status in
            Text(RepositorySettingsViewModel.updateStatusCopy(status))
                .foregroundStyle(Ink.primary)
            if status.canReview {
                SettingsActionRow(title: RepositorySettingsViewModel.reviewUpdateTitle) { review(status) }
            }
        }
    }
}

// MARK: - One repository

struct RepositoryPage: View {
    let repositoryID: UUID
    let model: RepositorySettingsViewModel

    var body: some View {
        RepositoryDetailPage(repositoryID: repositoryID, model: model,
                             repositories: model.composition.repositories)
    }
}

private struct RepositoryDetailPage: View {
    let repositoryID: UUID
    @ObservedObject var model: RepositorySettingsViewModel
    @ObservedObject var repositories: RepositoryStore
    @Environment(\.dismiss) private var dismiss

    @State private var confirmingRemoval = false

    private var repository: RepositoryRecord? {
        repositories.repository(repositoryID).flatMap { $0.state == .active ? $0 : nil }
    }

    var body: some View {
        RepositoryMessageList(model: model) {
            if let repository {
                notices(repository)
                sources
                Section {
                    Text(repository.indexURL.absoluteString)
                        .foregroundStyle(Ink.secondary)
                        .textSelection(.enabled)
                        .accessibilityLabel("Repository address: \(repository.indexURL.absoluteString)")
                    SettingsActionRow(title: "Refresh") { model.refreshRepository(repositoryID) }
                    NavigationLink(value: SettingsDestination.repositoryAddress(repositoryID)) {
                        Text("Change address").foregroundStyle(Ink.primary)
                    }
                    .accessibilityIdentifier("repositorySettings.changeAddress")
                } header: {
                    SettingsHeader("Address")
                }
                Section {
                    SettingsActionRow(title: "Remove repository", role: .destructive) { confirmingRemoval = true }
                    .accessibilityIdentifier("repositorySettings.remove")
                }
            }
        }
        .navigationTitle(repository?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: repository == nil) { _, isGone in
            if isGone { dismiss() }
        }
        .alert("Remove \(repository?.name ?? "")?", isPresented: $confirmingRemoval) {
            Button("Remove", role: .destructive) {
                model.run { try model.composition.installer.removeRepository(repositoryID) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(RepositorySettingsViewModel.removeRepositoryCopy(sourceNames: installedNames))
        }
    }

    private var installedNames: [String] {
        repositories.sources(in: repositoryID).filter { $0.state != .uninstalled }.map(\.displayName).sorted()
    }

    @ViewBuilder
    private func notices(_ repository: RepositoryRecord) -> some View {
        ForEach(Array((repository.rotationNotices ?? []).enumerated()), id: \.offset) { _, notice in
            if !notice.acknowledged {
                Section {
                    RepositoryRotationNoticeView(notice: notice) {
                        model.run { try model.composition.installer.acknowledgeKeyRotation(repositoryID) }
                    }
                    // In a row, a button without this style answers a tap anywhere on it.
                    .buttonStyle(.borderless)
                }
            }
        }
        let statuses = repositories.updateStatuses(in: repositoryID)
        if repository.lastAutomaticError != nil || !statuses.isEmpty {
            Section {
                if let error = repository.lastAutomaticError {
                    Text(RepositorySettingsViewModel.updateFailureCopy(error)).foregroundStyle(Ink.primary)
                }
                UpdateStatusRows(statuses: statuses, review: model.reviewUpdate)
            } header: {
                SettingsHeader("Updates")
            }
        }
    }

    private var sources: some View {
        Section {
            ForEach(repositories.sources(in: repositoryID), id: \.qualifiedId) { source in
                if source.state == .uninstalled {
                    installRow(name: source.displayName, localId: source.localId)
                } else {
                    SettingsLink(title: source.displayName, value: source.state == .disabled ? "Off" : "Installed",
                                 destination: .source(source.qualifiedId.rawValue),
                                 identifier: "settings.source.\(source.localId)")
                }
            }
            ForEach(newEntries, id: \.path) { entry in
                if let localId = entry.localId {
                    if let declaration = entry.declaration {
                        installRow(name: declaration.name, localId: localId)
                    } else {
                        SettingsRow(title: localId, value: "Not installable")
                    }
                }
            }
        } header: {
            SettingsHeader("Sources")
        } footer: {
            if model.listedSources(in: repositoryID) == nil {
                SettingsFooter("Refresh to see everything this repository offers.")
            }
        }
    }

    /// Listed Sources this device has never installed from here.
    private var newEntries: [RepositoryListing.Entry] {
        (model.listedSources(in: repositoryID) ?? []).filter { entry in
            guard let localId = entry.localId else { return false }
            return repositories.source(ExtensionInstaller.qualifiedID(repositoryID: repositoryID,
                                                                      localId: localId)) == nil
        }
    }

    private func installRow(name: String, localId: String) -> some View {
        LabeledContent {
            Button("Install") { model.install(localId: localId, from: repositoryID) }
                .buttonStyle(.borderless)
                .foregroundStyle(Ink.seal)
                .accessibilityLabel("Install \(name)")
                .accessibilityIdentifier("repositorySettings.install.\(localId)")
        } label: {
            Text(name).foregroundStyle(Ink.primary)
        }
    }
}

// MARK: - A repository's address

/// Adds a repository, or moves an existing one to a new address.
struct RepositoryAddressPage: View {
    @ObservedObject var model: RepositorySettingsViewModel
    /// `nil` to add a repository.
    let repositoryID: UUID?
    let onSaved: (UUID) -> Void
    @State private var address = ""
    @Environment(\.linkedRepositoryAddress) private var linkedAddress
    /// A keyboard left up would hide the trust sheet's result behind it.
    @FocusState private var isFocused: Bool

    var body: some View {
        RepositoryMessageList(model: model) {
            Section {
                TextField("Repository address", text: $address,
                          prompt: Text(verbatim: "https://example.org/index.json").foregroundStyle(Ink.tertiary))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .submitLabel(.done)
                    .focused($isFocused)
                    .onSubmit(save)
                    .accessibilityLabel("Repository address")
                    .accessibilityIdentifier("repositorySettings.url")
                SettingsActionRow(title: repositoryID == nil ? "Add repository" : "Save address", action: save)
                    .accessibilityIdentifier("repositorySettings.add")
            } footer: {
                SettingsFooter(repositoryID == nil
                    ? "A repository lists sources you can install. Etoki has not reviewed them."
                    : "Use this when the same repository has moved. Your sources stay installed.")
            }
        }
        .navigationTitle(repositoryID == nil ? "Add a repository" : "Change address")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard address.isEmpty, let repositoryID else { return }
            address = model.composition.repositories.repository(repositoryID)?.indexURL.absoluteString ?? ""
        }
        // `initial`: the link usually opens this page, but it may already be open.
        .onChange(of: linkedAddress.wrappedValue, initial: true) { _, linked in
            guard repositoryID == nil, let linked else { return }
            address = linked
            linkedAddress.wrappedValue = nil
        }
        .onChange(of: model.savedRepositoryID) { _, id in
            if let id { onSaved(id) }
        }
    }

    private func save() {
        isFocused = false
        if let repositoryID {
            model.changeRepositoryURL(repositoryID, to: address)
        } else {
            model.addRepository(address)
        }
    }
}

/// A page whose actions can fail. The result goes at the top and scrolls into view, because
/// the row that caused it may be anywhere in the list.
private struct RepositoryMessageList<Content: View>: View {
    @ObservedObject var model: RepositorySettingsViewModel
    @ViewBuilder let content: Content
    private let messageID = "repositoryMessage"

    var body: some View {
        ScrollViewReader { proxy in
            SettingsList {
                if model.errorMessage != nil || model.statusMessage != nil {
                    Section {
                        if let error = model.errorMessage {
                            Text(error)
                                .foregroundStyle(Ink.primary)
                                .accessibilityIdentifier("repositorySettings.error")
                        }
                        if let status = model.statusMessage {
                            Text(status).foregroundStyle(Ink.primary)
                        }
                    }
                    .id(messageID)
                }
                content
            }
            .onChange(of: model.errorMessage) { _, message in show(message, with: proxy) }
            .onChange(of: model.statusMessage) { _, message in show(message, with: proxy) }
        }
        // A message belongs to the page it happened on.
        .onAppear { model.clearMessages() }
    }

    private func show(_ message: String?, with proxy: ScrollViewProxy) {
        guard let message else { return }
        withAnimation { proxy.scrollTo(messageID, anchor: .top) }
        AccessibilityNotification.Announcement(message).post()
    }
}

// MARK: - Preferred source

/// The fulfillment preference (ADR-0004 Amendment 1), which is **not** the browse source.
/// Browsing is "whose feed am I looking at"; this is "when several sources have the same
/// manga, whose scans do I want".
struct PreferredSourcePage: View {
    static let automaticTitle = "Best available"
    @AppStorage(RepositorySettingsViewModel.showAdultSourcesKey) private var showAdultSources = false
    @EnvironmentObject private var registry: SourceRegistry
    @EnvironmentObject private var preferences: SourcePreferenceStore

    var body: some View {
        SettingsList {
            Section {
                // Automatic is a real row rather than an absent selection. Without it there is
                // no way back once a source is picked, and the default would be
                // indistinguishable from a deliberate choice.
                SettingsChoiceRow(title: Self.automaticTitle, subtitle: "The first installed source wins ties",
                                  isSelected: preferences.primarySourceId == nil,
                                  identifier: "preferredSource.No preference") {
                    preferences.primarySourceId = nil
                }
                ForEach(registry.visibleSources(includeAdult: showAdultSources), id: \.id) { source in
                    SettingsChoiceRow(title: source.name,
                                      isSelected: preferences.primarySourceId == source.id,
                                      identifier: "preferredSource.\(source.name)") {
                        preferences.primarySourceId = source.id
                    }
                }
            } footer: {
                SettingsFooter("When several sources carry the same manga, read it from this one. "
                               + "It only settles ties: a source with more chapters still wins.")
            }
        }
        .navigationTitle("Preferred source")
        .navigationBarTitleDisplayMode(.inline)
    }
}
