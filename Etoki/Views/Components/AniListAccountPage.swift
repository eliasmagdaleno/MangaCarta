import SwiftUI

/// The AniList page of Settings. Like MyAnimeList's, it is the only place the account shows: no
/// reading screen mentions sync.
struct AniListAccountPage: View {
    @EnvironmentObject private var account: AniListAccountStore

    var body: some View {
        SettingsList {
            if let message = account.message {
                Section { Text(message).font(.footnote).foregroundStyle(Ink.primary) }
            }
            switch account.state {
            case .signedOut:
                Section {
                    SettingsActionRow(title: "Sign in") { Task { await account.signIn() } }
                } footer: {
                    SettingsFooter("Sign in to send your reading progress to AniList. Only chapters you finish in "
                                   + "the reader are sent, and your library stays on this device either way.")
                }
            case .signingIn:
                Section {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Signing in…").foregroundStyle(Ink.primary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Signing in to AniList")
                }
            case .signedIn(let user):
                signedIn(user)
            case .signInAgain(let user):
                Section { identity(user) }
                Section {
                    queue
                    SettingsActionRow(title: "Sign in again") { Task { await account.signIn() } }
                } footer: {
                    SettingsFooter("AniList asks for a new sign-in once a year. Your reading is on this device, and "
                                   + "anything waiting is sent once you are signed in.")
                }
                Section { signOut }
            }
        }
        .navigationTitle("AniList")
        .navigationBarTitleDisplayMode(.inline)
        .task { account.refreshSummary() }
    }

    @ViewBuilder
    private func signedIn(_ user: MALUserIdentity) -> some View {
        Section { identity(user) }
        Section {
            SettingsToggle(title: "Sync reading progress", isOn: $account.syncsProgress)
            SettingsToggle(title: "Automatically add new titles", isOn: $account.addsTitles)
        } footer: {
            if !account.syncsProgress {
                SettingsFooter("Sync is off. Chapters you finish now are not sent later. Anything already "
                               + "waiting is sent when you turn it back on.")
            }
        }
        if !account.summary.isEmpty {
            Section {
                queue
                SettingsActionRow(title: "Retry now") { account.retryNow() }
            }
        }
        Section { signOut }
    }

    private var signOut: some View {
        SettingsActionRow(title: "Sign out on this device", role: .destructive) { account.signOut() }
    }

    private func identity(_ user: MALUserIdentity) -> some View {
        HStack(spacing: 12) {
            if let url = user.pictureURL {
                CachedAsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image.resizable().scaledToFill()
                    } else {
                        Circle().fill(Ink.hairline)
                    }
                }
                .frame(width: 28, height: 28)
                .clipShape(Circle())
                .accessibilityHidden(true)
            }
            Text(user.name).fontWeight(.medium).foregroundStyle(Ink.primary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Signed in as \(user.name)")
    }

    @ViewBuilder
    private var queue: some View {
        let lines = account.summary.lines(service: "AniList")
        if !lines.isEmpty {
            Text(lines.joined(separator: "\n"))
                .font(.footnote)
                .foregroundStyle(Ink.secondary)
                .accessibilityLabel("Sync queue")
                .accessibilityValue(lines.joined(separator: ", "))
        }
    }
}
