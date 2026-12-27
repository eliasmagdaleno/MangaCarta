//
//  DownloadsPage.swift
//  Etoki
//
//  Everything that is downloaded or waiting (ADR-0034). Opened from Settings › Library and from the
//  Library's menu. It needs neither the network nor any Source.
//

import SwiftUI

struct DownloadsPage: View {
    @EnvironmentObject private var downloads: DownloadCenter
    @State private var isConfirmingDelete = false
    @State private var couldNotDelete = false

    var body: some View {
        SettingsList {
            if !downloads.jobs.isEmpty { queue }
            Section {
                SettingsRow(title: "Storage used", value: DownloadWording.size(downloads.bytes()))
                SettingsToggle(title: "Download over mobile data", isOn: $downloads.allowsMobileData)
                    .accessibilityIdentifier("downloads.mobileData")
            } footer: {
                SettingsFooter("""
                    Etoki downloads while it's open, and the screen stays on while this page is downloading. \
                    Leave Etoki for longer and it carries on when you come back. \
                    Downloads are deleted with the app and are not in your backups.
                    """)
            }
            titles
            if !downloads.saved.isEmpty {
                Section {
                    SettingsActionRow(title: "Delete all downloads", role: .destructive) { isConfirmingDelete = true }
                        .accessibilityIdentifier("downloads.deleteAll")
                }
            }
        }
        // `active` is empty when the queue is finished, paused, held or has only failures left.
        .keepsScreenOn(downloads.active != nil)
        .navigationTitle("Downloads")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Delete all downloads?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete all", role: .destructive) {
                do { try downloads.deleteEverything() } catch { couldNotDelete = true }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(DownloadWording.deleteMessage(bytes: downloads.bytes()))
        }
        .alert(DownloadWording.couldNotDelete, isPresented: $couldNotDelete) { Button("OK", role: .cancel) {} }
    }

    private var queue: some View {
        Section {
            SettingsRow(title: DownloadWording.queueStatus(downloads) ?? "")
                .accessibilityIdentifier("downloads.status")
            if downloads.isPaused || downloads.hold == .noSpace || !downloads.pausedSources.isEmpty {
                SettingsActionRow(title: "Resume") { downloads.resume() }
            } else if downloads.jobs.contains(where: { $0.failure == nil }) {
                SettingsActionRow(title: "Pause") { downloads.pause() }
            }
            ForEach(downloads.jobs) { DownloadJobRow(job: $0) }
            SettingsActionRow(title: "Cancel all") { downloads.cancel(Set(downloads.jobs.map(\.key))) }
        } header: {
            SettingsHeader("Waiting")
        }
    }

    @ViewBuilder private var titles: some View {
        Section {
            if downloads.savedTitles.isEmpty {
                Text("Nothing is downloaded yet. Open a title and choose Download beside its chapters.")
                    .font(.subheadline)
                    .foregroundStyle(Ink.secondary)
            }
            ForEach(downloads.savedTitles, id: \.listing) { title in
                NavigationLink {
                    DownloadedTitlePage(listing: title.listing)
                } label: {
                    DownloadedTitleRow(title: title)
                }
                .accessibilityIdentifier("downloads.title.\(title.manga.id)")
            }
        } header: {
            SettingsHeader("Downloaded")
        }
    }
}

private struct DownloadJobRow: View {
    let job: DownloadJob
    @EnvironmentObject private var downloads: DownloadCenter

    private var state: DownloadState { downloads.state(of: job.chapter.chapter, in: job.key.listing) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SettingsRow(title: "\(downloads.titles[job.key.listing]?.manga.title ?? "Title"), chapter \(job.chapter.number)",
                        subtitle: job.failure ?? state.label)
            HStack(spacing: 20) {
                if job.failure != nil { Button("Try again") { downloads.retry([job.key]) } }
                Button("Cancel") { downloads.cancel([job.key]) }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Ink.seal)
            .buttonStyle(.borderless)
            .frame(minHeight: 44)
        }
    }
}

private struct DownloadedTitleRow: View {
    let title: SavedTitle
    @EnvironmentObject private var downloads: DownloadCenter
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 12) {
            if !dynamicTypeSize.isAccessibilitySize {
                CachedAsyncImage(url: downloads.files.coverURL(for: title.listing)) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() } else { Ink.surfaceAlt }
                }
                .frame(width: 44, height: 62)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .accessibilityHidden(true)
            }
            SettingsRow(title: title.manga.title, subtitle: detail)
        }
    }

    private var detail: String {
        let count = DownloadWording.chapters(downloads.savedChapters(of: title.listing).count)
        let size = DownloadWording.size(downloads.bytes(of: title.listing))
        return title.sourceName.isEmpty ? "\(count), \(size)" : "\(count), \(size), from \(title.sourceName)"
    }
}

/// One title's saved chapters. They open here even when their Source is gone.
struct DownloadedTitlePage: View {
    let listing: ListingKey
    @EnvironmentObject private var downloads: DownloadCenter
    @EnvironmentObject private var history: HistoryStore
    @Environment(\.imageCache) private var imageCache
    @Environment(\.dismiss) private var dismiss
    @State private var pendingDelete: PendingDelete?
    @State private var couldNotDelete = false

    private struct PendingDelete { let keys: Set<DownloadKey>; let title: String }

    private var title: SavedTitle? { downloads.titles[listing] }
    private var chapters: [Chapter] {
        sortChapters(downloads.savedChapters(of: listing).map(\.chapter.chapter), descending: false)
    }

    var body: some View {
        SettingsList {
            if let title {
                Section {
                    ForEach(chapters) { chapter in row(chapter, manga: title.manga) }
                } footer: {
                    SettingsFooter("\(DownloadWording.size(downloads.bytes(of: listing))) on this device")
                }
                Section {
                    let read = chapters.filter { history.isRead($0, in: title.manga) }
                    if !read.isEmpty {
                        SettingsActionRow(title: "Delete read chapters") {
                            pendingDelete = PendingDelete(keys: keys(read), title: "Delete \(DownloadWording.chapters(read.count)) you've read?")
                        }
                    }
                    SettingsActionRow(title: "Delete all chapters", role: .destructive) {
                        pendingDelete = PendingDelete(keys: keys(chapters), title: "Delete this title's downloads?")
                    }
                }
            }
        }
        .navigationTitle(title?.manga.title ?? "Downloads")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(pendingDelete?.title ?? "", isPresented: Binding(
            get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), titleVisibility: .visible,
                            presenting: pendingDelete) { pending in
            Button("Delete", role: .destructive) { delete(pending.keys) }
            Button("Cancel", role: .cancel) {}
        } message: { pending in
            Text(DownloadWording.deleteMessage(bytes: pending.keys.reduce(0) { $0 + (downloads.saved[$1]?.bytes ?? 0) }))
        }
        .alert(DownloadWording.couldNotDelete, isPresented: $couldNotDelete) { Button("OK", role: .cancel) {} }
    }

    private func row(_ chapter: Chapter, manga: Manga) -> some View {
        NavigationLink {
            if let source = downloads.readerSource(for: manga) {
                ReaderView(manga: manga, chapter: chapter, source: source, imageCache: imageCache,
                           initialPosition: history.entry(for: chapter, in: manga)?.position,
                           chapters: downloads.knownChapters(of: listing))
            } else {
                UnavailableSourceView()
            }
        } label: {
            SettingsRow(title: chapter.title.flatMap { $0.isEmpty ? nil : "Chapter \(chapter.number): \($0)" }
                            ?? "Chapter \(chapter.number)",
                        subtitle: history.isRead(chapter, in: manga) ? "Read" : "Unread")
        }
        .swipeActions {
            Button("Delete", role: .destructive) { delete(keys([chapter])) }
        }
        .accessibilityIdentifier("downloads.chapter.\(chapter.number)")
    }

    private func keys(_ chapters: [Chapter]) -> Set<DownloadKey> {
        Set(chapters.map { DownloadKey(listing: listing, chapterID: $0.id) })
    }

    private func delete(_ keys: Set<DownloadKey>) {
        do { try downloads.delete(keys) } catch { couldNotDelete = true }
        if downloads.savedChapters(of: listing).isEmpty { dismiss() }
    }
}
