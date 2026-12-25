import SwiftUI

/// Private reading and the lock: who else can see what is read on this device.
struct PrivacySettingsSection: View {
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var lock: AppLock
    @State private var cannotLock = false

    var body: some View {
        Section {
            SettingsToggle(title: "Private reading", isOn: $history.isPrivate)
                .accessibilityIdentifier("settings.privateReading")
            SettingsToggle(title: "Lock Etoki", isOn: Binding(
                get: { lock.isEnabled },
                set: { enabled in Task { cannotLock = await !lock.setEnabled(enabled) } }
            ))
            .accessibilityIdentifier("settings.appLock")
        } footer: {
            SettingsFooter("""
                Private reading keeps chapters out of your history, MyAnimeList and AniList. \
                The lock asks for Face ID, Touch ID or your passcode. Notifications and widgets still show titles.
                """)
        }
        .alert("Set a passcode first", isPresented: $cannotLock) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The lock uses this device's passcode. Turn one on in iOS Settings, then try again.")
        }
    }
}
