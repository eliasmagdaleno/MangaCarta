import SwiftUI

/// Home's first card: the last title read, where the reader stopped, and one button.
struct ContinueReadingCard: View {
    @EnvironmentObject private var registry: SourceRegistry
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let item: ContinueReading
    let action: () -> Void

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
        layout {
            cover
            VStack(alignment: .leading, spacing: 12) {
                summary
                button
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Ink.surface))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Ink.hairline, lineWidth: 1))
        // A phone-width card on iPad: stretched, the button and bar run the whole window.
        .frame(maxWidth: 520, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("continueReadingCard")
    }

    private var cover: some View {
        CachedAsyncImage(url: item.entry.coverURL,
                         pagePolicy: registry.coverImagePolicy(for: item.entry.sourceId)) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                CoverPlaceholder()
            }
        }
        .frame(width: 92, height: 132)
        .clipShape(.rect(cornerRadius: Gutter.cardRadius))
        .overlay(RoundedRectangle(cornerRadius: Gutter.cardRadius).strokeBorder(Ink.hairline, lineWidth: 1))
        .accessibilityHidden(true)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Continue reading")
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
            Text(item.entry.mangaTitle)
                .font(.inkDisplay(20))
                .foregroundStyle(Ink.primary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
            Text(item.detail)
                .font(.inkMeta(12))
                .foregroundStyle(Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let progress = item.progress {
                GeometryReader { geometry in
                    Capsule().fill(Ink.hairline)
                        .overlay(alignment: .leading) {
                            Capsule().fill(Ink.seal).frame(width: geometry.size.width * progress)
                        }
                }
                .frame(height: 4)
                .padding(.top, 4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Continue reading, \(item.entry.mangaTitle), \(item.detail)")
        .accessibilityAddTraits(.isHeader)
    }

    private var button: some View {
        Button(action: action) {
            Text(item.actionTitle)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 12).fill(Ink.sealFill))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint(item.entry.mangaTitle)
        .accessibilityIdentifier("continueReadingButton")
    }
}
