// Reader-facing watched-folder wording.
enum LocalFolderWording {
    static let changed = "This file changed. Your older copy is still in your library."
    static let changedPlural = "This file changed. Your older copies are still in your library."
    static let deleted = "You deleted the imported copy."
    static let empty = "No files need your attention."
    // Pending owner wording review: the plan requires incomplete scans to be disclosed.
    static let incomplete = "The scan was incomplete. Some files may not be listed."
}
