//
//  CachedAsyncImage.swift
//  Etoki
//
//  A drop-in replacement for `AsyncImage(url:content:)` that resolves through
//  `ImageCache` (memory → disk → network) instead of re-fetching every time the
//  view appears. It hands the same `AsyncImagePhase` to its content closure, so
//  existing `switch phase { … }` call sites work unchanged.
//
//  Retry is driven the same way as before: the reader recreates this view via
//  `.id(reloadToken)`, which resets `phase` and re-runs the load.
//

import SwiftUI

private struct ImageCacheEnvironmentKey: EnvironmentKey {
    /// Previews only. The app injects `AppComposition.imageCache`, whose reporter the
    /// shared instance lacks, so a view that fell back here would never report.
    static let defaultValue: ImageCache = .shared
}

extension EnvironmentValues {
    var imageCache: ImageCache {
        get { self[ImageCacheEnvironmentKey.self] }
        set { self[ImageCacheEnvironmentKey.self] = newValue }
    }
}

struct CachedAsyncImage<Content: View>: View {
    /// Tried in order; the first that loads is shown.
    let candidates: [CoverCandidate]
    let reportTarget: ImageLoadReportTarget?
    /// Leaves out the empty margin around a scanned page. The cached image is untouched.
    private let cropsBorders: Bool
    @ViewBuilder let content: (AsyncImagePhase) -> Content

    @Environment(\.imageCache) private var imageCache
    @State private var phase: AsyncImagePhase = .empty

    init(url: URL?, reportTarget: ImageLoadReportTarget? = nil, pagePolicy: PageImagePolicy? = nil,
         cropsBorders: Bool = false,
         @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {
        candidates = url.map { [CoverCandidate(url: $0, pagePolicy: pagePolicy)] } ?? []
        self.reportTarget = reportTarget
        self.cropsBorders = cropsBorders
        self.content = content
    }

    /// Covers only, which are never reported. See `WorkCoverImage`.
    init(candidates: [CoverCandidate], @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {
        self.candidates = candidates
        reportTarget = nil
        cropsBorders = false
        self.content = content
    }

    var body: some View {
        content(phase)
            .task(id: candidates.map { ImageCache.identity(for: $0.url, pagePolicy: $0.pagePolicy) } + ["\(cropsBorders)"]) {
                await load()
            }
    }

    private func load() async {
        phase = .empty
        guard !candidates.isEmpty else { return }
        for candidate in candidates {
            let image = await imageCache.loadImage(for: candidate.url, reportTarget: reportTarget,
                                                   pagePolicy: candidate.pagePolicy)
            guard !Task.isCancelled else { return }
            if let image {
                let shown = cropsBorders ? await Self.cropped(image) : image
                guard !Task.isCancelled else { return }
                phase = .success(Image(uiImage: shown))
                return
            }
        }
        phase = .failure(URLError(.cannotDecodeContentData))
    }

    /// Off the main thread: finding the margin draws the whole page once.
    private static func cropped(_ image: UIImage) async -> UIImage {
        await Task.detached(priority: .userInitiated) {
            // A rotated photo's pixels are not laid out as it is shown.
            guard image.imageOrientation == .up, let whole = image.cgImage,
                  let trimmed = PageBorders.trimmed(whole) else { return image }
            return UIImage(cgImage: trimmed, scale: image.scale, orientation: .up)
        }.value
    }
}
