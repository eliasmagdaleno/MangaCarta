import SwiftUI

/// The other names a title goes by, so one found as "Omniscient Reader" can be recognised on the
/// page of "Jeonjijeok Dokja Sijeom". Clipped to two lines until opened.
struct OtherNamesSection: View {
    let names: [String]
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Also known as")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Ink.primary)
                .accessibilityAddTraits(.isHeader)
            Text(isExpanded ? names.joined(separator: "\n") : names.joined(separator: " · "))
                .font(.subheadline)
                .foregroundStyle(Ink.secondary)
                .lineSpacing(isExpanded ? 4 : 2)
                // One or two names have no button to open them, so they are never cut.
                .lineLimit(isExpanded || names.count <= 2 ? nil : 2)
                .textSelection(.enabled)
                .accessibilityIdentifier("otherNames")
            if names.count > 2 {
                Button(isExpanded ? "Show fewer names" : "Show all \(names.count) names") {
                    withAnimation(.snappy(duration: 0.22)) { isExpanded.toggle() }
                }
                .font(.inkMeta(11, weight: .semibold))
                .foregroundStyle(Ink.seal)
                .buttonStyle(.plain)
                .frame(minHeight: 44)
            }
        }
        .padding(.horizontal, Gutter.page)
    }
}
