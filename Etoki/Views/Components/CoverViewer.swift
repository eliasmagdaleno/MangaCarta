//
//  CoverViewer.swift
//  Etoki
//
//  The title page's cover, and the full-screen view it lifts into: a thin book the reader
//  turns by dragging (`DESIGN.md`, "Rotating Cover"). The arithmetic is in `CoverTurn`.
//

import SceneKit
import SwiftUI

// MARK: - On the title page

/// The cover plate in the title page's hero. Tapping it lifts it into `CoverViewer`.
struct LiftableCover: View {
    let manga: Manga
    /// The Listing being read, which is asked for more covers first.
    let serving: ListingKey
    let size: CGSize
    let spineOnRight: Bool

    @EnvironmentObject private var coverChoices: CoverChoiceStore
    /// Observed so a Source that comes or goes changes the cover while the page is up.
    @EnvironmentObject private var registry: SourceRegistry
    /// Kept here rather than on the page: it changes on every scroll step.
    @State private var frame: CGRect = .zero
    @State private var isPresented = false
    /// The plate leaves the page while the book is up, so there is never a second copy of it.
    @State private var isLifted = false

    var body: some View {
        let candidates = coverChoices.candidates(for: ListingKey(manga), ownURL: manga.coverURL)
        // Stays while the book is up: going back to the usual cover can leave nothing to show.
        if !candidates.isEmpty || isPresented {
            Button { setPresented(true) } label: { plate(candidates) }
                .buttonStyle(.plain)
                .accessibilityLabel("View cover")
                .accessibilityIdentifier("detailCover")
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
                .fullScreenCover(isPresented: $isPresented, onDismiss: { isLifted = false }, content: {
                    CoverViewer(manga: manga, serving: serving, candidates: candidates,
                                source: frame, spineOnRight: spineOnRight, isLifted: $isLifted, close: { setPresented(false) })
                        .presentationBackground(.clear)
                })
        } else {
            // Nothing to lift. The title beside it names the work.
            plate(candidates).accessibilityHidden(true)
        }
    }

    private func plate(_ candidates: [CoverCandidate]) -> some View {
        CachedAsyncImage(candidates: candidates) { phase in
            let art = art(phase, isWaiting: !candidates.isEmpty)
            art
                // Before the shadow: a filled image is still tappable where the clip hides it.
                .contentShape(RoundedRectangle(cornerRadius: Gutter.cardRadius))
                .shadow(color: .black.opacity(0.18), radius: 8, x: 0, y: 4)
                .opacity(isLifted ? 0 : 1)
                // An overlay, so the book still lifts from the cover's own frame.
                .overlay(alignment: .top) {
                    CoverReflection(plate: art)
                        .offset(y: size.height + CoverReflection<EmptyView>.gap)
                        .opacity(isLifted ? 0 : 1)
                        .animation(.easeOut(duration: 0.25), value: isLifted)
                }
        }
    }

    private func art(_ phase: AsyncImagePhase, isWaiting: Bool) -> some View {
        Group {
            switch phase {
            case .success(let img): img.resizable().scaledToFill()
            case .empty: CoverPlaceholder(showsSpinner: isWaiting)
            default: CoverPlaceholder()
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: Gutter.cardRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Gutter.cardRadius)
                .strokeBorder(Ink.hairline, lineWidth: 1)
        )
    }

    /// The viewer makes its own entrance, so the system's slide is turned off.
    private func setPresented(_ presented: Bool) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { isPresented = presented }
    }
}

// MARK: - Full screen

struct CoverViewer: View {
    let manga: Manga
    let serving: ListingKey
    /// The images to try, best first. Changes when the reader chooses a cover.
    let candidates: [CoverCandidate]
    /// Where the plate sits on the page, in global coordinates.
    let source: CGRect
    let spineOnRight: Bool
    @Binding var isLifted: Bool
    let close: () -> Void

    @Environment(\.imageCache) private var imageCache
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var registry: SourceRegistry
    @EnvironmentObject private var works: WorkStore
    @StateObject private var covers = CoverOptionsModel()
    @State private var isChoosing = false
    @State private var image: UIImage?
    @State private var isLoading = true
    @State private var turn = CoverTurn()
    @State private var grip: Grip?
    @GestureState private var isDragging = false
    /// 0 on the page, 1 full screen.
    @State private var lift: Double = 0
    @State private var isClosing = false
    /// Nil for the moment it takes to load. The flat cover stands in for it.
    @State private var model: CoverBookModel?

    private struct Grip {
        /// The angle and finger position when the drag took hold.
        let angle: Double
        let x: CGFloat
        /// When the finger last moved.
        var moved: Date
    }

    var body: some View {
        GeometryReader { geo in
            let book = bookFrame(in: geo.size)
            ZStack {
                Ink.background
                    .opacity(reduceMotion ? 1 : lift)
                    .ignoresSafeArea()
                TimelineView(.animation(paused: !turn.isSettling)) { timeline in
                    CoverBook(lift: reduceMotion ? 1 : lift,
                              angle: turn.angle(at: timeline.date),
                              source: localSource(in: geo),
                              destination: book,
                              image: image,
                              isLoading: isLoading,
                              model: model)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { turn.faceForward(at: .now, animated: !reduceMotion) }
            .gesture(drag(across: book.width))
            .accessibilityHidden(true)
            // Outside the gestures: inside, it merges with them and VoiceOver outlines the
            // whole screen. Centered by the overlay, as the book is.
            .overlay { spokenCover(size: book.size).allowsHitTesting(false) }
            .overlay(alignment: .top) {
                HStack(alignment: .top, spacing: Gutter.rail) {
                    if !covers.options.isEmpty { chooseButton }
                    Spacer(minLength: 0)
                    closeButton
                }
                .padding(.horizontal, Gutter.page)
                .padding(.top, 8)
                .clearOfWindowControls()
                .opacity(reduceMotion ? 1 : lift)
            }
        }
        // Under Reduce Motion the whole view fades in and out in place.
        .opacity(reduceMotion ? lift : 1)
        .onAppear(perform: open)
        .task {
            let loaded = await CoverBookModel.load()
            loaded?.dress(in: jacket)
            model = loaded
        }
        .onChange(of: jacket) { _, jacket in model?.dress(in: jacket) }
        .task(id: candidates.map { ImageCache.identity(for: $0.url, pagePolicy: $0.pagePolicy) }) { await load() }
        .task {
            let listing = ListingKey(manga)
            let others = works.workId(for: listing).flatMap { works.work($0)?.listings } ?? []
            await covers.load(serving: serving, others: others, registry: registry)
        }
        .sheet(isPresented: $isChoosing) { CoverPicker(manga: manga, covers: covers) }
        .task(id: turn) {
            guard turn.isSettling else { return }
            try? await Task.sleep(for: .seconds(CoverTurn.settleDuration))
            if !Task.isCancelled { turn.finishSettling() }
        }
        .onChange(of: isDragging) { _, dragging in
            // Also runs when the system cancels a drag, which never reaches `onEnded`.
            if !dragging { grip = nil }
        }
    }

    // MARK: Pieces

    /// What VoiceOver gets in place of the book: one image with the gestures as actions.
    private func spokenCover(size: CGSize) -> some View {
        Color.clear
            .frame(width: size.width, height: size.height)
            .contentShape(.accessibility, Rectangle())
            .accessibilityElement()
            .accessibilityLabel("Cover of \(manga.title)")
            .accessibilityValue(turn.facing.rawValue)
            .accessibilityAddTraits(.isImage)
            .accessibilityIdentifier("coverBook")
            .accessibilityAction(named: "Turn over") { turn.turnOver(at: .now, animated: !reduceMotion) }
            .accessibilityAction(named: "Face forward") { turn.faceForward(at: .now, animated: !reduceMotion) }
            .accessibilityActions {
                if !covers.options.isEmpty { Button("Choose cover") { isChoosing = true } }
            }
            .accessibilityAction(named: "Close", dismissCover)
            .accessibilityAction(.escape, dismissCover)
    }

    /// Shown only when a Source offers more covers (ADR-0031).
    private var chooseButton: some View {
        Button { isChoosing = true } label: {
            Text("Choose cover")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Ink.primary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(minHeight: 44)
                .background(RoundedRectangle(cornerRadius: Gutter.cardRadius).fill(Ink.surface))
                .overlay(RoundedRectangle(cornerRadius: Gutter.cardRadius).strokeBorder(Ink.hairline, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: Gutter.cardRadius))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("chooseCoverButton")
    }

    private var closeButton: some View {
        Button(action: dismissCover) {
            Image(systemName: "xmark")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Ink.primary)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Ink.surface))
                .overlay(Circle().strokeBorder(Ink.hairline, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        .accessibilityLabel("Close cover")
        .accessibilityInputLabels(["Close", "Close cover"])
        .accessibilityIdentifier("coverCloseButton")
    }

    private var jacket: CoverJacket {
        CoverJacket(image: image, title: manga.title, spineOnRight: spineOnRight,
                    isLoading: isLoading, isDark: colorScheme == .dark)
    }

    // MARK: Layout

    /// As large as fits with room for the near edge, which perspective enlarges mid-turn.
    private func bookFrame(in available: CGSize) -> CGRect {
        let aspect = jacket.aspect
        let height = min(available.height * 0.8, available.width * 0.74 / aspect)
        let size = CGSize(width: height * aspect, height: height)
        return CGRect(x: (available.width - size.width) / 2, y: (available.height - size.height) / 2,
                      width: size.width, height: size.height)
    }

    private func localSource(in geo: GeometryProxy) -> CGRect {
        let origin = geo.frame(in: .global).origin
        return source.offsetBy(dx: -origin.x, dy: -origin.y)
    }

    // MARK: Actions

    /// Dragging across the book's width turns it half way round.
    private func drag(across width: CGFloat) -> some Gesture {
        let degreesPerPoint = 180 / max(width, 1)
        return DragGesture()
            .updating($isDragging) { _, dragging, _ in dragging = true }
            .onChanged { value in
                guard !isClosing else { return }
                var held = grip ?? Grip(angle: turn.angle(at: .now), x: value.location.x, moved: value.time)
                held.moved = value.time
                grip = held
                turn.hold(held.angle + (value.location.x - held.x) * degreesPerPoint)
            }
            .onEnded { value in
                guard !isClosing else { return }
                // A finger that stopped before lifting is not a flick, but the gesture still
                // reports the speed it had when it last moved.
                let stopped = grip.map { value.time.timeIntervalSince($0.moved) > 0.1 } ?? true
                turn.release(velocity: stopped ? 0 : value.velocity.width * degreesPerPoint,
                             at: .now, animated: !reduceMotion)
            }
    }

    private func open() {
        // Whichever the plate is showing: a chosen cover that failed to load is not in memory.
        image = candidates.lazy.compactMap { imageCache.image(for: $0.url, pagePolicy: $0.pagePolicy) }.first
        if !reduceMotion { isLifted = true }
        withAnimation(.easeInOut(duration: reduceMotion ? 0.2 : 0.4)) { lift = 1 }
    }

    private func dismissCover() {
        guard !isClosing else { return }
        isClosing = true
        // `CoverBook` unwinds the angle along with the lift, by the shorter way round.
        turn.hold(CoverTurn.wrapped(turn.angle(at: .now)))
        withAnimation(.easeInOut(duration: reduceMotion ? 0.2 : 0.35)) {
            lift = 0
        } completion: {
            isLifted = false
            close()
        }
    }

    private func load() async {
        isLoading = true
        var loaded: UIImage?
        for candidate in candidates where loaded == nil {
            loaded = await imageCache.loadImage(for: candidate.url, pagePolicy: candidate.pagePolicy)
            guard !Task.isCancelled else { return }
        }
        // The last cover stays up until its replacement is ready.
        image = loaded
        isLoading = false
    }
}

// MARK: - The book

/// The book between its place on the page (`lift` 0) and full screen (`lift` 1).
/// `Animatable`, so its size and position are worked out again on every frame.
private struct CoverBook: View, Animatable {
    var lift: Double
    let angle: Double
    let source: CGRect
    let destination: CGRect
    let image: UIImage?
    let isLoading: Bool
    let model: CoverBookModel?
    @State private var isDrawn = false

    /// Room round the book for its near edge, which perspective enlarges mid-turn.
    private static let room = 1.24

    var animatableData: Double {
        get { lift }
        set { lift = newValue }
    }

    var body: some View {
        // On the page it fills the plate and is cropped by it, as the flat cover is.
        let filling = max(source.width / max(destination.width, 1), source.height / max(destination.height, 1))
        let canvas = CGSize(width: destination.width + destination.height * (Self.room - 1),
                            height: destination.height * Self.room)
        // Grows slowly at first, so the plate's round corners ease away with the lift.
        let spare = pow(lift, 1.5)
        ZStack {
            if !isDrawn { flatCover }
            if let model {
                CoverBookScene(model: model, angle: angle * lift, bookHeightShare: 1 / Self.room, isDrawn: $isDrawn)
                    .frame(width: canvas.width, height: canvas.height)
            }
            if image == nil, isLoading { ProgressView().tint(Ink.seal) }
        }
        .scaleEffect(between(filling, 1))
        .frame(width: between(source.width, destination.width) + (canvas.width - destination.width) * spare,
               height: between(source.height, destination.height) + (canvas.height - destination.height) * spare)
        .clipShape(RoundedRectangle(cornerRadius: between(Gutter.cardRadius, 0)))
        .compositingGroup()
        .shadow(color: .black.opacity(0.18), radius: 8, x: 0, y: 4)
        .position(x: between(source.midX, destination.midX), y: between(source.midY, destination.midY))
    }

    private func between(_ page: CGFloat, _ full: CGFloat) -> CGFloat { page + (full - page) * lift }

    /// Shown until the book has drawn its first frame, which looks the same facing forward.
    private var flatCover: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                CoverPlaceholder()
            }
        }
        .frame(width: destination.width, height: destination.height)
        .clipped()
    }
}

/// Draws the book. It redraws only when something about the book changes.
private struct CoverBookScene: UIViewRepresentable {
    let model: CoverBookModel
    let angle: Double
    let bookHeightShare: CGFloat
    @Binding var isDrawn: Bool

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.delegate = context.coordinator
        view.scene = model.scene
        view.pointOfView = model.camera
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 120
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        // SceneKit would otherwise ease toward each angle behind the finger.
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        model.frame(bookHeightShare: bookHeightShare)
        model.turn(to: angle)
        SCNTransaction.commit()
    }

    func makeCoordinator() -> FirstFrame { FirstFrame { isDrawn = true } }

    /// SceneKit calls this from its own drawing thread.
    final class FirstFrame: NSObject, SCNSceneRendererDelegate {
        private let report: @MainActor () -> Void
        private var isReported = false

        init(report: @escaping @MainActor () -> Void) { self.report = report }

        func renderer(_ renderer: SCNSceneRenderer, didRenderScene scene: SCNScene, atTime time: TimeInterval) {
            guard !isReported else { return }
            isReported = true
            // Drawn is not yet on screen, so the flat cover stays a few frames longer.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [report] in
                MainActor.assumeIsolated { report() }
            }
        }
    }
}
