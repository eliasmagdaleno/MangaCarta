import Foundation

enum LocalImportBannerText {
    static func format(_ progress: LocalImportProgress) -> String {
        if let format = progress.format { return format.rawValue.uppercased() }
        return URL(fileURLWithPath: progress.fileName).pathExtension.lowercased() == "pdf" ? "PDF" : "ZIP"
    }

    static func label(_ progress: LocalImportProgress?) -> String {
        guard let progress else { return "Preparing import" }
        return "Importing \(progress.fileName), \(format(progress))"
    }

    static func value(_ progress: LocalImportProgress?, completedFiles: Int, totalFiles: Int) -> String {
        let file = "File \(min(completedFiles + 1, totalFiles)) of \(totalFiles)"
        guard let progress else { return file }
        return "\(file), page \(progress.completed) of \(progress.total)"
    }
}
