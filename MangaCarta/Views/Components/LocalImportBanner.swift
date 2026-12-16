import SwiftUI

struct LocalImportBanner: View {
    @ObservedObject var model: LocalImportViewModel
    let onCancel: () -> Void

    var body: some View {
        if model.isImporting {
            VStack(alignment: .leading, spacing: 8) {
                progress
                Button(action: onCancel) {
                    Text("Cancel")
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Ink.seal)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 12).fill(Ink.surface))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Ink.hairline))
            .padding(.horizontal, Gutter.page)
        } else if !model.messages.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(model.messages) { message in
                    Text(message.text)
                        .font(.footnote)
                        .foregroundStyle(message.kind == .error ? Ink.seal : Ink.primary)
                }
                Button(action: model.dismissMessages) {
                    Text("Dismiss")
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Ink.seal)
                    .accessibilityIdentifier("localImport.dismiss")
            }
            .padding(.horizontal, Gutter.page)
        }
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Importing \(model.completedFiles + 1) of \(model.totalFiles)")
                .font(.subheadline.weight(.semibold))
            if let progress = model.current {
                Text("\(progress.fileName) · \(LocalImportBannerText.format(progress))")
                    .font(.footnote).foregroundStyle(Ink.secondary)
                ProgressView(value: Double(progress.completed), total: Double(max(progress.total, 1)))
                    .tint(Ink.seal)
            } else {
                ProgressView().tint(Ink.seal)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(LocalImportBannerText.label(model.current))
        .accessibilityValue(LocalImportBannerText.value(model.current, completedFiles: model.completedFiles,
                                                      totalFiles: model.totalFiles))
    }
}
