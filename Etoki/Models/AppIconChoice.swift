//
//  AppIconChoice.swift
//  Etoki
//

import Foundation

/// The icons the reader can put on the Home Screen. iOS keeps the choice, so the app never stores it.
enum AppIconChoice: String, CaseIterable, Identifiable {
    case paper, seal

    var id: Self { self }

    /// Anything unrecognised is the standard icon, which is what iOS shows then too.
    init(alternateName: String?) {
        self = Self.allCases.first { $0.alternateName == alternateName } ?? .paper
    }

    /// The icon set's name in the asset catalog. Nil is the app's own icon.
    var alternateName: String? {
        switch self {
        case .paper: return nil
        case .seal: return "AppIconSeal"
        }
    }

    var title: String {
        switch self {
        case .paper: return "Paper"
        case .seal: return "Seal"
        }
    }

    var subtitle: String {
        switch self {
        case .paper: return "Turns dark when your Home Screen icons do"
        case .seal: return "Always red"
        }
    }

    /// A small copy for Settings: an app can't load its own icon sets as images.
    var previewImage: String {
        switch self {
        case .paper: return "IconPaper"
        case .seal: return "IconSeal"
        }
    }
}
