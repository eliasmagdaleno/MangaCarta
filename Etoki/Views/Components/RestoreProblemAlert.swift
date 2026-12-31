import SwiftUI

/// Says at launch that a restore did not happen. The Backup page is not open then.
struct RestoreProblemAlert: ViewModifier {
    @ObservedObject var backup: LibraryBackupController

    func body(content: Content) -> some View {
        content.alert("Your backup was not restored", isPresented: isPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(backup.restoreProblem ?? "")
        }
    }

    private var isPresented: Binding<Bool> {
        Binding(get: { backup.restoreProblem != nil }, set: { if !$0 { backup.restoreProblem = nil } })
    }
}
