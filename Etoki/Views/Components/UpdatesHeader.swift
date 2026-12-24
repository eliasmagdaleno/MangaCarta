import SwiftUI

/// Home's "New chapters" heading: when saved titles were last checked, and the control that
/// checks them again.
struct UpdatesHeader: View {
    /// Titles with new chapters. "See all" appears only when there are some.
    let updatedTitles: Int
    let lastChecked: Date?
    let isRefreshing: Bool
    let refresh: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if updatedTitles > 0 {
                HomeSectionHeader(title: "New chapters",
                                  linkLabel: updatedTitles == 1 ? "See all, 1 update" : "See all \(updatedTitles) updates",
                                  linkIdentifier: "homeViewAllUpdates") {
                    UpdatesView()
                }
            } else {
                InkSectionHeader("New chapters").frame(minHeight: 44)
            }

            HStack(spacing: Gutter.rail) {
                Text(statusText)
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                // The 44-point frame goes on the label, with a content shape: a frame on the
                // button itself is laid out but not tappable (#326).
                Button(action: refresh) {
                    Label("Refresh Updates", systemImage: "arrow.clockwise")
                        .labelStyle(.iconOnly)
                        .font(.subheadline)
                        .foregroundStyle(isRefreshing ? Ink.tertiary : Ink.seal)
                        .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(isRefreshing)
                .accessibilityLabel(accessibilityLabel)
                .accessibilityHint("Checks saved titles for new chapters")
                .accessibilityIdentifier("updatesRefreshButton")
            }
            .padding(.horizontal, Gutter.page)
        }
    }

    private var statusText: String {
        if isRefreshing { return "Checking saved titles…" }
        guard let lastChecked else { return "Not checked yet" }
        let checked = "Last checked \(lastChecked.formatted(.relative(presentation: .named)))"
        return updatedTitles == 0 ? "No new chapters. \(checked)" : checked
    }

    private var accessibilityLabel: String {
        isRefreshing ? "Refreshing updates" : "Refresh updates. \(statusText)"
    }
}
