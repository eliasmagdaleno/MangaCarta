//
//  SettingsView.swift
//  Etoki
//
//  The Settings root: a short grouped list on an iPhone, and the same groups beside their
//  contents on an iPad. Every page it opens is in `Components/Settings*.swift`.
//

import SwiftUI
import UserNotifications

struct SettingsView: View {
    @Environment(\.extensionComposition) private var extensionComposition
    @Environment(\.listingCountCache) private var listingCountCache

    var body: some View {
        if let extensionComposition {
            RepositorySettingsHost(composition: extensionComposition,
                                   listingCounts: listingCountCache) { SettingsRoot(repositories: $0) }
        } else {
            SettingsRoot(repositories: nil)
        }
    }

    /// "1.0 (3)": the App Store version, then the build.
    static func versionText(info: [String: Any]?) -> String {
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        guard let build = info?["CFBundleVersion"] as? String else { return version }
        return "\(version) (\(build))"
    }

    static var currentVersion: String { versionText(info: Bundle.main.infoDictionary) }
}

private struct SettingsRoot: View {
    let repositories: RepositorySettingsViewModel?
    @State private var path: [SettingsDestination] = []
    @State private var group: SettingsGroup? = .reading
    @State private var columns = NavigationSplitViewVisibility.all
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Two columns leave too little room for the accessibility text sizes.
    private var usesColumns: Bool {
        horizontalSizeClass == .regular && !dynamicTypeSize.isAccessibilitySize
    }

    var body: some View {
        Group {
            if usesColumns { twoColumns } else { oneColumn }
        }
        .tint(Ink.seal)
        // The path outlives a change of layout, so the left column has to follow it.
        .onChange(of: usesColumns) { _, columns in
            guard columns else { return }
            if let first = path.first { group = first.group }
            path.removeAll { $0 == .sources }
        }
    }

    private var oneColumn: some View {
        NavigationStack(path: $path) {
            SettingsList {
                ForEach(SettingsGroup.allCases) { group in
                    SettingsGroupContent(group: group, repositories: repositories, isOnlyGroup: false)
                }
            }
            .navigationTitle("Settings")
            .navigationDestination(for: SettingsDestination.self, destination: page)
        }
    }

    private var twoColumns: some View {
        NavigationSplitView(columnVisibility: $columns) {
            List(SettingsGroup.allCases, selection: $group) { group in
                Text(group.title)
                    .foregroundStyle(Ink.primary)
                    .listRowBackground(
                        RoundedRectangle(cornerRadius: 9)
                            .fill(self.group == group ? Ink.surfaceAlt : Color.clear))
                    .accessibilityIdentifier("settings.group.\(group.rawValue)")
            }
            .scrollContentBackground(.hidden)
            .background(Ink.background)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.large)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            NavigationStack(path: $path) {
                SettingsList {
                    SettingsGroupContent(group: group ?? .reading, repositories: repositories, isOnlyGroup: true)
                }
                .navigationTitle((group ?? .reading).title)
                .navigationBarTitleDisplayMode(.inline)
                .navigationDestination(for: SettingsDestination.self, destination: page)
            }
        }
        .navigationSplitViewStyle(.balanced)
        .background(Ink.background.ignoresSafeArea())
        .onChange(of: group) { _, group in
            if path.first?.group != group { path = [] }
        }
    }

    @ViewBuilder
    private func page(_ destination: SettingsDestination) -> some View {
        switch destination {
        case .backup:
            BackupSettingsPage()
        case .collections:
            CollectionList().navigationTitle("Collections").navigationBarTitleDisplayMode(.inline)
        case .files: LocalFilesSettingsPage()
        case .watchedFolder: LocalFolderSettingsPage()
        case .watchedFolderFiles: LocalFolderFilesView()
        case .myAnimeList: MALAccountSettingsView()
        case .privacy: AnalyticsSettingsPage()
        case .analyticsSent: AnalyticsSentView()
        case .acknowledgements: AcknowledgementsView()
        default: sourcePage(destination)
        }
    }

    @ViewBuilder
    private func sourcePage(_ destination: SettingsDestination) -> some View {
        switch destination {
        case .sources: SourcesSettingsPage(repositories: repositories)
        case .preferredSource: PreferredSourcePage()
        case .source(let id): SourceSettingsPage(sourceID: id, repositories: repositories)
        case .servers: ServerSettingsPage()
        case .server(let id): ServerPage(serverID: id)
        default:
            if let repositories { repositoryPage(destination, model: repositories) }
        }
    }

    @ViewBuilder
    private func repositoryPage(_ destination: SettingsDestination, model: RepositorySettingsViewModel) -> some View {
        switch destination {
        case .addRepository:
            RepositoryAddressPage(model: model, repositoryID: nil) { id in
                if path.last == destination { path[path.count - 1] = .repository(id) }
            }
        case .repository(let id): RepositoryPage(repositoryID: id, model: model)
        case .repositoryAddress(let id):
            RepositoryAddressPage(model: model, repositoryID: id) { _ in
                if path.last == destination { path.removeLast() }
            }
        default: EmptyView()
        }
    }
}

/// One group's sections. `isOnlyGroup` is the iPad's right column, where the navigation title
/// already names the group and there is room to list the sources without another page.
private struct SettingsGroupContent: View {
    let group: SettingsGroup
    let repositories: RepositorySettingsViewModel?
    let isOnlyGroup: Bool

    var body: some View {
        switch group {
        case .reading: ReadingSettingsSection(header: header)
        case .library: LibrarySettingsSection(header: header)
        case .sources:
            SourcesSettingsSection(repositories: repositories, header: header, linksToSources: !isOnlyGroup)
            if isOnlyGroup { SourceListSections(repositories: repositories) }
        case .updates: UpdatesSettingsSection(header: header)
        case .about: AboutSettingsSection(header: header)
        }
    }

    private var header: String? { isOnlyGroup ? nil : group.title }
}

private struct ReadingSettingsSection: View {
    let header: String?
    @AppStorage(appearanceStorageKey) private var appearanceRaw = AppearanceMode.system.rawValue
    @AppStorage(ReaderSettingsKey.keepScreenOn) private var keepScreenOn = true
    @AppStorage(ReaderSettingsKey.tapSidesToTurn) private var tapSidesToTurn = false
    @AppStorage(ReaderSettingsKey.background) private var background = ReaderBackground.paper
    @AppStorage(ReaderSettingsKey.dimPages) private var dimPages = false
    @AppStorage(ReaderSettingsKey.twoPages) private var twoPages = false
    @AppStorage(ReaderSettingsKey.firstPageAlone) private var firstPageAlone = true
    @AppStorage(ReaderSettingsKey.cropBorders) private var cropBorders = false
    @EnvironmentObject private var readingModes: ReadingModeStore
    @EnvironmentObject private var analytics: AnalyticsRecorder

    var body: some View {
        Section {
            Picker(selection: $appearanceRaw) {
                ForEach(AppearanceMode.allCases) { Text($0.label).tag($0.rawValue) }
            } label: {
                Text("Appearance").foregroundStyle(Ink.primary)
            }
            .tint(Ink.secondary)
            .accessibilityIdentifier("appearancePicker")
            Picker(selection: $readingModes.defaultMode) {
                ForEach(ReadingMode.allCases) { Text($0.label).tag($0) }
            } label: {
                Text("Default reading mode").foregroundStyle(Ink.primary)
            }
            .tint(Ink.secondary)
            .accessibilityIdentifier("defaultReadingModePicker")
            .onChange(of: readingModes.defaultMode) { _, mode in
                analytics.settingChanged(.readingModeDefault, .readingMode(ReaderModeKind(mode)))
            }
        } header: {
            if let header { SettingsHeader(header) }
        } footer: {
            SettingsFooter("Titles you've set a mode for in the reader keep it.")
        }
        Section {
            SettingsToggle(title: "Tap the sides to turn pages", isOn: $tapSidesToTurn)
                .accessibilityIdentifier("tapSidesToggle")
            SettingsToggle(title: "Two pages in landscape", isOn: $twoPages)
                .accessibilityIdentifier("twoPagesToggle")
            if twoPages {
                SettingsToggle(title: "First page on its own", isOn: $firstPageAlone)
            }
            SettingsToggle(title: "Crop empty borders", isOn: $cropBorders)
                .accessibilityIdentifier("cropBordersToggle")
            Picker(selection: $background) {
                ForEach(ReaderBackground.allCases) { Text($0.label).tag($0) }
            } label: {
                Text("Page background").foregroundStyle(Ink.primary)
            }
            .tint(Ink.secondary)
            .accessibilityIdentifier("readerBackgroundPicker")
            SettingsToggle(title: "Dim pages", isOn: $dimPages)
            SettingsToggle(title: "Keep the screen on while reading", isOn: $keepScreenOn)
        } footer: {
            SettingsFooter("""
                Side taps, two pages and cropping work in the paged modes. A tap in the middle still shows and hides the controls. \
                Cropping leaves out blank margins around a single page. It does not apply to PDFs.
                """)
        }
    }
}

private struct UpdatesSettingsSection: View {
    let header: String?
    @AppStorage(UpdateNotifier.notificationsEnabledKey) private var notificationsEnabled = true
    @State private var areNotificationsBlocked = false
    @EnvironmentObject private var account: MALAccountStore
    @EnvironmentObject private var analytics: AnalyticsRecorder
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Section {
            SettingsToggle(title: "Notify about new chapters", isOn: $notificationsEnabled)
                .task { await refreshAuthorization() }
                .onChange(of: scenePhase) { _, phase in
                    // The reader may be coming back from iOS Settings.
                    if phase == .active { Task { await refreshAuthorization() } }
                }
                .onChange(of: notificationsEnabled) { _, enabled in
                    analytics.settingChanged(.notifications, .on(enabled))
                    if enabled { Task { await requestAuthorizationIfNeeded() } }
                }
            if areNotificationsBlocked {
                SettingsActionRow(title: "Open System Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
            SettingsLink(title: "MyAnimeList", value: accountStatus,
                         destination: .myAnimeList, identifier: "settings.myAnimeList")
        } header: {
            if let header { SettingsHeader(header) }
        } footer: {
            if areNotificationsBlocked {
                SettingsFooter("Notifications are turned off for Etoki in iOS Settings.")
            }
        }
    }

    private var accountStatus: String {
        switch MALAccountPresentation.make(state: account.state, summary: account.syncSummary,
                                           toggles: account.syncToggles).section {
        case .signedOut: return "Not signed in"
        case .authorizing: return "Signing in"
        case .signedIn: return "Signed in"
        case .reauthorizationRequired: return "Sign in again"
        }
    }

    private func refreshAuthorization() async {
#if DEBUG
        // The update fixtures never depend on this simulator's real permission.
        if ProcessInfo.processInfo.arguments.contains("-uitest-updates-state") { return }
#endif
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        areNotificationsBlocked = status == .denied
    }

    private func requestAuthorizationIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        if await center.notificationSettings().authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .badge, .sound])
        }
        await refreshAuthorization()
    }
}

private struct AboutSettingsSection: View {
    let header: String?

    var body: some View {
        Section {
            SettingsLink(title: "Privacy and usage sharing", destination: .privacy, identifier: "settings.privacy")
            ReportProblemButton(report: ProblemReport(source: nil, appVersion: SettingsView.currentVersion)) {
                Text("Report a problem")
                    .foregroundStyle(Ink.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("settings.reportProblem")
            SettingsLink(title: "Acknowledgements", destination: .acknowledgements,
                         identifier: "settings.acknowledgements")
            SettingsRow(title: "Version", value: SettingsView.currentVersion)
        } header: {
            if let header { SettingsHeader(header) }
        }
    }
}
