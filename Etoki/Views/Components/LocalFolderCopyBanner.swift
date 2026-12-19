import SwiftUI

struct LocalFolderCopyBanner: View {
    @ObservedObject var coordinator: LocalFolderCoordinator
    var body: some View {
        if case .scanning(let completed, let total, let name) = coordinator.status, let name {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 12) {
                    ProgressView()
                    Text("Copying \(completed + 1) of \(total), \(name)")
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityValue("\(completed + 1) of \(total)")
                }
                Button("Cancel", action: coordinator.cancelByReader)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel("Cancel copying from \(coordinator.folder?.displayName ?? "watched folder")")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .tint(Ink.seal)
            .background(Ink.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Ink.hairline, lineWidth: 1))
            .padding(.horizontal, Gutter.page)
        }
    }
}
