import SwiftUI

/// What readers elsewhere think of a title: MyAnimeList's and AniList's scores, and AniList's
/// reviews one tap away.
struct RatingsSection: View {
    private let scores: [TitleScore]
    private let reviews: [AniListReception.Review]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isShowingReviews = false

    /// Nil when neither site has anything, so the page keeps no empty space for it.
    init?(detail: MyAnimeListMangaDetail?, reception: AniListReception?, showAdultContent: Bool) {
        scores = TitleScore.scores(mal: detail, aniList: reception)
        reviews = reception?.visibleReviews(showAdultContent: showAdultContent) ?? []
        if scores.isEmpty && reviews.isEmpty { return nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            InkSectionHeader("Ratings")
            Group {
                if dynamicTypeSize.isAccessibilitySize {
                    stacked
                } else {
                    // One row where it fits, so the chapters stay close.
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .center, spacing: 24) {
                            scoreLabels
                            Spacer(minLength: 0)
                            reviewsButton
                        }
                        stacked
                    }
                }
            }
            .padding(.horizontal, Gutter.page)
        }
        .sheet(isPresented: $isShowingReviews) { ReviewsSheet(reviews: reviews) }
    }

    private var scoreLabels: some View {
        ForEach(scores) { TitleScoreLabel(score: $0) }
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 14) {
            scoreLabels
            reviewsButton
        }
    }

    @ViewBuilder private var reviewsButton: some View {
        if !reviews.isEmpty {
            Button { isShowingReviews = true } label: {
                HStack(spacing: 4) {
                    Text("Reviews")
                    Image(systemName: "chevron.right").accessibilityHidden(true)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Ink.seal)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("readReviews")
        }
    }
}

extension View {
    /// Asks AniList about a title once its MyAnimeList id is known, and again if the id changes.
    func loadingReception(of malID: Int?, into reception: Binding<AniListReception?>) -> some View {
        modifier(ReceptionLoader(malID: malID, reception: reception))
    }
}

private struct ReceptionLoader: ViewModifier {
    let malID: Int?
    @Binding var reception: AniListReception?
    @Environment(\.aniListReception) private var fetch

    func body(content: Content) -> some View {
        content.task(id: malID) {
            guard let malID else { reception = nil; return }
            let answer = await fetch(malID)
            if !Task.isCancelled { reception = answer }
        }
    }
}

private struct TitleScoreLabel: View {
    let score: TitleScore

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(score.value).font(.inkDisplay(26)).foregroundStyle(Ink.primary)
                Text("/ \(score.outOf)").font(.footnote).foregroundStyle(Ink.secondary)
            }
            Text(score.site).font(.footnote.weight(.semibold)).foregroundStyle(Ink.primary)
            if let count = score.countText {
                Text(count).font(.caption).foregroundStyle(Ink.secondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(score.accessibilityLabel)
        .accessibilityIdentifier("titleScore")
    }
}

/// AniList members' one-line summaries. Tapping one opens the whole review on AniList.
private struct ReviewsSheet: View {
    let reviews: [AniListReception.Review]
    @Environment(\.dismiss) private var dismiss
    @State private var opened: AniListReception.Review?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(reviews) { review in
                        Button { opened = review } label: { row(review) }
                            .accessibilityHint("Opens the full review on AniList")
                            .accessibilityIdentifier("review")
                    }
                } footer: {
                    Text("Written by AniList members, most helpful first. Reviews can contain spoilers.")
                }
            }
            .navigationTitle("Reviews")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(item: $opened) { SafariView(url: $0.url).ignoresSafeArea() }
        }
    }

    private func row(_ review: AniListReception.Review) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(review.summary)
                .font(.body)
                .foregroundStyle(Ink.primary)
                .multilineTextAlignment(.leading)
            Text(byline(review))
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .multilineTextAlignment(.leading)
        }
        .padding(.vertical, 4)
    }

    private func byline(_ review: AniListReception.Review) -> String {
        [review.score.map { "\($0) out of 100" }, review.author.map { "by \($0)" },
         review.votes > 0 ? "\(review.helpful) of \(review.votes) found this helpful" : nil]
            .compactMap { $0 }.joined(separator: " · ")
    }
}
