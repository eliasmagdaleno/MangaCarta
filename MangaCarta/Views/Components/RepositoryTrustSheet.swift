import SwiftUI
import UIKit

struct RepositoryTrustSheet: View {
    let request: RepositoryTrustRequest
    let answer: (Bool) -> Void

    private var title: String {
        switch request.reason {
        case .upgradeFromUnsigned: return "Upgrade repository security"
        case .firstAdd, .changedAddress, .reAdded: return "Trust repository key"
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Gutter.page) {
                Text(title)
                    .font(.system(.title2, design: .serif).bold())
                    .accessibilityAddTraits(.isHeader)
                Text(request.repositoryName).font(.headline)
                Text(request.url.absoluteString)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("repositoryTrust.url")
                Text(request.key.shortFingerprint)
                    .font(.body.monospaced())
                    .accessibilityLabel("Signing key fingerprint: \(request.key.fingerprint)")
                    .accessibilityIdentifier("repositoryTrust.fingerprint")
                Button("Copy full fingerprint") {
                    UIPasteboard.general.string = request.key.fingerprint
                }
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityIdentifier("repositoryTrust.copy")
                if let previousFingerprint {
                    Text("Previously trusted fingerprint: \(previousFingerprint)")
                        .font(.body.monospaced())
                }
                Text("This key authenticates future indexes from this repository. MangaCarta has not reviewed the repository or its Sources.")
                    .foregroundStyle(Ink.secondary)
                Button("Trust this key") { answer(true) }
                    .buttonStyle(SealFillButtonStyle())
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("repositoryTrust.accept")
                Button("Cancel", role: .cancel) { answer(false) }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("repositoryTrust.cancel")
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Gutter.page)
        }
        .foregroundStyle(Ink.primary)
        .background(Ink.background)
        .presentationDetents([.large])
    }

    private var previousFingerprint: String? {
        switch request.reason {
        case .changedAddress(let fingerprint), .reAdded(let fingerprint): return fingerprint
        case .firstAdd, .upgradeFromUnsigned: return nil
        }
    }
}

struct RepositoryRotationNoticeView: View {
    let notice: KeyRotationNotice
    let acknowledge: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Signing key changed").font(.headline)
            Text("Previous: \(notice.oldFingerprint)")
            Text("Current: \(notice.newFingerprint)")
            Text(notice.acceptedAt, format: .dateTime.year().month().day())
            Button("Dismiss signing key notice", action: acknowledge)
                .frame(minWidth: 44, minHeight: 44)
        }
        .font(.footnote)
        .fixedSize(horizontal: false, vertical: true)
    }
}
