//
//  SettingsView.swift
//  Etoki
//

import SwiftUI
import UserNotifications
import UniformTypeIdentifiers

struct SettingsView: View {
    @AppStorage(appearanceStorageKey) private var appearanceRaw = AppearanceMode.system.rawValue
    @AppStorage(RepositorySettingsViewModel.showAdultSourcesKey) private var showAdultSources = false
    @AppStorage(RepositorySettingsViewModel.declaredAgeKey) private var declaredAge = false
    @AppStorage(UpdateNotifier.notificationsEnabledKey) private var notificationsEnabled = true
    /// The graph's registry, not the singleton — the same object the services resolve
    /// through. See `MangaDetailView` for what reading the wrong one costs.
    @EnvironmentObject private var registry: SourceRegistry
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var works: WorkStore
    @EnvironmentObject private var updates: UpdateStateStore
    @EnvironmentObject private var readingModes: ReadingModeStore
    @Environment(\.extensionComposition) private var extensionComposition
    @Environment(\.serverSettings) private var serverSettings
    @Environment(\.listingCountCache) private var listingCountCache
    @Environment(\.extensionStorageError) private var extensionStorageError
    @Environment(\.openURL) private var openURL
    @State private var showingCollectionsSheet = false
    @State private var notificationSummary = NotificationAuthorizationSummary.notRequested
    @State private var showingLocalImporter = false
    @State private var localItemCount = 0
    @State private var localDiskBytes = 0
    @EnvironmentObject private var localImporter: LocalImportViewModel
    @EnvironmentObject private var analytics: AnalyticsRecorder

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Gutter.section) {

                    VStack(alignment: .leading, spacing: 14) {
                        InkSectionHeader("Library", eyebrow: "Organization")
                        Button {
                            showingCollectionsSheet = true
                        } label: {
                            HStack {
                                Text("Manage Collections")
                                    .font(.subheadline)
                                    .foregroundStyle(Ink.primary)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(Ink.tertiary)
                            }
                            .padding(.horizontal, Gutter.page)
                            .padding(.vertical, 15)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Ink.surface))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Ink.hairline, lineWidth: 1))
                        .padding(.horizontal, Gutter.page)
                        Button { showingLocalImporter = true } label: {
                            HStack {
                                Label("Local library", systemImage: "externaldrive")
                                    .foregroundStyle(Ink.primary)
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text("Import files")
                                        .foregroundStyle(Ink.seal)
                                    Text(localUsageText)
                                        .font(.caption)
                                        .foregroundStyle(Ink.secondary)
                                }
                            }
                            .padding(.horizontal, Gutter.page)
                            .padding(.vertical, 15)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Ink.surface))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Ink.hairline, lineWidth: 1))
                        .padding(.horizontal, Gutter.page)
                        LocalFolderSection()
                        Text("Imported files are deleted with the app.")
                            .font(.footnote)
                            .foregroundStyle(Ink.tertiary)
                            .padding(.horizontal, Gutter.page)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        InkSectionHeader("Appearance", eyebrow: "Theme")
                        AppearancePicker(selection: $appearanceRaw)
                            .padding(.horizontal, Gutter.page)
                        Text("Follows your device by default. Choose Light or Dark to pin it.")
                            .font(.footnote)
                            .foregroundStyle(Ink.tertiary)
                            .padding(.horizontal, Gutter.page)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        InkSectionHeader("Reader", eyebrow: "Reading")
                        Picker("Default reading mode", selection: $readingModes.defaultMode) {
                            ForEach(ReadingMode.allCases) { m in
                                Label(m.label, systemImage: m.symbol).tag(m)
                            }
                        }
                        .accessibilityIdentifier("defaultReadingModePicker")
                        .onChange(of: readingModes.defaultMode) { _, mode in
                            analytics.settingChanged(.readingModeDefault,
                                                      .readingMode(ReaderModeKind(mode)))
                        }
                        .padding(.horizontal, Gutter.page)
                        Text("Titles you've set a mode for in the reader keep it.")
                            .font(.footnote)
                            .foregroundStyle(Ink.tertiary)
                            .padding(.horizontal, Gutter.page)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        InkSectionHeader("Updates", eyebrow: "Library")
                        VStack(spacing: 0) {
                            aboutRow("In-app", inAppUpdateStatus)
                            Divider().overlay(Ink.hairline).padding(.leading, Gutter.page)
                            aboutRow("System notifications", notificationStatusText)
                            Divider().overlay(Ink.hairline).padding(.leading, Gutter.page)
                            Toggle("Notify about new chapters", isOn: $notificationsEnabled)
                                .font(.subheadline)
                                .tint(Ink.seal)
                                .padding(.horizontal, Gutter.page)
                                .frame(minHeight: 50)
                                .onChange(of: notificationsEnabled) { _, enabled in
                                    analytics.settingChanged(.notifications, .on(enabled))
                                    if enabled { Task { await requestNotificationsIfNeeded() } }
                                }
                            if effectiveNotificationSummary == .unavailable {
                                Divider().overlay(Ink.hairline).padding(.leading, Gutter.page)
                                Button("Open System Settings", systemImage: "gear", action: openSystemSettings)
                                    .font(.subheadline)
                                    .foregroundStyle(Ink.seal)
                                    .padding(.horizontal, Gutter.page)
                                    .frame(minHeight: 50)
                            }
                        }
                        .background(RoundedRectangle(cornerRadius: 14).fill(Ink.surface))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Ink.hairline, lineWidth: 1))
                        .padding(.horizontal, Gutter.page)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        InkSectionHeader("Sources", eyebrow: "Content")
                        // Labelled because there are now two lists of source names in this
                        // section. Leaving the first one bare made it the ambiguous one the
                        // moment the second gained a heading.
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Browse source")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Ink.primary)
                            Text("Which source Home and Search show.")
                                .font(.footnote)
                                .foregroundStyle(Ink.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Gutter.page)

                        VStack(spacing: 0) {
                            let visible = registry.visibleSources(includeAdult: showAdultSources)
                            ForEach(Array(visible.enumerated()), id: \.element.id) { idx, source in
                                if idx > 0 {
                                    Divider().overlay(Ink.hairline).padding(.leading, Gutter.page)
                                }
                                let isActive = source.id == registry.activeSourceID
                                Button {
                                    registry.activeSourceID = source.id
                                } label: {
                                    HStack {
                                        Text(source.name)
                                            .font(.subheadline)
                                            .foregroundStyle(Ink.primary)
                                        Spacer()
                                        if isActive {
                                            Image(systemName: "checkmark").foregroundStyle(Ink.seal)
                                        }
                                    }
                                    .contentShape(Rectangle())
                                    .padding(.horizontal, Gutter.page)
                                    .padding(.vertical, 15)
                                }
                                .buttonStyle(.plain)
                                // Same treatment as the preferred-source rows below, which
                                // had it from the start. Left bare, this row reads as a name
                                // and a stray checkmark — and the checkmark is the half
                                // carrying which source you are actually browsing.
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(source.name)
                                // Namespaced for the same reason the list below is: two lists
                                // of the same source names, and a bare name matches whichever
                                // comes first.
                                .accessibilityIdentifier("browseSource.\(source.name)")
                                .accessibilityAddTraits(isActive ? [.isSelected, .isButton] : .isButton)
                            }
                        }
                        .background(RoundedRectangle(cornerRadius: 14).fill(Ink.surface))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Ink.hairline, lineWidth: 1))
                        .padding(.horizontal, Gutter.page)

                        // Hidden when nothing is registered for it to gate — a switch that
                        // changes nothing invites a hunt for the behaviour it is supposed to
                        // control. The stored preference is left alone, so this reappears
                        // with its previous value if an adult source is ever registered.
                        // The switch filters adult titles, and hides whole Sources only when
                        // they are adult throughout. See ADR-0022 Amendment 6.
                        if RepositorySettingsViewModel.shouldShowAdultSourcesToggle(
                            isConfirmed: declaredAge, hasRegisteredAdultSource: registry.hasAdultSource) {
                            Toggle("Show adult content", isOn: $showAdultSources)
                                .font(.subheadline)
                                .tint(Ink.seal)
                                .padding(.horizontal, Gutter.page)
                                .onChange(of: showAdultSources) { _, newValue in
                                    analytics.settingChanged(.showAdult, .on(newValue))
                                    registry.enforceAdultGating(includeAdult: newValue)
                                    RepositorySettingsViewModel.setAdultSourcesVisible(
                                        newValue, defaults: .standard)
                                    declaredAge = UserDefaults.standard.bool(
                                        forKey: RepositorySettingsViewModel.declaredAgeKey)
                                }
                        }

                        PreferredSourcePicker(sources: registry.visibleSources(
                            includeAdult: showAdultSources))
                    }

                    if let serverSettings { ServerSettingsSection(model: serverSettings) }

                    if let extensionComposition {
                        RepositorySettingsSection(composition: extensionComposition,
                                                  listingCounts: listingCountCache)
                    } else if let extensionStorageError {
                        Text(extensionStorageError)
                            .font(.footnote)
                            .foregroundStyle(Ink.secondary)
                            .padding(.horizontal, Gutter.page)
                            .accessibilityIdentifier("repositorySettings.storeUnreadable")
                    }

                    MALAccountSettingsView()

                    AnalyticsSettingsSection()

                    VStack(alignment: .leading, spacing: 14) {
                        InkSectionHeader("About", eyebrow: "Info")
                        VStack(spacing: 0) {
                            if !registry.browsableSourceNames.isEmpty {
                                aboutRow("Sources", registry.browsableSourceNames.joined(separator: " · "))
                                Divider().overlay(Ink.hairline).padding(.leading, Gutter.page)
                            }
                            aboutRow("Version", Self.versionText(info: Bundle.main.infoDictionary))
                            Divider().overlay(Ink.hairline).padding(.leading, Gutter.page)
                            ReportProblemButton(report: ProblemReport(
                                source: nil, appVersion: Self.versionText(info: Bundle.main.infoDictionary))) {
                                Text("Report a problem")
                                    .font(.subheadline)
                                    .foregroundStyle(Ink.primary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, Gutter.page)
                                    .padding(.vertical, 15)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("settings.reportProblem")
                            Divider().overlay(Ink.hairline).padding(.leading, Gutter.page)
                            NavigationLink {
                                AcknowledgementsView()
                            } label: {
                                HStack {
                                    Text("Acknowledgements")
                                        .font(.subheadline)
                                        .foregroundStyle(Ink.primary)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundStyle(Ink.tertiary)
                                        .accessibilityHidden(true)
                                }
                                .padding(.horizontal, Gutter.page)
                                .padding(.vertical, 15)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("settings.acknowledgements")
                        }
                        .background(RoundedRectangle(cornerRadius: 14).fill(Ink.surface))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Ink.hairline, lineWidth: 1))
                        .padding(.horizontal, Gutter.page)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 40)
            }
            .background(Ink.background)
            .navigationTitle("Settings")
            .task { await refreshNotificationSummary() }
            .sheet(isPresented: $showingCollectionsSheet) {
                CollectionManagementView()
            }
            .fileImporter(isPresented: $showingLocalImporter,
                          allowedContentTypes: LocalImportViewModel.allowedContentTypes,
                          allowsMultipleSelection: true) { result in
                if case .success(let urls) = result { localImporter.importFiles(urls) }
            }
            .task(id: library.items) { await refreshLocalUsage() }
        }
    }

    /// "1.0 (3)": the App Store version, then the build.
    static func versionText(info: [String: Any]?) -> String {
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        guard let build = info?["CFBundleVersion"] as? String else { return version }
        return "\(version) (\(build))"
    }

    private func aboutRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(Ink.primary)
            Spacer()
            Text(value)
                .font(.inkMono(12, weight: .medium))
                .foregroundStyle(Ink.secondary)
        }
        .padding(.horizontal, Gutter.page)
        .padding(.vertical, 15)
    }

    private func refreshLocalUsage() async {
        guard let local = registry.source(id: LocalSource.sourceID) as? LocalSource else { return }
        let usage = await local.store.usage()
        localItemCount = usage.count
        localDiskBytes = usage.bytes
    }

    private var localUsageText: String {
        let count = localItemCount == 1 ? "1 item" : "\(localItemCount) items"
        let size = ByteCountFormatter.string(fromByteCount: Int64(localDiskBytes), countStyle: .file)
        return "\(count) · \(size)"
    }

    private var inAppUpdateStatus: String {
        let summaries = LibraryUpdatesPresentation.summaries(
            works: works, library: library, history: history, updates: updates)
        guard !library.items.isEmpty else { return "No saved titles" }
        guard summaries.contains(where: { $0.freshness != .notChecked }) else { return "Not checked yet" }
        let count = summaries.count(where: { $0.newlyDiscoveredCount > 0 })
        return count == 1 ? "1 title with updates" : "\(count) titles with updates"
    }

    private var notificationStatusText: String {
        switch effectiveNotificationSummary {
        case .notRequested: "Not requested"
        case .enabled: "Allowed"
        case .unavailable: "Unavailable"
        }
    }

    private func refreshNotificationSummary() async {
        if let fixtureSummary = Self.uiTestNotificationSummary {
            notificationSummary = fixtureSummary
            return
        }
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        switch status {
        case .authorized, .provisional, .ephemeral:
            notificationSummary = .enabled
        case .notDetermined:
            notificationSummary = .notRequested
        default:
            notificationSummary = .unavailable
        }
    }

    private var effectiveNotificationSummary: NotificationAuthorizationSummary {
        Self.uiTestNotificationSummary ?? notificationSummary
    }

    private static var uiTestNotificationSummary: NotificationAuthorizationSummary? {
#if DEBUG
        ProcessInfo.processInfo.arguments.contains("-uitest-updates-state") ? .notRequested : nil
#else
        nil
#endif
    }

    private func requestNotificationsIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        if await center.notificationSettings().authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .badge, .sound])
        }
        await refreshNotificationSummary()
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }
}

private struct RepositorySettingsSection: View {
    @AppStorage("settings.automaticSourceUpdates") private var automaticUpdates = true
    @StateObject private var model: RepositorySettingsViewModel
    @ObservedObject private var repositories: RepositoryStore
    @State private var repositoryURL = ""
    /// Add's result and any error render below the field, so a keyboard left up hides them.
    @FocusState private var urlFieldFocused: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(composition: AppComposition.ExtensionComposition, listingCounts: ListingCountCache) {
        _model = StateObject(wrappedValue: RepositorySettingsViewModel(composition: composition,
                                                                       listingCounts: listingCounts))
        _repositories = ObservedObject(wrappedValue: composition.repositories)
    }

    @ViewBuilder
    private func actionRow<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8, content: content)
                .buttonStyle(RepositoryAccessibilityButtonStyle())
        } else {
            HStack(content: content)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            InkSectionHeader("Repositories", eyebrow: "Extensions")
            Toggle(RepositorySettingsViewModel.automaticUpdatesTitle, isOn: $automaticUpdates)
                .padding(.horizontal, Gutter.page)
                .accessibilityIdentifier("repositorySettings.automaticUpdates")
            HStack {
                TextField("https://example.org/index.json", text: $repositoryURL)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    .focused($urlFieldFocused)
                    .accessibilityIdentifier("repositorySettings.url")
                Button("Add") {
                    urlFieldFocused = false
                    model.addRepository(repositoryURL)
                }
                    .accessibilityIdentifier("repositorySettings.add")
            }
            .padding(.horizontal, Gutter.page)

            if model.storeUnreadable {
                Text("Installed Sources could not be read. Nothing was removed.")
                    .font(.footnote).foregroundStyle(Ink.secondary)
                    .accessibilityIdentifier("repositorySettings.storeUnreadable")
            }
            ForEach(repositories.repositories.filter { $0.state == .active }) { repository in
                VStack(alignment: .leading, spacing: 8) {
                    Text(repository.name).font(.subheadline.weight(.semibold))
                    Text(repository.indexURL.absoluteString)
                        .font(.caption).foregroundStyle(Ink.secondary)
                    ForEach(Array((repository.rotationNotices ?? []).enumerated()), id: \.offset) { _, notice in
                        if !notice.acknowledged {
                            RepositoryRotationNoticeView(notice: notice) {
                                model.run { try model.composition.installer.acknowledgeKeyRotation(repository.id) }
                            }
                        }
                    }
                    if let error = repository.lastAutomaticError {
                        Text(RepositorySettingsViewModel.updateFailureCopy(error))
                            .font(.caption).foregroundStyle(Ink.secondary)
                    }
                    ForEach((repositories.snapshot.updateStatuses ?? []).filter { $0.repositoryID == repository.id },
                            id: \.bundleId) { status in
                        actionRow {
                            Text(RepositorySettingsViewModel.updateStatusCopy(status))
                                .font(.caption).foregroundStyle(Ink.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            if status.kind == "pending" || status.kind == "failed" {
                                Button { model.reviewUpdate(status) } label: {
                                    Text(RepositorySettingsViewModel.reviewUpdateTitle)
                                        .frame(minWidth: 44, minHeight: 44)
                                }
                            }
                        }
                    }
                    ForEach(repositories.sources(in: repository.id), id: \.qualifiedId) { source in
                        actionRow {
                            VStack(alignment: .leading) {
                                Text(source.displayName)
                                Text(source.state.rawValue).font(.caption).foregroundStyle(Ink.secondary)
                            }
                            if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                            if source.state == .uninstalled {
                                Button("Install") { model.install(localId: source.localId, from: repository.id) }
                            } else {
                                if let declaration = model.composition.installer.registry.declaration(for: source.qualifiedId),
                                   SourceLanguageSetting.pickerVisible(for: declaration.languages),
                                   let effective = model.effectiveLanguage(for: declaration) {
                                    Picker("Language", selection: Binding(
                                        get: { model.effectiveLanguage(for: declaration) ?? effective },
                                        set: { model.setLanguage($0, for: declaration) })) {
                                        ForEach(declaration.languages.tags, id: \.self) { tag in
                                            Text(SourceLanguageSetting.displayName(for: tag)).tag(tag)
                                        }
                                    }
                                    .accessibilityLabel("Language")
                                    .accessibilityIdentifier("repositorySettings.language.\(source.localId)")
                                }
                                if model.canReconnect(source) {
                                    Button("Reconnect prior data") { model.offerMigration(for: source) }
                                }
                                if let offered = model.composition.installer.listings[repository.id]?.availableUpdates[source.bundleId] {
                                    Button("Update") {
                                        model.run {
                                            try await model.composition.installer.updateBundle(
                                                source.bundleId, in: repository.id)
                                        }
                                    }
                                        .accessibilityLabel("Update to version \(offered)")
                                }
                                Button(source.state == .disabled ? "Enable" : "Disable") {
                                    model.run {
                                        if source.state == .disabled {
                                            try model.composition.installer.enable(source.qualifiedId)
                                        } else {
                                            try model.composition.installer.disable(source.qualifiedId)
                                        }
                                    }
                                }
                                Button("Uninstall") { model.run { try model.composition.installer.uninstall(source.qualifiedId) } }
                            }
                        }
                        ReportProblemButton(report: model.problemReport(
                            for: source, appVersion: SettingsView.versionText(info: Bundle.main.infoDictionary))) {
                            Text("Report a problem")
                                .font(.footnote)
                                .foregroundStyle(Ink.seal)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel("Report a problem with \(source.displayName)")
                        .accessibilityIdentifier("repositorySettings.report.\(source.localId)")
                    }
                    ForEach(model.availableSources[repository.id] ?? [], id: \.path) { entry in
                        if let localId = entry.localId,
                           repositories.source(ExtensionInstaller.qualifiedID(repositoryID: repository.id, localId: localId)) == nil {
                            actionRow {
                                Text(entry.declaration?.name ?? localId)
                                if !dynamicTypeSize.isAccessibilitySize { Spacer() }
                                if entry.declaration != nil {
                                    Button("Install") {
                                        model.install(localId: localId, from: repository.id)
                                    }
                                    .accessibilityIdentifier("repositorySettings.install.\(localId)")
                                } else {
                                    Text("Not installable").font(.caption)
                                }
                            }
                        }
                    }
                    actionRow {
                        Button("Refresh") { model.refreshRepository(repository.id) }
                        Button("Change URL") {
                            guard let url = URL(string: repositoryURL), url.scheme?.lowercased() == "https" else {
                                model.errorMessage = "Enter a valid HTTPS repository URL."
                                return
                            }
                            model.run { _ = try await model.composition.installer.changeRepositoryURL(repository.id, to: url) }
                        }
                        Button("Remove") { model.run { try model.composition.installer.removeRepository(repository.id) } }
                    }
                }
                .padding(Gutter.page)
                .background(RoundedRectangle(cornerRadius: 14).fill(Ink.surface))
                .padding(.horizontal, Gutter.page)
            }
            if let error = model.errorMessage {
                Text(error).font(.footnote).foregroundStyle(Ink.secondary)
                    .accessibilityIdentifier("repositorySettings.error")
            }
            if let status = model.statusMessage {
                Text(status).font(.footnote).foregroundStyle(Ink.secondary)
            }
        }
        .task { model.refreshStoreStatus() }
        .onDisappear { model.answerTrust(false) }
        .sheet(item: Binding(get: { model.pendingTrust },
                             set: { if $0 == nil { model.answerTrust(false) } })) { request in
            RepositoryTrustSheet(request: request, answer: model.answerTrust)
        }
        .sheet(item: Binding(get: { model.pendingAcknowledgement },
                             set: { if $0 == nil { model.answerAgeGate(false) } })) { item in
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
                    Button("I am 18 or over") { model.answerAgeGate(true) }
                        .buttonStyle(SealFillButtonStyle())
                        .accessibilityIdentifier("repositorySettings.confirmAge")
                } else {
                    Button(item.acknowledgement.isUpdate ? "Update" : "Install") { model.answerAgeGate(true) }
                        .buttonStyle(SealFillButtonStyle())
                        .accessibilityIdentifier("repositorySettings.continueInstall")
                }
                // The height goes on the label: outside the button it adds space, not a target.
                Button { model.answerAgeGate(false) } label: {
                    Text("Cancel")
                        .font(.subheadline)
                        .foregroundStyle(Ink.secondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
            }.padding(24).presentationDetents([.large])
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

private struct RepositoryAccessibilityButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Ink.seal)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed || !isEnabled ? 0.6 : 1)
    }
}

/// Three seal-highlighted cards: System / Light / Dark. The signature control
/// for the dark-mode feature.
/// The fulfillment preference (ADR-0004 Amendment 1), which is **not** the browse source
/// above it. Browsing is "whose feed am I looking at"; this is "when several sources have
/// the same manga, whose scans do I want". Two lists of source names one after another
/// would be confusing without the caption saying which question each answers.
/// The sheet's one primary action: a full-width vermilion fill, as on the detail page's
/// "Add to Library" (DESIGN.md, Buttons → Primary), so it never reads as equal to Cancel.
struct SealFillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(Color.white)
            .background(RoundedRectangle(cornerRadius: 12).fill(Ink.seal))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

private struct PreferredSourcePicker: View {
    let sources: [MangaSource]
    @EnvironmentObject private var preferences: SourcePreferenceStore

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Preferred source")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Ink.primary)
            Text("When several sources carry the same manga, read it from this one. "
                 + "It only settles ties — a source with more chapters still wins.")
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 0) {
                // "No preference" is a real row rather than an absent selection. Without it
                // there is no way back to the automatic behaviour once a source is picked,
                // and the default would be indistinguishable from a deliberate choice.
                row(title: "No preference", detail: "The first installed source wins ties",
                    isSelected: preferences.primarySourceId == nil) {
                    preferences.primarySourceId = nil
                }
                ForEach(sources, id: \.id) { source in
                    Divider().overlay(Ink.hairline).padding(.leading, Gutter.page)
                    row(title: source.name, detail: nil,
                        isSelected: preferences.primarySourceId == source.id) {
                        preferences.primarySourceId = source.id
                    }
                }
            }
            .background(RoundedRectangle(cornerRadius: 14).fill(Ink.surface))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Ink.hairline, lineWidth: 1))
        }
        .padding(.horizontal, Gutter.page)
        .padding(.top, 6)
    }

    private func row(title: String, detail: String?, isSelected: Bool,
                     select: @escaping () -> Void) -> some View {
        Button(action: select) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline)
                        .foregroundStyle(Ink.primary)
                    if let detail {
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(Ink.secondary)
                    }
                }
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark").foregroundStyle(Ink.seal)
                }
            }
            .contentShape(Rectangle())
            .padding(.horizontal, Gutter.page)
            .padding(.vertical, 15)
        }
        .buttonStyle(.plain)
        // One element, one sentence. Left to itself the row reads as two separate texts
        // plus a bare checkmark, and the checkmark is the half that carries the state.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(detail.map { "\(title), \($0)" } ?? title)
        // Namespaced because Settings shows two lists of source names — the browse source
        // above, this preference below — and a bare name matches the wrong one.
        .accessibilityIdentifier("preferredSource.\(title)")
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}

private struct AppearancePicker: View {
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 10) {
            ForEach(AppearanceMode.allCases) { mode in
                let isSelected = selection == mode.rawValue
                Button {
                    withAnimation(.snappy(duration: 0.2)) { selection = mode.rawValue }
                } label: {
                    VStack(spacing: 10) {
                        Image(systemName: mode.symbol)
                            .font(.system(size: 22, weight: .regular))
                            .foregroundStyle(isSelected ? Ink.seal : Ink.secondary)
                        Text(mode.label)
                            .font(.inkMono(11, weight: .semibold))
                            .tracking(0.5)
                            .foregroundStyle(isSelected ? Ink.primary : Ink.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .fill(isSelected ? Ink.sealSoft : Ink.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(isSelected ? Ink.seal : Ink.hairline,
                                          lineWidth: isSelected ? 1.5 : 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

#Preview {
    let works = WorkStore()
    SettingsView()
        .environmentObject(LibraryStore(works: works))
        .environmentObject(HistoryStore(works: works))
        .environmentObject(works)
        .environmentObject(ReadingModeStore(works: works))
        .environmentObject(LocalImportViewModel())
        .environmentObject(UpdateStateStore(works: works))
}
