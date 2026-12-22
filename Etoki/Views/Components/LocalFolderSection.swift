import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct LocalFolderSection: View {
    @EnvironmentObject private var coordinator: LocalFolderCoordinator
    @State private var choosing = false
    @State private var stopping = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(sentence)
                .foregroundStyle(Ink.primary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("localFolderStatus")
                .accessibilityElement(children: .combine)
            if coordinator.folder != nil && !coordinator.isComplete {
                Text(LocalFolderWording.incomplete).foregroundStyle(Ink.secondary)
            }
            if coordinator.waitingCount > 0 {
                Text("\(coordinator.waitingCount) \(coordinator.waitingCount == 1 ? "file is" : "files are") still in iCloud")
                    .foregroundStyle(Ink.secondary)
            }
            ForEach(LocalFolderFilePresentation.errors(coordinator: coordinator.errorMessage, displayedSentence: sentence), id: \.self) {
                Text($0).foregroundStyle(Ink.secondary)
            }
            switch coordinator.status {
            case .none, .needsFolder:
                action(coordinator.folder == nil ? "Choose folder" : "Choose folder again", id: "localFolderChoose") {
#if DEBUG
                    if LocalFolderUITestFixture.isRequested { Task { await LocalFolderUITestFixture.choose(coordinator) }; return }
#endif
                    choosing = true
                }
            case .needsConfirmation:
                action(coordinator.importsWereCancelled ? "Import" : "Copy", id: "localFolderConfirm") {
                    Task { await coordinator.confirmImports(); announce() }
                }
                action("Not now", id: "localFolderNotNow", perform: coordinator.cancelByReader)
                filesLink
            case .scanning:
                action("Cancel", id: "localFolderCancel", perform: coordinator.cancelByReader)
            case .idle:
                action("Scan now", id: "localFolderScan") {
                    coordinator.scan(.reader)
                    Task { await coordinator.waitUntilIdle(); announce() }
                }
                filesLink
            }
            if coordinator.folder != nil {
                action("Stop watching", id: "localFolderStop") { stopping = true }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Gutter.page)
        .background(RoundedRectangle(cornerRadius: 14).fill(Ink.surface))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Ink.hairline, lineWidth: 1))
        .padding(.horizontal, Gutter.page)
        .task { await coordinator.refreshExistingCopies() }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let url = urls.first { Task { await coordinator.choose(url) } }
        }
        .confirmationDialog("Stop watching \(coordinator.folder?.displayName ?? "this folder")?", isPresented: $stopping,
                            titleVisibility: .visible) {
            Button("Stop watching", role: .destructive) { coordinator.stopWatching() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your imported comics stay in Etoki.")
        }
    }

    private var filesLink: some View {
        NavigationLink("View files") { LocalFolderFilesView() }
            .frame(minHeight: 44, alignment: .leading)
            .accessibilityLabel("View files in \(coordinator.folder?.displayName ?? "watched folder")")
            .accessibilityIdentifier("localFolderFiles")
    }

    private func action(_ title: String, id: String, perform: @escaping () -> Void) -> some View {
        Button(title, action: perform)
            .frame(minHeight: 44, alignment: .leading)
            .accessibilityLabel("\(title), \(coordinator.folder?.displayName ?? "watched folder")")
            .accessibilityIdentifier(id)
    }

    private var sentence: String {
        switch coordinator.status {
        case .none:
            return "Watched folder. Etoki copies in comics from one folder in Files when you open the app."
        case .needsConfirmation(let files, let bytes):
            let size = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
            let noun = files == 1 ? "file" : "files"
            return "Copy \(files) \(noun) (\(size)) into Etoki? The originals stay where they are."
        case .scanning(let completed, let total, let name):
            return "Copying \(completed + 1) of \(total), \(name ?? "")"
        case .needsFolder:
            return "Etoki can't open \(coordinator.folder?.displayName ?? "this folder") any more. Your imported comics are still here."
        case .idle:
            let folder = coordinator.folder
            let checked = folder?.lastScanAt.map { RelativeDateTimeFormatter().localizedString(for: $0, relativeTo: Date()) } ?? "now"
            let missing = coordinator.missingCount
            let failed = coordinator.failedCount
            return LocalFolderFilePresentation.idleSentence(name: folder?.displayName ?? "Watched folder",
                checked: checked, new: coordinator.newCount, missing: missing, failed: failed)
        }
    }

    private func announce() { UIAccessibility.post(notification: .announcement, argument: sentence) }
}
