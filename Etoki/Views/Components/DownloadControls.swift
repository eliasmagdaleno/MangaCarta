//
//  DownloadControls.swift
//  Etoki
//
//  The download controls a title page and its chapter list share (ADR-0034).
//

import SwiftUI

/// What pressing and holding a chapter offers. Used inside a context menu.
struct ChapterDownloadButtons: View {
    let chapter: Chapter
    let manga: Manga
    let chapters: [Chapter]
    @EnvironmentObject private var downloads: DownloadCenter

    var body: some View {
        if let action = ChapterDownloadAction(state: downloads.state(of: chapter, in: ListingKey(manga)),
                                              canDownload: downloads.canDownload(from: manga.sourceId)) {
            Button(role: action == .delete ? .destructive : nil) {
                action.perform(chapter, of: manga, in: chapters, with: downloads)
            } label: {
                Label(action.title, systemImage: action.symbol)
            }
        }
    }
}

/// The one thing that can be done with a chapter's download right now.
enum ChapterDownloadAction: Equatable {
    case download, cancel, retry, delete

    /// `nil` when nothing applies. A saved chapter can be deleted even where downloading is off.
    init?(state: DownloadState, canDownload: Bool) {
        switch state {
        case .saved: self = .delete
        case .waiting, .downloading: self = .cancel
        case .failed: self = canDownload ? .retry : .cancel
        case .none:
            guard canDownload else { return nil }
            self = .download
        }
    }

    var title: String {
        switch self {
        case .download: return "Download"
        case .cancel: return "Cancel download"
        case .retry: return "Try download again"
        case .delete: return "Delete download"
        }
    }

    var symbol: String {
        switch self {
        case .download: return "arrow.down.circle"
        case .cancel: return "xmark.circle"
        case .retry: return "arrow.clockwise"
        case .delete: return "trash"
        }
    }

    @MainActor
    func perform(_ chapter: Chapter, of manga: Manga, in chapters: [Chapter], with downloads: DownloadCenter) {
        let key = DownloadKey(listing: ListingKey(manga), chapterID: chapter.id)
        switch self {
        case .download: downloads.download([chapter], of: manga, allChapters: chapters)
        case .cancel: downloads.cancel([key])
        case .retry: downloads.retry([key])
        case .delete: try? downloads.delete([key])
        }
    }
}

extension View {
    /// The same action for VoiceOver, which cannot press and hold a row.
    func downloadAccessibilityAction(for chapter: Chapter, of manga: Manga, in chapters: [Chapter],
                                     with downloads: DownloadCenter) -> some View {
        let action = ChapterDownloadAction(state: downloads.state(of: chapter, in: ListingKey(manga)),
                                           canDownload: downloads.canDownload(from: manga.sourceId))
        return accessibilityActions {
            if let action {
                Button(action.title) { action.perform(chapter, of: manga, in: chapters, with: downloads) }
            }
        }
    }
}

/// The Download menu beside "Chapters" on the title page.
struct DownloadMenu: View {
    let manga: Manga
    let chapters: [Chapter]
    let chooseChapters: () -> Void
    @EnvironmentObject private var downloads: DownloadCenter
    @EnvironmentObject private var history: HistoryStore
    @State private var isConfirmingAll = false
    @State private var isConfirmingDelete = false
    @State private var couldNotDelete = false

    private var listing: ListingKey { ListingKey(manga) }
    private var hasJobs: Bool { downloads.jobs.contains { $0.key.listing == listing } }
    private var hasSaved: Bool { !downloads.savedChapters(of: listing).isEmpty }

    private func unread(limit: Int? = nil) -> [Chapter] {
        DownloadSelection.unread(in: chapters, limit: limit,
                                 isRead: { history.isRead($0, in: manga) },
                                 isTaken: { downloads.state(of: $0, in: listing) != .none })
    }

    var body: some View {
        if downloads.canDownload(from: manga.sourceId) || hasSaved || hasJobs {
            Menu {
                if downloads.canDownload(from: manga.sourceId), !chapters.isEmpty {
                    Section {
                        Button("Next 5 unread") { start(unread(limit: 5)) }
                        Button("All unread") { isConfirmingAll = true }
                        Button("Choose chapters…", action: chooseChapters)
                    }
                }
                if hasJobs {
                    Button(downloads.isPaused ? "Resume downloads" : "Pause downloads") {
                        downloads.isPaused ? downloads.resume() : downloads.pause()
                    }
                }
                if hasSaved || hasJobs {
                    Button("Delete downloads", role: .destructive) { isConfirmingDelete = true }
                }
            } label: {
                Text("Download")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Ink.seal)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("downloadMenu")
            .confirmationDialog(allTitle, isPresented: $isConfirmingAll, titleVisibility: .visible) {
                if !unread().isEmpty { Button("Download") { start(unread()) } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("They're saved on this device. Etoki has to stay open while it downloads.")
            }
            .confirmationDialog("Delete this title's downloads?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    do { try downloads.deleteTitle(listing) } catch { couldNotDelete = true }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(DownloadWording.deleteMessage(bytes: downloads.bytes(of: listing)))
            }
            .alert(DownloadWording.couldNotDelete, isPresented: $couldNotDelete) { Button("OK", role: .cancel) {} }
        }
    }

    private var allTitle: String {
        let count = unread().count
        return count == 0 ? "There is nothing left to download." : "Download \(DownloadWording.chapters(count))?"
    }

    private func start(_ picked: [Chapter]) {
        guard !picked.isEmpty else { return }
        downloads.download(picked, of: manga, allChapters: chapters)
    }
}

enum DownloadWording {
    static let couldNotDelete = "Some downloads couldn't be deleted. Try again."

    static func chapters(_ count: Int) -> String { count == 1 ? "1 chapter" : "\(count) chapters" }

    static func size(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    static func deleteMessage(bytes: Int) -> String {
        "This frees \(size(bytes)). Your reading history is kept. You can download them again only while their source is available."
    }

    /// The queue in one line, or `nil` when it is empty.
    static func howItRuns(inBackground: Bool) -> String {
        let running = inBackground ? """
            Downloads carry on after you leave Etoki, and iOS shows their progress. If iOS stops them, they continue \
            when you come back. The screen stays on while this page is downloading.
            """ : """
            Etoki downloads while it's open, and the screen stays on while this page is downloading. \
            Leave Etoki for longer and it carries on when you come back.
            """
        return running + " Downloads are deleted with the app and are not in your backups."
    }

    @MainActor static func queueStatus(_ downloads: DownloadCenter) -> String? {
        let waiting = downloads.jobs.filter { $0.failure == nil }.count
        guard waiting > 0 else { return downloads.jobs.isEmpty ? nil : "Couldn't download \(chapters(downloads.jobs.count))" }
        if downloads.isPaused { return "Paused" }
        if let hold = downloads.hold { return hold.message }
        if downloads.active != nil { return "Downloading, \(chapters(waiting)) left" }
        if !downloads.pausedSources.isEmpty { return "Paused because a source kept failing" }
        return "Waiting for a source that isn't available"
    }
}
