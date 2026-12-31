//
//  ContentView.swift
//  Etoki
//
//  Created by Elias Magdaleno on 5/31/24.
//

import SwiftUI

enum AppTab: Equatable, Hashable, Identifiable {
    case home
    case bookmarks
    case history
    case search
    case settings

    var id: Self { self }
}

private struct SelectAppTabKey: EnvironmentKey {
    static let defaultValue: (AppTab) -> Void = { _ in }
}

extension EnvironmentValues {
    var selectAppTab: (AppTab) -> Void {
        get { self[SelectAppTabKey.self] }
        set { self[SelectAppTabKey.self] = newValue }
    }
}

private struct SettingsRequestKey: EnvironmentKey {
    static let defaultValue: Binding<SettingsDestination?> = .constant(nil)
}

private struct LinkedRepositoryAddressKey: EnvironmentKey {
    static let defaultValue: Binding<String?> = .constant(nil)
}

private struct OpenAddRepositoryKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    /// A page another tab asked Settings to open. Settings clears it once shown.
    var settingsRequest: Binding<SettingsDestination?> {
        get { self[SettingsRequestKey.self] }
        set { self[SettingsRequestKey.self] = newValue }
    }
    /// The address a tapped link carried. "Add a repository" fills it in and clears it.
    var linkedRepositoryAddress: Binding<String?> {
        get { self[LinkedRepositoryAddressKey.self] }
        set { self[LinkedRepositoryAddressKey.self] = newValue }
    }
    /// Opens Settings on "Add a repository".
    var openAddRepository: () -> Void {
        get { self[OpenAddRepositoryKey.self] }
        set { self[OpenAddRepositoryKey.self] = newValue }
    }
}

struct ContentView: View {
    @State private var selectedTab: AppTab = Self.initialTab
    @State private var settingsRequest: SettingsDestination?
    @State private var linkedRepositoryAddress: String?
    @State private var routedWidgetFixture = false
    @EnvironmentObject private var localImporter: LocalImportViewModel
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @EnvironmentObject private var workNavigator: WorkNavigator
    @EnvironmentObject private var works: WorkStore
    @EnvironmentObject private var library: LibraryStore

    private static var initialTab: AppTab {
#if DEBUG
        return LibraryMigrateUITestFixture.isRequested ? .bookmarks : .home
#else
        return .home
#endif
    }

    var body: some View {
        Group {
            if #available(iOS 18.0, *) {
                TabView(selection: $selectedTab) {
                    HomeView()
                        .tabItem {
                            Label("Home", systemImage: "house")
                        }
                        .tag(AppTab.home)
                    BookmarksView(opensNotifiedWorks: true)
                        .tabItem {
                            Label("Library", systemImage: "books.vertical")
                        }
                        .tag(AppTab.bookmarks)
                    HistoryView()
                        .tabItem {
                            Label("History", systemImage: "clock.arrow.circlepath")
                        }
                        .tag(AppTab.history)
                    SearchView()
                        .tabItem {
                            Label("Search", systemImage: "magnifyingglass")
                        }
                        .tag(AppTab.search)
                    SettingsView()
                        .tabItem {
                            Label("Settings", systemImage: "gear")
                        }
                        .tag(AppTab.settings)
                }
                .tabViewStyle(.sidebarAdaptable)
            } else {
                TabView(selection: $selectedTab) {
                    HomeView()
                        .tabItem {
                            Label("Home", systemImage: "house")
                        }
                        .tag(AppTab.home)
                    BookmarksView(opensNotifiedWorks: true)
                        .tabItem {
                            Label("Library", systemImage: "books.vertical")
                        }
                        .tag(AppTab.bookmarks)
                    HistoryView()
                        .tabItem {
                            Label("History", systemImage: "clock.arrow.circlepath")
                        }
                        .tag(AppTab.history)
                    SearchView()
                        .tabItem {
                            Label("Search", systemImage: "magnifyingglass")
                        }
                        .tag(AppTab.search)
                    SettingsView()
                        .tabItem {
                            Label("Settings", systemImage: "gear")
                        }
                        .tag(AppTab.settings)
                }
                .tabViewStyle(.automatic)
            }
        }
        .environment(\.selectAppTab) { selectedTab = $0 }
        .environment(\.settingsRequest, $settingsRequest)
        .environment(\.linkedRepositoryAddress, $linkedRepositoryAddress)
        .environment(\.openAddRepository) { openAddRepository() }
        // A tapped new-chapter notification opens Updates, focused on its Work, from the
        // Library tab (#343; Updates spec owner decision 2).
        // `onReceive` also sees a request made before this view existed (a cold launch).
        .onReceive(workNavigator.$request) { request in
            if request != nil { selectedTab = .bookmarks }
        }
        // At the bottom on an iPad: its tabs are at the top, and an import must not cover them.
        .overlay(alignment: horizontalSizeClass == .regular ? .bottom : .top) {
            LocalImportBanner(model: localImporter, onCancel: localImporter.cancel)
                .padding(.vertical, 8)
        }
        .onOpenURL { url in
            // Never the URL itself: it can carry a file name or a Work id.
            NavigationDiagnostics.note("root openURL received isFile=\(url.isFileURL) tab=\(selectedTab)")
            if RepositoryLink.isRepositoryLink(url) {
                if let address = RepositoryLink.address(from: url) { openAddRepository(address.absoluteString) }
                return
            }
            let isWidgetLink = routeWidgetURL(url)
            NavigationDiagnostics.note("root openURL routed widget=\(isWidgetLink) tab=\(selectedTab)")
            if !isWidgetLink { localImporter.importOpenedURL(url) }
        }
        .onAppear { NavigationDiagnostics.note("root appear tab=\(selectedTab)") }
        .onChange(of: selectedTab) { old, new in
            NavigationDiagnostics.note("root tab \(old) -> \(new)")
        }
        .task {
            #if DEBUG
            guard UpdatesUITestFixture.state == .widgetLink, !routedWidgetFixture else { return }
            routedWidgetFixture = true
            let arguments = ProcessInfo.processInfo.arguments
            let kind = arguments.firstIndex(of: "-uitest-widget-destination").flatMap {
                arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil
            } ?? "work"
            @MainActor func savedWork(_ mangaId: String) -> UUID? {
                library.items.first { $0.id == mangaId }.flatMap {
                    works.workId(for: ListingKey(sourceId: $0.sourceId ?? LegacySourceID.unattributed, mangaId: $0.id))
                }?.raw
            }
            let id = savedWork("update-fixture") ?? UUID()
            let link: WidgetDeepLink
            switch kind {
            case "updates": link = .updates(id)
            case "library": link = .library
            case "unknown": link = .work(UUID())
            case "none": return // The test opens its own URL, which relaunches with these arguments.
            default: link = .work(id)
            }
            _ = routeWidgetURL(link.url)
            // A second title's link while the first one's page is still open.
            // Late enough for a slow CI machine to look at the first page before it goes.
            guard kind == "two-works", let second = savedWork("failing-fixture") else { return }
            try? await Task.sleep(for: .seconds(12))
            _ = routeWidgetURL(WidgetDeepLink.work(second).url)
            #endif
        }
        // The root presents challenges unless a sheet of ours that searches Sources is up;
        // that sheet presents them itself (`ChallengeSheets`).
        .challengeSheets(nested: false)
    }

    private func openAddRepository(_ address: String? = nil) {
        linkedRepositoryAddress = address
        settingsRequest = .addRepository
        selectedTab = .settings
    }

    private func routeWidgetURL(_ url: URL) -> Bool {
        WidgetLinkRouter.route(url, works: works, library: library, navigator: workNavigator) {
            selectedTab = .bookmarks
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(WorkNavigator())
}
