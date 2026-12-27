//
//  SettingsLibraryPages.swift
//  Etoki
//
//  Settings > Library: collections, imported files and the watched folder.
//

import SwiftUI

struct LibrarySettingsSection: View {
    let header: String?
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var folders: LocalFolderCoordinator
    @EnvironmentObject private var registry: SourceRegistry
    @EnvironmentObject private var downloads: DownloadCenter
    @State private var usage = LocalFilesUsage()

    var body: some View {
        Section {
            SettingsLink(title: "Collections", value: "\(library.collections.count)",
                         destination: .collections, identifier: "settings.collections")
            SettingsLink(title: "Files on this device", value: usage.countText,
                         destination: .files, identifier: "settings.files")
                .task(id: library.items) { usage = await LocalFilesUsage.current(in: registry) }
            SettingsLink(title: "Downloads", value: downloads.saved.isEmpty ? "None" : DownloadWording.size(downloads.bytes()),
                         destination: .downloads, identifier: "settings.downloads")
            SettingsLink(title: "Watched folder", value: folderStatus,
                         destination: .watchedFolder, identifier: "settings.watchedFolder")
            SettingsLink(title: "Backup", destination: .backup, identifier: "settings.backup")
        } header: {
            if let header { SettingsHeader(header) }
        }
        PrivacySettingsSection()
    }

    private var folderStatus: String {
        switch folders.status {
        case .none: return folders.folder?.displayName ?? "Off"
        case .needsConfirmation, .needsFolder: return "Needs attention"
        case .scanning: return "Copying"
        case .idle: return folders.folder?.displayName ?? "On"
        }
    }
}

struct LocalFilesUsage: Equatable {
    var count = 0
    var bytes = 0

    var countText: String { count == 1 ? "1 comic" : "\(count) comics" }
    var sizeText: String { ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file) }

    @MainActor
    static func current(in registry: SourceRegistry) async -> LocalFilesUsage {
        guard let local = registry.source(id: LocalSource.sourceID) as? LocalSource else { return LocalFilesUsage() }
        let usage = await local.store.usage()
        return LocalFilesUsage(count: usage.count, bytes: usage.bytes)
    }
}

struct LocalFilesSettingsPage: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var registry: SourceRegistry
    @EnvironmentObject private var importer: LocalImportViewModel
    @EnvironmentObject private var localDetails: LocalDetailsCoordinator
    @State private var usage = LocalFilesUsage()
    @State private var choosingFiles = false

    var body: some View {
        SettingsList {
            Section {
                SettingsRow(title: "Imported", value: usage.countText)
                SettingsRow(title: "Storage used", value: usage.sizeText)
                SettingsActionRow(title: "Import files") { choosingFiles = true }
                    .accessibilityIdentifier("settings.importFiles")
            } footer: {
                SettingsFooter("Imported files are deleted with the app.")
            }
            Section {
                SettingsToggle(title: "Find covers and details",
                               isOn: Binding(get: { localDetails.isOn == true }, set: localDetails.setOn))
                    .accessibilityIdentifier("settings.findDetails")
            } footer: {
                SettingsFooter(LocalDetailsPrompt.explanation)
            }
        }
        .navigationTitle("Files on this device")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: library.items) { usage = await LocalFilesUsage.current(in: registry) }
        .fileImporter(isPresented: $choosingFiles,
                      allowedContentTypes: LocalImportViewModel.allowedContentTypes,
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { importer.importFiles(urls) }
        }
    }
}
