//
//  ChapterListView.swift
//  Etoki
//
//  The full chapter list for a manga: newest/oldest sort toggle + multi-select
//  batch actions (mark read/unread). Pushed from the detail page's "Show all N
//  chapters" affordance; the detail page itself shows only a short preview.
//

import SwiftUI

struct ChapterListView: View {
    let manga: Manga
    let chapters: [Chapter]
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var works: WorkStore
    @EnvironmentObject private var updates: UpdateStateStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var descending = true
    @EnvironmentObject private var downloads: DownloadCenter
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isSelecting: Bool
    @State private var selectedIDs: Set<String> = []

    init(manga: Manga, chapters: [Chapter], startsSelecting: Bool = false) {
        self.manga = manga
        self.chapters = chapters
        _isSelecting = State(initialValue: startsSelecting)
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(sortChapters(chapters, descending: descending)) { chapter in
                    if isSelecting {
                        Button {
                            toggleSelection(chapter.id)
                        } label: {
                            ChapterRow(chapter: chapter, manga: manga, selecting: true,
                                       selected: selectedIDs.contains(chapter.id))
                        }
                        .buttonStyle(.plain)
                    } else {
                        ChapterLink(chapter: chapter, manga: manga, chapters: chapters, descending: descending)
                    }
                    Divider().overlay(Ink.hairline)
                        .padding(.leading, Gutter.page)
                }
            }
            .padding(.vertical, 8)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if !isSelecting {
                Label("Use Select for batch changes, or press and hold a chapter for more actions.",
                      systemImage: "hand.tap")
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Gutter.page)
                    .padding(.vertical, 10)
                    .background(Ink.surfaceAlt)
            }
        }
        .background(Ink.background)
        .navigationTitle("Chapters")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(isSelecting ? .hidden : .automatic, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if isSelecting {
                    Button {
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
                            isSelecting = false
                            selectedIDs.removeAll()
                        }
                    } label: {
                        Text("CANCEL")
                            .font(.inkMeta(11, weight: .semibold))
                            .foregroundStyle(Ink.seal)
                    }
                    // Uppercase with letter tracking is a typographic choice; spelled out
                    // letter by letter it is not a word (issue #90, checklist 5.2).
                    .accessibilityLabel("Cancel")
                } else {
                    HStack(spacing: 16) {
                        Button {
                            withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { isSelecting = true }
                        } label: {
                            Text("SELECT")
                                .font(.inkMeta(11, weight: .semibold))
                                .foregroundStyle(Ink.seal)
                        }
                        .accessibilityLabel("Select chapters")
                        .accessibilityHint("Choose several chapters to download or mark read")
                        Button {
                            withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { descending.toggle() }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.up.arrow.down")
                                Text(descending ? "Newest" : "Oldest")
                            }
                            .font(.inkMeta(11, weight: .semibold))
                            .foregroundStyle(Ink.seal)
                        }
                        // The glyph pair reads as "arrow up arrow down" and the word as
                        // initials; neither says what the control does (checklist 5.8).
                        .accessibilityLabel("Sort order")
                        .accessibilityValue(descending ? "Newest first" : "Oldest first")
                        .accessibilityHint("Reverses the chapter order")
                    }
                }
            }
            if isSelecting {
                ToolbarItemGroup(placement: .bottomBar) {
                    Button(allSelected ? "Deselect All" : "Select All") {
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
                            selectedIDs = allSelected ? [] : Set(chapters.map(\.id))
                        }
                    }
                    Spacer()
                    if dynamicTypeSize.isAccessibilitySize {
                        Menu("Actions") { selectionActions }.disabled(selectedIDs.isEmpty)
                    } else {
                        selectionActions.disabled(selectedIDs.isEmpty)
                    }
                }
            }
        }
        .accessibilityIdentifier("chapterListScreen")
        .task { clearNewlyDiscovered() }
    }

    @ViewBuilder private var selectionActions: some View {
        Button("Mark Unread") { markSelected(read: false) }
        Button("Mark Read") { markSelected(read: true) }
        if downloads.canDownload(from: manga.sourceId) {
            Button("Download") { downloadSelected() }.fontWeight(.semibold)
        }
    }

    private func downloadSelected() {
        let picked = sortChapters(chapters.filter { selectedIDs.contains($0.id) }, descending: false)
        downloads.download(picked, of: manga, allChapters: chapters)
        endSelection()
    }

    private func endSelection() {
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
            isSelecting = false
            selectedIDs.removeAll()
        }
    }

    private var allSelected: Bool {
        !chapters.isEmpty && selectedIDs.count == chapters.count
    }

    private func toggleSelection(_ id: String) {
        if selectedIDs.contains(id) {
            selectedIDs.remove(id)
        } else {
            selectedIDs.insert(id)
        }
    }

    private func markSelected(read: Bool) {
        let picked = chapters.filter { selectedIDs.contains($0.id) }
        if read {
            history.markRead(manga: manga, chapters: picked)
        } else {
            history.markUnread(manga: manga, chapters: picked)
        }
        endSelection()
    }

    private func clearNewlyDiscovered() {
        guard let workId = works.workId(for: ListingKey(manga)) else { return }
        updates.clearNewlyDiscovered(workId: workId)
    }
}
