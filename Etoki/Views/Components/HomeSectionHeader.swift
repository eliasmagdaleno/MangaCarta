import SwiftUI

/// A Home section title with a "See all" link beside it, or beneath it at the largest text sizes.
struct HomeSectionHeader<Destination: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let title: String
    /// Spoken instead of "See all" when there is more to say, such as a count.
    var linkLabel = "See all"
    var linkIdentifier = ""
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 0))
        layout {
            InkSectionHeader(title)
            NavigationLink(destination: destination) {
                // The frame and content shape go on the label, or only the text is tappable (#326).
                Text("See all")
                    .font(.subheadline)
                    .foregroundStyle(Ink.seal)
                    .padding(.horizontal, Gutter.page)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .fixedSize()
            .accessibilityLabel(linkLabel)
            .accessibilityInputLabels(["See all", linkLabel])
            .accessibilityIdentifier(linkIdentifier)
        }
    }
}
