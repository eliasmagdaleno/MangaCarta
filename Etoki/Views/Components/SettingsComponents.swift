//
//  SettingsComponents.swift
//  Etoki
//
//  The rows and list every Settings page is built from. The pages are native inset grouped
//  lists in the Ink colors, with no standout element (DESIGN.md, One Standout Rule).
//

import SwiftUI

/// The five groups Settings is divided into. Sections on an iPhone, the left column on an iPad.
enum SettingsGroup: String, CaseIterable, Identifiable {
    case reading, library, sources, updates, about

    /// Itself, not a string: the iPad list matches its selection against the row ids.
    var id: Self { self }

    var title: String {
        switch self {
        case .reading: return "Reading"
        case .library: return "Library"
        case .sources: return "Sources"
        case .updates: return "Updates and accounts"
        case .about: return "About"
        }
    }
}

/// Every page below the Settings root. One typed path serves both layouts, so all links into
/// it must be value links: a view-based link would not be in the path.
enum SettingsDestination: Hashable {
    case reader, appIcon
    case collections, files, watchedFolder, watchedFolderFiles, backup, downloads
    case sources, addRepository, servers, preferredSource
    /// The id the source is registered under, so an installed Source and any other share a page.
    case source(String)
    case repository(UUID)
    case repositoryAddress(UUID)
    case server(UUID)
    case myAnimeList, importMyAnimeList, aniList
    case privacy, analyticsSent, acknowledgements

    var group: SettingsGroup {
        switch self {
        case .reader, .appIcon: return .reading
        case .collections, .files, .watchedFolder, .watchedFolderFiles, .backup, .downloads: return .library
        case .sources, .addRepository, .servers, .preferredSource, .source, .repository,
             .repositoryAddress, .server: return .sources
        case .myAnimeList, .importMyAnimeList, .aniList: return .updates
        case .privacy, .analyticsSent, .acknowledgements: return .about
        }
    }
}

struct SettingsList<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        List {
            Group { content }
                .listRowBackground(Ink.surface)
                .listRowSeparatorTint(Ink.hairline)
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Ink.background)
        .tint(Ink.seal)
    }
}

/// A quiet section heading in the case it was written in.
struct SettingsHeader: View {
    private let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Ink.secondary)
            .textCase(nil)
    }
}

struct SettingsFooter: View {
    private let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Ink.secondary)
    }
}

/// A title, an optional line under it, and an optional value at the trailing edge.
struct SettingsRow: View {
    let title: String
    var subtitle: String?
    var value: String?

    var body: some View {
        LabeledContent {
            if let value {
                Text(value).foregroundStyle(Ink.secondary)
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(Ink.primary)
                if let subtitle {
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(Ink.secondary)
                }
            }
        }
    }
}

struct SettingsLink: View {
    let title: String
    var subtitle: String?
    var value: String?
    let destination: SettingsDestination
    let identifier: String

    var body: some View {
        NavigationLink(value: destination) {
            SettingsRow(title: title, subtitle: subtitle, value: value)
        }
        .accessibilityIdentifier(identifier)
    }
}

/// One choice out of several, marked with a checkmark.
struct SettingsChoiceRow: View {
    let title: String
    var subtitle: String?
    /// An asset shown beside the title. The title already says what it is.
    var image: String?
    let isSelected: Bool
    let identifier: String
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            HStack(spacing: 12) {
                if let image {
                    Image(image)
                        .resizable()
                        .frame(width: 60, height: 60)
                        .clipShape(RoundedRectangle(cornerRadius: 13.5, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 13.5, style: .continuous)
                            .strokeBorder(Ink.hairline, lineWidth: 0.5))
                }
                SettingsRow(title: title, subtitle: subtitle)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .foregroundStyle(Ink.seal)
                }
            }
            .contentShape(Rectangle())
        }
        // One element, one sentence. Left to itself the row reads as two separate texts
        // plus a bare checkmark, and the checkmark is the half that carries the state.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(subtitle.map { "\(title), \($0)" } ?? title)
        .accessibilityIdentifier(identifier)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
    }
}

/// A red text button. Removal uses it too: the app has one red (DESIGN.md, One Seal Rule).
struct SettingsActionRow: View {
    let title: String
    var role: ButtonRole?
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            Text(title)
                .foregroundStyle(Ink.seal)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
    }
}

struct SettingsToggle: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            Text(title).foregroundStyle(Ink.primary)
        }
        .tint(Ink.sealFill)
    }
}

/// The row that makes one source the browse source, shared by Source and server pages.
/// Choosing another source is the only way to turn it off, so it is a checkmark, not a switch.
struct BrowseSourceRow: View {
    let sourceID: String
    let name: String
    @EnvironmentObject private var registry: SourceRegistry

    var body: some View {
        SettingsChoiceRow(title: "Browse with this source",
                          isSelected: registry.activeSourceID == sourceID,
                          identifier: "browseSource.\(name)") {
            registry.activeSourceID = sourceID
        }
    }
}

/// A sheet's one primary action: a full-width vermilion fill, as on the detail page's
/// "Add to Library" (DESIGN.md, Buttons → Primary), so it never reads as equal to Cancel.
struct SealFillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(Color.white)
            .background(RoundedRectangle(cornerRadius: 12).fill(Ink.sealFill))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
