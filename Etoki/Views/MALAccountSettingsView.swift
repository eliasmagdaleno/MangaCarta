//
//  MALAccountSettingsView.swift
//  Etoki
//
//  The MyAnimeList page of Settings. Every branch it renders is decided in
//  `MALAccountPresentation`, which has its own tests — this file is layout, Ink styling, and
//  the three user actions.
//
//  Sign-in is optional and nothing here is on the reading path. No reader screen ever shows
//  a sync banner; this page is the only place the account is visible.
//

import SwiftUI

struct MALAccountSettingsView: View {
    @EnvironmentObject private var account: MALAccountStore
    @EnvironmentObject private var analytics: AnalyticsRecorder
    @State private var signOutFailed = false

    private var presentation: MALAccountPresentation {
        MALAccountPresentation.make(state: account.state,
                                    summary: account.syncSummary,
                                    toggles: account.syncToggles)
    }

    var body: some View {
        SettingsList {
            if let message = presentation.inlineError {
                // Inline and nonmodal by design, and never a server body: `message` comes
                // from the account store's own fixed strings.
                Section { Text(message).font(.footnote).foregroundStyle(Ink.primary) }
            }
            switch presentation.section {
            case .signedOut:
                signedOut
            case .authorizing:
                authorizing
            case let .signedIn(profile, syncEnabled, automaticallyAddsTitles, summary, isRefreshing):
                signedIn(profile: profile,
                         syncEnabled: syncEnabled,
                         automaticallyAddsTitles: automaticallyAddsTitles,
                         summary: summary,
                         isRefreshing: isRefreshing)
            case let .reauthorizationRequired(profile, summary):
                reauthorization(profile: profile, summary: summary)
            }
            Section {
                SettingsLink(title: "Import my list", destination: .importMyAnimeList, identifier: "settings.importMyAnimeList")
            } footer: {
                SettingsFooter("Find the titles on your MyAnimeList list on a Source you added, and save them to your Library.")
            }
        }
        .navigationTitle("MyAnimeList")
        .navigationBarTitleDisplayMode(.inline)
        .task { account.refreshSyncSummary() }
        .alert("Sign in as a different account?", isPresented: switchAlertBinding) {
            Button("Delete queued updates", role: .destructive) {
                try? account.confirmAccountSwitchDeletion()
            }
            Button("Keep them", role: .cancel) { account.dismissAccountSwitch() }
        } message: {
            // The count, never the titles: this is somebody else's reading.
            Text(switchMessage)
        }
        .alert("Could not sign out", isPresented: $signOutFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Your MyAnimeList credential could not be removed from this device. "
                 + "Please try again.")
        }
    }

    // MARK: States

    private var signedOut: some View {
        Section {
            SettingsActionRow(title: "Sign in") { Task { await account.signIn() } }
        } footer: {
            SettingsFooter("Sign in to send your reading progress to MyAnimeList. "
                           + "Only chapters you finish in the reader are sent, and your library stays "
                           + "on this device either way.")
        }
    }

    private var authorizing: some View {
        Section {
            HStack(spacing: 12) {
                ProgressView()
                Text("Signing in…").foregroundStyle(Ink.primary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Signing in to MyAnimeList")
        }
    }

    @ViewBuilder
    private func signedIn(profile: MALUserIdentity,
                          syncEnabled: Bool,
                          automaticallyAddsTitles: Bool,
                          summary: MALSyncSummary,
                          isRefreshing: Bool) -> some View {
        Section { identityRow(profile, isBusy: isRefreshing) }
        Section {
            SettingsToggle(title: "Sync reading progress", isOn: Binding(
                get: { syncEnabled },
                set: { enabled in
                    if enabled != syncEnabled { analytics.settingChanged(.malSync, .on(enabled)) }
                    account.setSyncEnabled(enabled)
                }))
            SettingsToggle(title: "Automatically add new titles", isOn: Binding(
                get: { automaticallyAddsTitles },
                set: { account.setAutomaticallyAddsTitles($0) }))
        } footer: {
            if !syncEnabled {
                SettingsFooter("Sync is off. Finished chapters stay on this device, and anything "
                               + "already queued waits until you turn it back on.")
            }
        }
        // Disabled mid-refresh: a second authorization while one is in flight is
        // the one action here that could strand a half-adopted account.
        Section {
            queueLines(summary)
            SettingsActionRow(title: "Retry now") { account.retryNow() }
                .disabled(isRefreshing || summary.isEmpty)
                .opacity(isRefreshing || summary.isEmpty ? 0.5 : 1)
        }
        Section { signOutRow.disabled(isRefreshing) }
    }

    @ViewBuilder
    private func reauthorization(profile: MALUserIdentity?, summary: MALSyncSummary) -> some View {
        if let profile { Section { identityRow(profile, isBusy: false) } }
        Section {
            queueLines(summary)
            SettingsActionRow(title: "Sign in again") { Task { await account.signIn() } }
        } footer: {
            SettingsFooter("MyAnimeList needs you to sign in again. Nothing has been lost: your "
                           + "reading is on this device, and anything queued will send once you are "
                           + "signed back in.")
        }
        Section { signOutRow }
    }

    // MARK: Pieces

    private var signOutRow: some View {
        SettingsActionRow(title: "Sign out on this device", role: .destructive) {
            Task {
                do { try await account.signOut() } catch { signOutFailed = true }
            }
        }
    }

    private func identityRow(_ profile: MALUserIdentity, isBusy: Bool) -> some View {
        HStack(spacing: 12) {
            avatar(profile)
            Text(profile.name)
                .fontWeight(.medium)
                .foregroundStyle(Ink.primary)
            Spacer()
            if isBusy {
                ProgressView()
                    .accessibilityLabel("Refreshing your MyAnimeList session")
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Signed in as \(profile.name)")
    }

    @ViewBuilder
    private func avatar(_ profile: MALUserIdentity) -> some View {
        if let url = profile.pictureURL {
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
    }

    @ViewBuilder
    private func queueLines(_ summary: MALSyncSummary) -> some View {
        if !summary.lines.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(summary.lines, id: \.self) { line in
                    Text(line)
                        .font(.footnote)
                        .foregroundStyle(Ink.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Sync queue")
            .accessibilityValue(summary.lines.joined(separator: ", "))
        }
    }

    // MARK: Account switch

    private var switchAlertBinding: Binding<Bool> {
        Binding(get: { account.pendingAccountSwitch != nil },
                set: { if !$0 { account.dismissAccountSwitch() } })
    }

    private var switchMessage: String {
        let pending = account.pendingAccountSwitch?.pendingCount ?? 0
        let updates = pending == 1 ? "1 update" : "\(pending) updates"
        return "Another MyAnimeList account still has \(updates) queued on this device. "
            + "They will never be sent to this account. Delete them, or keep them in case "
            + "that account signs in again."
    }
}
