import SwiftUI

/// Home's For you covers: the center one faces forward and its neighbors turn away. Reduce Motion
/// keeps every cover flat, and accessibility text sizes get a plain list.
struct RecommendationCarousel: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let items: [ScoredManga]
    let onNotInterested: (Manga) -> Void
    let onMoreLikeThis: (Manga) -> Void
    /// The title and its rank, counted from 0.
    let onOpen: (Manga, Int) -> Void

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            RecommendationList(items: items, onNotInterested: onNotInterested,
                               onMoreLikeThis: onMoreLikeThis, onOpen: onOpen)
        } else {
            CoverFlow(items: items, onNotInterested: onNotInterested,
                      onMoreLikeThis: onMoreLikeThis, onOpen: onOpen)
        }
    }
}

private struct CoverFlow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var sizeClass
    let items: [ScoredManga]
    let onNotInterested: (Manga) -> Void
    let onMoreLikeThis: (Manga) -> Void
    let onOpen: (Manga, Int) -> Void

    @State private var order: [String]
    @State private var centered: String?

    init(items: [ScoredManga], onNotInterested: @escaping (Manga) -> Void,
         onMoreLikeThis: @escaping (Manga) -> Void, onOpen: @escaping (Manga, Int) -> Void) {
        self.items = items
        self.onNotInterested = onNotInterested
        self.onMoreLikeThis = onMoreLikeThis
        self.onOpen = onOpen
        _order = State(initialValue: CarouselLayout.fannedOut(items.map(\.id)))
        _centered = State(initialValue: items.first?.id)
    }

    private var coverWidth: CGFloat { sizeClass == .regular ? 200 : 156 }
    private var coverHeight: CGFloat { (coverWidth * 1.5).rounded() }
    private var reflectionHeight: CGFloat { 28 }

    /// `order` catches up with `items` one update later, so ids without an item are skipped.
    private var shown: [ScoredManga] {
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return order.compactMap { byID[$0] }
    }

    var body: some View {
        let shown = shown
        let center = shown.firstIndex { $0.id == centered } ?? 0
        VStack(spacing: 10) {
            GeometryReader { geometry in
                ScrollViewReader { scroller in
                    covers(shown, center: center, width: geometry.size.width)
                        // `scrollPosition` ignores the value it starts with, and turning an iPad
                        // leaves the row between covers. `initial` covers the first case.
                        .onChange(of: geometry.size.width, initial: true) {
                            if let centered { scroller.scrollTo(centered, anchor: .center) }
                        }
                }
            }
            .frame(height: coverHeight + reflectionHeight)
            if shown.indices.contains(center) {
                caption(shown[center])
            }
        }
        .modifier(CarouselAccessibility(
            title: shown.indices.contains(center) ? shown[center].manga.title : "",
            detail: shown.indices.contains(center)
                ? "\(shown[center].reason), \(center + 1) of \(shown.count)" : "",
            open: { open(shown, at: center) },
            step: { move(to: center + $0, in: shown) },
            moreLikeThis: { act(onMoreLikeThis, shown, at: center) },
            notInterested: { act(onNotInterested, shown, at: center) }))
        .onChange(of: items.map(\.id)) { _, ranked in
            let next = CarouselLayout.order(previous: order, ranked: ranked)
            let target = CarouselLayout.center(previous: order, current: centered, order: next, ranked: ranked)
            order = next
            centered = target
        }
    }

    private func covers(_ shown: [ScoredManga], center: Int, width: CGFloat) -> some View {
        // Each cover's slot is narrower than the cover and the art spills over it. The slots must not
        // overlap: with negative spacing the scroll view opened on the wrong cover.
        let step = reduceMotion ? coverWidth + Gutter.rail : (coverWidth * 0.55).rounded()
        let coverWidth = coverWidth
        let flat = reduceMotion
        return ScrollView(.horizontal, showsIndicators: false) {
            // Not lazy: a lazy row kept old stacking orders, and there are at most 20 covers.
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, item in
                    Button {
                        if index == center { open(shown, at: index) } else { move(to: index, in: shown) }
                    } label: {
                        CarouselCover(item: item, width: coverWidth, height: coverHeight,
                                      reflectionHeight: reflectionHeight)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("More like this", systemImage: "plus.circle") { onMoreLikeThis(item.manga) }
                        Button("Not interested", systemImage: "hand.thumbsdown", role: .destructive) {
                            onNotInterested(item.manga)
                        }
                    }
                    .visualEffect { content, proxy in
                        let viewport = proxy.bounds(of: .scrollView(axis: .horizontal)) ?? .zero
                        let offset = flat ? 0 : proxy.size.width / 2 - viewport.midX
                        let place = CarouselLayout.placement(distance: offset / step, coverWidth: coverWidth)
                        return content
                            .scaleEffect(place.scale, anchor: .center)
                            .rotation3DEffect(.degrees(place.angle), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
                            .offset(x: place.x - offset)
                    }
                    .frame(width: step)
                    .zIndex(flat ? 0 : -Double(abs(index - center)))
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, max(0, (width - step) / 2), for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $centered, anchor: .center)
        .scrollClipDisabled()
    }

    /// The space of a two-line title is always kept, or the page below would jump on each swipe.
    private func caption(_ item: ScoredManga) -> some View {
        captionText(title: "\n", reason: " ")
            .hidden()
            .overlay(alignment: .top) { captionText(title: item.manga.title, reason: item.reason) }
            .padding(.horizontal, Gutter.page)
    }

    private func captionText(title: String, reason: String) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.inkDisplay(20))
                .foregroundStyle(Ink.primary)
                .lineLimit(2)
            Text(reason)
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .lineLimit(1)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    private func open(_ shown: [ScoredManga], at index: Int) {
        guard shown.indices.contains(index) else { return }
        let manga = shown[index].manga
        onOpen(manga, items.firstIndex { $0.id == manga.id } ?? index)
    }

    private func move(to index: Int, in shown: [ScoredManga]) {
        guard shown.indices.contains(index) else { return }
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.3)) { centered = shown[index].id }
    }

    private func act(_ action: (Manga) -> Void, _ shown: [ScoredManga], at index: Int) {
        guard shown.indices.contains(index) else { return }
        action(shown[index].manga)
    }
}

/// One control instead of a row of overlapping covers: swiping up or down changes the title,
/// activating opens it, and everything is also offered as a named action.
private struct CarouselAccessibility: ViewModifier {
    let title: String
    let detail: String
    let open: () -> Void
    let step: (Int) -> Void
    let moreLikeThis: () -> Void
    let notInterested: () -> Void

    func body(content: Content) -> some View {
        content
            // Without a shape of its own the control is as wide as the whole row of covers.
            .contentShape(.accessibility, .rect)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(detail)
            .accessibilityHint("Opens the title")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("recommendationCarousel")
            .accessibilityAction { open() }
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: step(1)
                case .decrement: step(-1)
                @unknown default: break
                }
            }
            .accessibilityAction(named: "Next title") { step(1) }
            .accessibilityAction(named: "Previous title") { step(-1) }
            .accessibilityAction(named: "More like this") { moreLikeThis() }
            .accessibilityAction(named: "Not interested") { notInterested() }
    }
}

/// A cover standing on the page, with a short fading reflection under it.
private struct CarouselCover: View {
    @EnvironmentObject private var registry: SourceRegistry
    let item: ScoredManga
    let width: CGFloat
    let height: CGFloat
    let reflectionHeight: CGFloat

    var body: some View {
        CachedAsyncImage(url: item.manga.coverURL,
                         pagePolicy: registry.coverImagePolicy(for: item.manga.sourceId)) { phase in
            VStack(spacing: 2) {
                plate(phase)
                    .shadow(color: .black.opacity(0.14), radius: 7, y: 3)
                plate(phase)
                    .scaleEffect(y: -1)
                    .frame(height: reflectionHeight - 2, alignment: .top)
                    .clipped()
                    .mask(LinearGradient(colors: [.black.opacity(0.22), .clear], startPoint: .top, endPoint: .bottom))
                    .allowsHitTesting(false)
            }
        }
        .frame(width: width, height: height + reflectionHeight, alignment: .top)
        .contentShape(.rect)
    }

    private func plate(_ phase: AsyncImagePhase) -> some View {
        // The backing hides the covers behind while this one is still loading.
        Ink.surface
            .overlay {
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    CoverPlaceholder()
                }
            }
            .frame(width: width, height: height)
            .clipShape(.rect(cornerRadius: Gutter.cardRadius))
            .overlay(RoundedRectangle(cornerRadius: Gutter.cardRadius).strokeBorder(Ink.hairline, lineWidth: 1))
    }
}

/// The accessibility text sizes: titles and reasons in full. "See all" above it has the rest.
private struct RecommendationList: View {
    @EnvironmentObject private var registry: SourceRegistry
    static let limit = 6
    let items: [ScoredManga]
    let onNotInterested: (Manga) -> Void
    let onMoreLikeThis: (Manga) -> Void
    let onOpen: (Manga, Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.prefix(Self.limit).enumerated()), id: \.element.id) { index, item in
                Button { onOpen(item.manga, index) } label: { row(item) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(item.manga.title), \(item.reason)")
                    .accessibilityIdentifier("recommendationRow")
                    .accessibilityAction(named: "More like this") { onMoreLikeThis(item.manga) }
                    .accessibilityAction(named: "Not interested") { onNotInterested(item.manga) }
                    .contextMenu {
                        Button("More like this", systemImage: "plus.circle") { onMoreLikeThis(item.manga) }
                        Button("Not interested", systemImage: "hand.thumbsdown", role: .destructive) {
                            onNotInterested(item.manga)
                        }
                    }
                Divider().overlay(Ink.hairline)
            }
        }
        .padding(.horizontal, Gutter.page)
    }

    private func row(_ item: ScoredManga) -> some View {
        HStack(alignment: .top, spacing: 14) {
            CachedAsyncImage(url: item.manga.coverURL,
                             pagePolicy: registry.coverImagePolicy(for: item.manga.sourceId)) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    CoverPlaceholder()
                }
            }
            .frame(width: 60, height: 90)
            .clipShape(.rect(cornerRadius: Gutter.cardRadius))
            VStack(alignment: .leading, spacing: 4) {
                Text(item.manga.title)
                    .font(.headline)
                    .foregroundStyle(Ink.primary)
                Text(item.reason)
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, 12)
        .contentShape(.rect)
    }
}
