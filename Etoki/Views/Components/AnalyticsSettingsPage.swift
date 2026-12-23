import SwiftUI

struct AnalyticsSettingsPage: View {
    static let privacyPolicyURL = URL(string: "https://eliasmagdaleno.github.io/MangaCarta/privacy/")!
    @EnvironmentObject private var consent: AnalyticsConsentStore
    @EnvironmentObject private var analytics: AnalyticsRecorder

    var body: some View {
        SettingsList {
            Section {
                SettingsToggle(title: "Share usage to improve recommendations", isOn: collectingBinding)
                    .accessibilityIdentifier("analyticsToggle")
                SettingsLink(title: "What is sent", destination: .analyticsSent, identifier: "analyticsWhatIsSent")
            } footer: {
                SettingsFooter("Saved and finished titles, by MyAnimeList and AniList number, and which features you use. "
                               + "Never names, searches, your files, or adult titles.")
            }
            Section {
                SettingsActionRow(title: "Reset analytics ID", action: analytics.resetAnalyticsID)
                    .accessibilityIdentifier("analyticsReset")
                SettingsActionRow(title: "Delete my analytics data", role: .destructive) { showingDelete = true }
                    .accessibilityIdentifier("analyticsDelete")
                    .confirmationDialog("Delete analytics data?", isPresented: $showingDelete) {
                        Button("Delete", role: .destructive, action: analytics.deleteMyData)
                    } message: {
                        Text("This turns analytics off and asks the server to delete everything stored under your analytics ID. "
                             + "Deleted data stays in the server's restore history for up to 30 days, then it is gone.")
                    }
            }
            Section {
                Link(destination: Self.privacyPolicyURL) {
                    Text("Privacy policy").foregroundStyle(Ink.seal)
                }
                .accessibilityIdentifier("analyticsPrivacyPolicy")
            }
        }
        .navigationTitle("Privacy and usage sharing")
        .navigationBarTitleDisplayMode(.inline)
    }

    @State private var showingDelete = false

    private var collectingBinding: Binding<Bool> {
        Binding(get: { consent.isCollecting }, set: consent.setCollecting)
    }
}

struct AnalyticsSentView: View {
    @EnvironmentObject private var analytics: AnalyticsRecorder

    var body: some View {
        SettingsList {
            if analytics.events.isEmpty {
                Text("Nothing is waiting to be sent.")
                    .foregroundStyle(Ink.secondary)
            } else {
                ForEach(Array(analytics.events.reversed().enumerated()), id: \.offset) { _, envelope in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(envelope.event.plainDescription)
                        Text(envelope.day)
                            .font(.caption)
                            .foregroundStyle(Ink.secondary)
                    }
                    .accessibilityIdentifier("analyticsEventRow")
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Analytics ID")
                    .font(.caption)
                    .foregroundStyle(Ink.secondary)
                Text(analytics.installID?.uuidString ?? "None yet")
                    .font(.system(.footnote, design: .monospaced))
                    .textSelection(.enabled)
                    .accessibilityLabel("Analytics ID")
                    .accessibilityValue(analytics.installID?.uuidString ?? "None yet")
                    .accessibilityIdentifier("analyticsInstallID")
            }
        }
        .navigationTitle("What is sent")
        .navigationBarTitleDisplayMode(.inline)
    }
}
