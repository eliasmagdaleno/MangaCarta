import SwiftUI

/// A title's synopsis, clipped to four lines until opened. Its own view, so the text is prepared
/// again only when it changes and not each time the page around it does.
struct SynopsisSection: View {
    let raw: String
    @State private var isExpanded = false

    var body: some View {
        let text = SynopsisText.readable(raw)
        VStack(alignment: .leading, spacing: 10) {
            InkSectionHeader("Synopsis")
            VStack(alignment: .leading, spacing: 8) {
                Text(text.characters.isEmpty ? "No synopsis available." : text)
                    .font(.body)
                    .foregroundStyle(Ink.secondary)
                    .lineSpacing(3)
                    .lineLimit(isExpanded ? nil : 4)

                // Only offer the toggle when the text is long enough to clip.
                if text.characters.count > 220 {
                    Button {
                        withAnimation(.snappy(duration: 0.22)) { isExpanded.toggle() }
                    } label: {
                        HStack(spacing: 4) {
                            Text(isExpanded ? "Show less" : "Show more")
                            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        }
                        .font(.inkMeta(11, weight: .semibold))
                        .foregroundStyle(Ink.seal)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Gutter.page)
        }
    }
}
