//
//  SourceBranding.swift
//  Etoki
//
//  Visual identity for sources: the monogram seal, the Home chip bar that switches the browse source,
//  and the small logo+name stamp used on the detail screen.
//

import SwiftUI

// MARK: - Logo

/// The monogram comes from the Source's **name**, never its id. An installed Source's id
/// is repository-qualified (`<repository uuid>:<localId>`), so its first letter is a hex
/// digit of a UUID — LilyManga's chip showed a "D".
struct SourceLogoView: View {
    let name: String
    /// The tile's side at the default text size.
    let size: CGFloat
    /// The tile grows with its letter, so the letter never outgrows it.
    @ScaledMetric(relativeTo: .body) private var textScale: CGFloat = 1

    // Written out because the private property above would make the generated one private.
    init(name: String, size: CGFloat = 16) {
        self.name = name
        self.size = size
    }

    /// The monogram letter for a Source called `name`: its first letter or digit,
    /// uppercased; empty when the name has none, leaving a plain seal tile.
    static func monogram(for name: String) -> String {
        guard let first = name.first(where: { $0.isLetter || $0.isNumber }) else { return "" }
        return String(first).uppercased()
    }

    var monogram: String { Self.monogram(for: name) }

    var body: some View {
        RoundedRectangle(cornerRadius: size * textScale * 0.25)
            .fill(Ink.sealSoft)
            .frame(width: size * textScale, height: size * textScale)
            .overlay(
                Text(monogram)
                    .font(.inkDisplay(size * 0.62))
                    .foregroundStyle(Ink.seal)
            )
            .accessibilityHidden(true)
    }
}

// MARK: - Chip bar (Home source switcher)

/// The Home source switcher: one chip per visible source, logo + name, with the
/// active source seal-tinted. Replaces the old toolbar menu so the sources are
/// always visible and one tap away.
struct SourceChipBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let sources: [any MangaSource]
    let activeID: String
    var accessibilityVerb = "Browse"
    /// Adds a leading "All" chip; `isAllSelected` then stands in for `activeID`.
    var isAllSelected = false
    var onSelectAll: (() -> Void)?
    let onSelect: (String) -> Void

    private static let allID = "all"
    private var selectedID: String { isAllSelected ? Self.allID : activeID }

    var body: some View {
        ScrollViewReader { row in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if let onSelectAll {
                        chip("All", spoken: "all sources", active: isAllSelected, showsLogo: false, select: onSelectAll)
                            .id(Self.allID)
                    }
                    ForEach(sources, id: \.id) { source in
                        chip(source.name, spoken: source.name, active: !isAllSelected && source.id == activeID) { onSelect(source.id) }
                            .id(source.id)
                    }
                }
                .padding(.horizontal, Gutter.page)
            }
            // On iPhone Duo the row would otherwise run on under the clock.
            .clippedAtSides()
            // With the chosen chip past the edge, no Source looks chosen.
            .onAppear { row.scrollTo(selectedID, anchor: .center) }
            .onChange(of: sources.map(\.id)) { row.scrollTo(selectedID, anchor: .center) }
            .onChange(of: selectedID) { _, id in
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { row.scrollTo(id, anchor: .center) }
            }
        }
    }

    private func chip(_ name: String, spoken: String, active: Bool, showsLogo: Bool = true,
                      select: @escaping () -> Void) -> some View {
        Button(action: select) {
            HStack(spacing: 6) {
                if showsLogo {
                    SourceLogoView(name: name, size: 16)
                        .grayscale(active ? 0 : 1)
                        .opacity(active ? 1 : 0.7)
                }
                Text(name)
                    .font(.subheadline.weight(active ? .semibold : .medium))
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .foregroundStyle(active ? Ink.background : Ink.primary)
            .background(
                Capsule()
                    .fill(active ? Ink.primary : Ink.surface)
            )
            .overlay(
                Capsule()
                    .strokeBorder(active ? Color.clear : Ink.hairline, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .frame(minHeight: 44)
        .accessibilityLabel("\(accessibilityVerb) \(spoken)")
        .accessibilityInputLabels([name, "\(accessibilityVerb) \(spoken)"])
        .accessibilityValue(active ? "Selected" : "Not selected")
        .accessibilityAddTraits(active ? [.isSelected] : [])
    }
}

// MARK: - Source stamp (detail screen)

/// Logo + name in plain text, for the detail screen's stamp row.
struct SourceStamp: View {
    /// Nil when the Source is no longer installed.
    let name: String?

    var body: some View {
        HStack(spacing: 5) {
            if let name { SourceLogoView(name: name, size: 13) }
            Text(name.map { "From \($0)" } ?? SourcePickerPresentation.unavailableName)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Ink.secondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name.map { "Source: \($0)" } ?? SourcePickerPresentation.unavailableName)
    }
}

/// The source stamp when the Work has somewhere else to be read from (ADR-0004).
///
/// A native `Menu`, not a bespoke sheet: choosing among a handful of named options is what
/// menus are for, and it inherits selection semantics, dismissal, and VoiceOver for free.
/// The stamp keeps the plain one's shape and gains a chevron, so the affordance is visible
/// rather than discovered by pressing a label that used to be inert.
///
/// A **pinned** source says so in words ("Always from"), never by tint: a pin is a fact a
/// reader must be able to hear. The red marks it as a control, like any link.
struct SourcePickerStamp: View {
    let presentation: SourcePickerPresentation
    let isPinned: Bool
    let select: (ListingKey) -> Void
    let useBestAvailable: () -> Void
    let addSource: () -> Void
    let removeSource: (ListingKey) -> Void

    /// The row being fulfilled from, for the stamp's own label.
    private var current: SourceOptionPresentation? {
        presentation.rows.first { $0.isCurrent }
    }

    var body: some View {
        Menu {
            Section("Read from") {
                ForEach(presentation.rows) { row in
                    Button {
                        select(row.key)
                    } label: {
                        // A checkmark rather than colour alone — the design system's rule,
                        // and the only marker that survives Differentiate Without Color.
                        if row.isCurrent {
                            Label("\(row.name) · \(row.detail)", systemImage: "checkmark")
                        } else {
                            Text("\(row.name) · \(row.detail)")
                        }
                    }
                }
            }
            if isPinned {
                // Only offered once there is a pin to drop, so the menu does not carry a
                // control that would do nothing.
                Button("Use best available", systemImage: "arrow.uturn.backward") {
                    useBestAvailable()
                }
            }
            Divider()
            Button("Add a Source…", systemImage: "plus") {
                addSource()
            }
            .accessibilityIdentifier("addSourceMenuItem")
            if removableRows.count >= 2 {
                Menu("Remove a Source", systemImage: "minus.circle") {
                    ForEach(removableRows) { row in
                        Button("Remove \(row.name)") {
                            removeSource(row.key)
                        }
                        .accessibilityLabel("Remove \(row.name)")
                        .accessibilityIdentifier("removeSourceMenuItem.\(row.key.sourceId)")
                    }
                }
                .accessibilityIdentifier("removeSourceMenu")
            }
        } label: {
            stamp
        }
        .accessibilityIdentifier("sourcePicker")
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint("Choose which source to read this from")
    }

    private var removableRows: [SourceOptionPresentation] {
        presentation.rows.filter { $0.key.sourceId != LocalSource.sourceID }
    }

    private var stamp: some View {
        HStack(spacing: 5) {
            if let name = presentation.currentName { SourceLogoView(name: name, size: 13) }
            Text(presentation.currentName.map { (isPinned ? "Always from " : "From ") + $0 }
                 ?? SourcePickerPresentation.unavailableName)
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Image(systemName: "chevron.down")
                .font(.caption2.weight(.bold))
                .padding(.leading, -1)
        }
        .foregroundStyle(Ink.seal)
        // The stamp stays stamp-sized; the tappable region does not. 44pt is the release
        // accessibility baseline, and a 22pt-tall menu trigger misses it by half.
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private var accessibilityLabel: String {
        guard presentation.currentName != nil, let current else { return SourcePickerPresentation.unavailableName }
        let pinned = isPinned ? ", pinned" : ""
        return "Source: \(current.name), \(current.detail)\(pinned)"
    }
}
