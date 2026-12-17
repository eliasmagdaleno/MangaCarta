import SwiftUI

struct LocalFolderFilesView: View {
    @EnvironmentObject private var coordinator: LocalFolderCoordinator
    @EnvironmentObject private var registry: SourceRegistry
    @State private var copies: [String: LocalItemRecord] = [:]
    @State private var loaded = false
    @State private var deleting: LocalItemRecord?
    @State private var errorMessage: String?
    @AccessibilityFocusState private var focused: String?

    private var entries: [LocalFolderEntry] {
        let ids = Set(copies.keys)
        return (coordinator.folder?.entries ?? []).filter {
            LocalFolderFilePresentation.isVisible($0, loaded: loaded, existingIds: ids)
        }
    }

    var body: some View {
        List {
            if !loaded { ProgressView() }
            if loaded && entries.isEmpty { Text(LocalFolderWording.empty) }
            ForEach(entries, id: \.path) { entry in
                VStack(alignment: .leading, spacing: 8) {
                    Text((entry.path as NSString).lastPathComponent).font(.headline)
                    Text((entry.path as NSString).pathExtension.uppercased()).font(.caption.monospaced())
                    Text(description(entry)).foregroundStyle(Ink.secondary)
                    if LocalFolderFilePresentation.canImport(entry) {
                    Button("Import again") { Task { await coordinator.importAgain(path: entry.path); await refresh() } }
                        .frame(minHeight: 44)
                        .disabled(coordinator.isScanning)
                        .accessibilityLabel("Import again, \(entry.path)")
                    }
                    ForEach(([entry.itemId].compactMap { $0 } + entry.olderItemIds).filter { copies[$0] != nil }, id: \.self) { id in
                        if let record = copies[id] {
                            Button("Delete imported copy", role: .destructive) { deleting = record }
                                .frame(minHeight: 44)
                                .accessibilityLabel("Delete imported copy of \(record.title)")
                        }
                    }
                }
                .accessibilityFocused($focused, equals: entry.path)
            }
            ForEach(LocalFolderFilePresentation.errors(local: errorMessage, coordinator: coordinator.errorMessage), id: \.self) {
                Text($0).foregroundStyle(Ink.secondary)
            }
        }
        .buttonStyle(.borderless)
        .navigationTitle("View files")
        .accessibilityLabel("View files")
        .accessibilityFocused($focused, equals: "title")
        .scrollContentBackground(.hidden)
        .background(Ink.background)
        .task { await refresh() }
        .alert("Delete imported copy of \(deleting?.title ?? "this comic")?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button("Delete imported copy", role: .destructive) {
                guard let record = deleting else { return }
                let rowIndex = entries.firstIndex { $0.itemId == record.itemId || $0.olderItemIds.contains(record.itemId) }
                let nextPath = rowIndex.flatMap { index in entries.dropFirst(index + 1).first?.path }
                Task {
                    do {
                        try await coordinator.deleteImportedCopy(itemId: record.itemId)
                        await refresh()
                        focused = nextPath.flatMap { path in entries.contains { $0.path == path } ? path : nil } ?? "title"
                    } catch { errorMessage = error.localizedDescription }
                    deleting = nil
                }
            }
            Button("Cancel", role: .cancel) { deleting = nil }
        } message: {
            Text("Your reading history is kept.")
        }
    }

    private func description(_ entry: LocalFolderEntry) -> String {
        if entry.isMissing { return "Removed from watched folder" }
        if let failure = entry.failure { return failure }
        if LocalFolderFilePresentation.hasOlderCopy(entry, existingIds: Set(copies.keys)) {
            let count = entry.olderItemIds.filter { copies[$0] != nil }.count
            return count > 1 ? LocalFolderWording.changedPlural : LocalFolderWording.changed
        }
        return LocalFolderWording.deleted
    }

    private func refresh() async {
        guard let source = registry.source(id: LocalSource.sourceID) as? LocalSource else { return }
        copies = Dictionary(await source.store.allRecords().map { ($0.itemId, $0) }, uniquingKeysWith: { first, _ in first })
        loaded = true
    }
}
