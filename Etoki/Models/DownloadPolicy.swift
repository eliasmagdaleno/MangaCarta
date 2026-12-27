//
//  DownloadPolicy.swift
//  Etoki
//
//  The one place that says which Sources chapters may be downloaded from (ADR-0034). Change
//  `current` to narrow downloads or turn them off. It stops new downloads only: a chapter that is
//  already saved can always be read and deleted.
//

import Foundation

enum DownloadPolicy: Equatable, Sendable {
    case everySource
    /// Only servers the reader added themselves, such as Komga or Kavita.
    case ownServersOnly
    case off

    static let current: DownloadPolicy = .everySource

    /// Imported comics are already on the device, so they are never offered.
    func allows(sourceID: String) -> Bool {
        guard sourceID != LocalSource.sourceID else { return false }
        switch self {
        case .everySource: return true
        case .ownServersOnly: return sourceID.hasPrefix("server:")
        case .off: return false
        }
    }
}
