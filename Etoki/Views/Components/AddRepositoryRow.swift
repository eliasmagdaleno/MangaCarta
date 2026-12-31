import SwiftUI

/// Says how to get more places to read, with a button that opens that page in Settings.
struct AddRepositoryRow: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openAddRepository) private var openAddRepository

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Add a repository in Settings to add more places to read.")
                .foregroundStyle(Ink.secondary)
            Button {
                dismiss()
                openAddRepository()
            } label: {
                Text("Add a repository")
                    .foregroundStyle(Ink.seal)
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("addRepositoryLink")
        }
    }
}
