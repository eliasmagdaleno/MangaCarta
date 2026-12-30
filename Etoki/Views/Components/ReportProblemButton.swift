import MessageUI
import SwiftUI
import UIKit

/// Opens the reader's mail app with a `ProblemReport` draft. Without a mail account, or when
/// nothing opens the link, a sheet shows the address and the same text to copy instead.
struct ReportProblemButton<Label: View>: View {
    let report: ProblemReport
    @ViewBuilder let label: () -> Label
    @Environment(\.openURL) private var openURL
    @Environment(\.showReportAddress) private var showReportAddress

    var body: some View {
        Button {
            // Mail opens on its account setup screen when it has no account, so check first.
            guard MFMailComposeViewController.canSendMail(), let url = report.mailURL else {
                showReportAddress(report)
                return
            }
            openURL(url) { accepted in
                if !accepted { showReportAddress(report) }
            }
        } label: {
            label()
        }
        .accessibilityHint("Starts an email you can check before sending")
    }
}

private struct ShowReportAddressKey: EnvironmentKey {
    static let defaultValue: @MainActor (ProblemReport) -> Void = { _ in }
}

private extension EnvironmentValues {
    var showReportAddress: @MainActor (ProblemReport) -> Void {
        get { self[ShowReportAddressKey.self] }
        set { self[ShowReportAddressKey.self] = newValue }
    }
}

private struct ReportAddressPresenter: ViewModifier {
    private struct Shown: Identifiable {
        let id = UUID()
        let report: ProblemReport
    }

    @State private var shown: Shown?

    func body(content: Content) -> some View {
        content
            .environment(\.showReportAddress) { shown = Shown(report: $0) }
            .sheet(item: $shown) { ReportAddressSheet(report: $0.report) }
    }
}

extension View {
    /// Shows the address sheet for every `ReportProblemButton` inside. Settings puts it around both
    /// of its iPad layouts, because a sheet held by a row closes when the layout changes.
    func presentsReportAddress() -> some View { modifier(ReportAddressPresenter()) }
}

private struct ReportAddressSheet: View {
    let report: ProblemReport
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var status: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Gutter.page) {
                Text("Report a problem")
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text("No mail account is set up in Mail. Send your report to this address from any email.")
                Text(ProblemReport.address)
                    .font(.headline)
                    .textSelection(.enabled)
                    .accessibilityLabel("Email address: \(ProblemReport.address)")
                    .accessibilityIdentifier("reportProblem.address")
                Button("Copy address") { copy(ProblemReport.address, saying: "Address copied") }
                    .buttonStyle(SealFillButtonStyle())
                    .accessibilityIdentifier("reportProblem.copyAddress")
                Text(report.body)
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("reportProblem.body")
                action("Copy report text", id: "copyBody") { copy(report.body, saying: "Report text copied") }
                // Another mail app can be the default without any account in Apple's Mail.
                action("Open mail app", id: "openMail") {
                    guard let url = report.mailURL else { return }
                    openURL(url) { accepted in
                        if !accepted { status = "No mail app could be opened" }
                    }
                }
                if let status {
                    Text(status)
                        .font(.footnote)
                        .foregroundStyle(Ink.secondary)
                        .accessibilityIdentifier("reportProblem.status")
                }
                action("Done", id: "done") { dismiss() }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
        }
        .foregroundStyle(Ink.primary)
        .background(Ink.background)
        .presentationDetents([.large])
    }

    private func action(_ title: String, id: String, perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Text(title)
                .foregroundStyle(Ink.seal)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier("reportProblem.\(id)")
    }

    private func copy(_ text: String, saying message: String) {
        UIPasteboard.general.string = text
        status = message
        UIAccessibility.post(notification: .announcement, argument: message)
    }
}
