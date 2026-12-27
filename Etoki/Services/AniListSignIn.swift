//
//  AniListSignIn.swift
//  Etoki
//
//  AniList's sign-in for apps that cannot keep a secret: the token comes straight back in the
//  redirect, lasts a year, and cannot be renewed (docs.anilist.co, read 2026-12-24).
//

import Foundation

/// Redacted when printed, so a token cannot reach a log by accident.
struct AniListCredential: Codable, Equatable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    let token: String
    let expiresAt: Date
    let user: MALUserIdentity

    var description: String { "AniListCredential(<redacted>)" }
    var debugDescription: String { description }
}

enum AniListSignIn {
    static let callbackScheme = "etoki-anilist"
    /// AniList must have this exact address on record for the app's client ID.
    static let redirectURI = "etoki-anilist://auth"

    enum Failure: Error, Equatable { case declined, unusableAnswer }

    static func authorizationURL(clientID: String) -> URL? {
        var parts = URLComponents(string: "https://anilist.co/api/v2/oauth/authorize")
        parts?.queryItems = [URLQueryItem(name: "client_id", value: clientID),
                             URLQueryItem(name: "response_type", value: "token")]
        return parts?.url
    }

    /// The token arrives after the `#`, and a refusal after either the `#` or the `?`.
    static func token(from callback: URL, now: Date) throws -> (token: String, expiresAt: Date) {
        guard callback.scheme == callbackScheme,
              let parts = URLComponents(url: callback, resolvingAgainstBaseURL: false) else { throw Failure.unusableAnswer }
        var fragment = URLComponents()
        fragment.percentEncodedQuery = parts.percentEncodedFragment
        let items = (fragment.queryItems ?? []) + (parts.queryItems ?? [])
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        if value("error") != nil { throw Failure.declined }
        guard let token = fragment.queryItems?.first(where: { $0.name == "access_token" })?.value, !token.isEmpty,
              let seconds = value("expires_in").flatMap(TimeInterval.init), seconds > 0 else {
            throw Failure.unusableAnswer
        }
        return (token, now.addingTimeInterval(seconds))
    }
}

/// One Keychain record on this device only. Like MyAnimeList's, it is removed on the first launch
/// after a reinstall, because iOS keeps Keychain items when an app is deleted.
final class AniListCredentialStore: @unchecked Sendable {
    private let data: any MALCredentialDataStore
    private let marker: any MALInstallationMarkerStore

    init(data: any MALCredentialDataStore, marker: any MALInstallationMarkerStore) {
        self.data = data
        self.marker = marker
    }

    /// An unreadable record means signing in again, never a crash or a stuck page.
    func load() -> AniListCredential? {
        guard isThisInstallation(), let stored = try? data.read() else { return nil }
        return try? JSONDecoder().decode(AniListCredential.self, from: stored)
    }

    func save(_ credential: AniListCredential) throws {
        _ = isThisInstallation()
        try data.replace(with: JSONEncoder().encode(credential))
    }

    func delete() throws { try data.delete() }

    private func isThisInstallation() -> Bool {
        if marker.loadMarker() != nil { return true }
        do { try data.delete() } catch { return false }
        marker.saveMarker(UUID().uuidString)
        return true
    }
}
