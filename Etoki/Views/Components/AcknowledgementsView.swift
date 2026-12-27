import SwiftUI

/// Settings → About → Acknowledgements: notices for the RAR decoder and Public Suffix List.
/// Text is selectable and uses Dynamic Type text styles; each notice is its own heading for VoiceOver.
struct AcknowledgementsView: View {
    private struct Notice: Identifiable {
        let id: String
        let title: String
        let text: Text
    }

    private let notices = [
        Notice(id: "unrarSwift", title: "Unrar.swift (MIT License)", text: Text(LocalAcknowledgements.unrarSwiftMIT)),
        Notice(id: "unrarLicense", title: "UnRAR license", text: Text(LocalAcknowledgements.unrarLicense)),
        Notice(id: "unrarReadme", title: "UnRAR readme", text: Text(LocalAcknowledgements.unrarReadme)),
        Notice(id: "unrarAcknowledgements", title: "UnRAR acknowledgments",
               text: Text(LocalAcknowledgements.unrarAcknowledgements)),
        Notice(id: "publicSuffixList", title: "Public Suffix List", text: Text("""
        [Mozilla Public License 2.0](https://www.mozilla.org/en-US/MPL/2.0/)
        [Public Suffix List source](https://publicsuffix.org/list/public_suffix_list.dat) (snapshot: 2026-09-23_15-28-19_UTC)
        """)),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Gutter.section) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("CBR and RAR files are opened with the UnRAR decoder through \(LocalAcknowledgements.pinnedPackage). "
                         + "The code may not be used to develop a RAR (WinRAR) compatible archiver.")
                        .font(.subheadline)
                        .foregroundStyle(Ink.primary)
                    Text(LocalAcknowledgements.changes)
                        .font(.subheadline)
                        .foregroundStyle(Ink.primary)
                        .accessibilityIdentifier("acknowledgements.unrarChanges")
                    Link("Unrar.swift on GitHub", destination: LocalAcknowledgements.unrarSwiftURL)
                        .font(.subheadline)
                    Link("RARLAB, author of UnRAR", destination: LocalAcknowledgements.rarlabURL)
                        .font(.subheadline)
                }
                .padding(.horizontal, Gutter.page)

                ForEach(notices) { notice in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(notice.title)
                            .font(.headline)
                            .foregroundStyle(Ink.primary)
                            .accessibilityAddTraits(.isHeader)
                        notice.text
                            .font(.system(.footnote, design: .monospaced))
                            .foregroundStyle(Ink.secondary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("acknowledgements.\(notice.id)")
                    }
                    .padding(.horizontal, Gutter.page)
                }
            }
            .padding(.vertical, 20)
        }
        .background(Ink.background)
        .navigationTitle("Acknowledgements")
        .navigationBarTitleDisplayMode(.inline)
    }
}
