import SwiftUI
import UniformTypeIdentifiers

/// Settings › Library › Backup.
struct BackupSettingsPage: View {
    @EnvironmentObject private var backup: LibraryBackupController
    @State private var document: BackupDocument?
    @State private var isExporting = false
    @State private var isImporting = false
    @State private var candidate: LibraryBackup?
    @State private var message: String?

    var body: some View {
        SettingsList {
            if backup.isRestoreWaiting {
                Section {
                    SettingsRow(title: "Close Etoki and open it again",
                                subtitle: "Your backup is ready. It replaces your library the next time Etoki starts.")
                        .accessibilityIdentifier("backup.waiting")
                    SettingsActionRow(title: "Cancel the restore") { backup.cancelRestore() }
                }
            }
            Section {
                SettingsActionRow(title: "Save a backup") { makeBackup() }
                    .accessibilityIdentifier("backup.save")
            } footer: {
                SettingsFooter("""
                    Includes your library, collections, reading history and reading settings. \
                    Comic files, passwords, sign-ins, servers and installed Sources are not included. \
                    The file is not encrypted and lists what you read.
                    """)
            }
            Section {
                SettingsActionRow(title: "Restore a backup") { isImporting = true }
                    .accessibilityIdentifier("backup.restore")
                if let previous = backup.previous, !backup.isRestoreWaiting {
                    SettingsActionRow(title: "Undo the last restore") { candidate = previous }
                        .accessibilityIdentifier("backup.undo")
                }
            } footer: {
                SettingsFooter("""
                    On a new device, import your comics again and add your repositories and servers by their addresses. \
                    Etoki then reconnects them to your history.
                    """)
            }
        }
        .navigationTitle("Backup")
        .navigationBarTitleDisplayMode(.inline)
        .fileExporter(isPresented: $isExporting, document: document, contentType: .json,
                      defaultFilename: LibraryBackupService.fileName(for: Date())) { result in
            document = nil
            if case .failure = result { message = LibraryBackupError.couldNotSave.localizedDescription }
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else { return }
            perform { candidate = try backup.read(url) }
        }
        .confirmationDialog("Replace your library?", isPresented: isConfirming, titleVisibility: .visible,
                            presenting: candidate) { chosen in
            Button("Replace", role: .destructive) { perform { try backup.restore(chosen) } }
            Button("Cancel", role: .cancel) {}
        } message: { chosen in
            Text(Self.confirmation(for: chosen))
        }
        .alert("Backup", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message ?? "")
        }
    }

    static func confirmation(for backup: LibraryBackup) -> String {
        let titles = backup.titleCount == 1 ? "1 title" : "\(backup.titleCount) titles"
        let date = backup.createdAt.formatted(date: .abbreviated, time: .shortened)
        return "This backup is from \(date) and has \(titles). It replaces the library and history on this device. "
            + "You can undo it from this page."
    }

    private var isConfirming: Binding<Bool> {
        Binding(get: { candidate != nil }, set: { if !$0 { candidate = nil } })
    }

    private func makeBackup() {
        perform {
            document = BackupDocument(data: try backup.makeBackup())
            isExporting = true
        }
    }

    private func perform(_ work: () throws -> Void) {
        do { try work() } catch { message = error.localizedDescription }
    }
}

private struct BackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
