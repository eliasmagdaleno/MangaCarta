import SwiftUI

/// Settings → About → Acknowledgements: the full pinned notices for the RAR decoder, in reading
/// order (wrapper licence, UnRAR licence, UnRAR readme, UnRAR acknowledgements). Text is
/// selectable and uses Dynamic Type text styles; each notice is its own heading for VoiceOver.
struct AcknowledgementsView: View {
    private struct Notice: Identifiable {
        let id: String
        let title: String
        let text: String
    }

    private let notices = [
        Notice(id: "unrarSwift", title: "Unrar.swift (MIT License)", text: LocalAcknowledgements.unrarSwiftMIT),
        Notice(id: "unrarLicense", title: "UnRAR license", text: LocalAcknowledgements.unrarLicense),
        Notice(id: "unrarReadme", title: "UnRAR readme", text: LocalAcknowledgements.unrarReadme),
        Notice(id: "unrarAcknowledgements", title: "UnRAR acknowledgments", text: LocalAcknowledgements.unrarAcknowledgements),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Gutter.section) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("CBR and RAR files are opened with the UnRAR decoder through \(LocalAcknowledgements.pinnedPackage). "
                         + "The code may not be used to develop a RAR (WinRAR) compatible archiver.")
                        .font(.subheadline)
                        .foregroundStyle(Ink.primary)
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
                        Text(notice.text)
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
