import Foundation

/// The reader's selected language for one installed Source.
enum SourceLanguageSetting {
    private static let keyPrefix = "sourceLanguage."

    static func stored(for qualifiedId: String, defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: keyPrefix + qualifiedId)
    }

    static func set(_ tag: String?, for qualifiedId: String, defaults: UserDefaults = .standard) {
        let key = keyPrefix + qualifiedId
        if let tag {
            defaults.set(tag, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    static func effective(policy: LanguagePolicy, stored: String?) -> String? {
        guard policy.mode != .fixed else { return nil }
        if let stored, policy.tags.contains(stored) { return stored }
        return policy.tags.first
    }

    /// Whether two Sources' chapters are in one language: "es" and "es-419" are, "pt-BR" and "pt-PT" are not,
    /// and an unknown language matches nothing.
    static func matches(_ one: String?, _ other: String?) -> Bool {
        guard let one = one?.lowercased(), let other = other?.lowercased() else { return false }
        return one == other || one.hasPrefix(other + "-") || other.hasPrefix(one + "-")
    }

    static func displayName(for tag: String, locale: Locale = .current) -> String {
        locale.localizedString(forIdentifier: tag) ?? tag
    }

    static func pickerVisible(for policy: LanguagePolicy) -> Bool {
        (policy.mode == .selectable || policy.mode == .mixed) && policy.tags.count > 1
    }
}
