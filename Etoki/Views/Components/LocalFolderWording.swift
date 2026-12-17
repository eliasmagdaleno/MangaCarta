// Reader-facing watched-folder wording.
enum LocalFolderWording {
    static let changed = "This file changed. Your older copy is still in your library."
    static let changedPlural = "This file changed. Your older copies are still in your library."
    static let deleted = "You deleted the imported copy."
    static let empty = "No files need your attention."
    // Owner-approved on 2026-12-16.
    static let incomplete = "Etoki couldn't check the whole folder. Some files may be missing here."
}
