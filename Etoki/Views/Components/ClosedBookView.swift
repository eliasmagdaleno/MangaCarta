//
//  ClosedBookView.swift
//  Etoki
//
//  What the outer screen shows when a phone that folds is closed on an open chapter: the book's
//  cover, and the page it was closed on.
//

import SwiftUI

struct ClosedBookView: View {
    let manga: Manga
    /// Such as "Chapter 12, page 5 of 9".
    let place: String
    let onContinue: () -> Void

    var body: some View {
        Button(action: onContinue) {
            VStack(spacing: 20) {
                cover
                VStack(spacing: 6) {
                    Text(manga.title)
                        .font(.inkDisplay(24))
                        .foregroundStyle(Ink.primary)
                        .lineLimit(2)
                    Text(place)
                        .font(.subheadline)
                        .foregroundStyle(Ink.secondary)
                    Text("Tap to continue")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Ink.seal)
                        .padding(.top, 6)
                }
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
                // The cover gives way to large text, not the other way round.
                .layoutPriority(1)
            }
            .padding(Gutter.page)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Centred on the phone, not on what the clock's column leaves.
        .ignoresSafeArea(edges: .horizontal)
        .background(Ink.background.ignoresSafeArea())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(manga.title), \(place)")
        .accessibilityHint("Continues reading")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, onContinue)
        .accessibilityIdentifier("closedBook")
    }

    private var cover: some View {
        WorkCoverImage(manga: manga) { phase in
            if let image = phase.image {
                image.resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Ink.hairline, lineWidth: 1))
                    .shadow(color: .black.opacity(0.25), radius: 14, y: 8)
            } else {
                RoundedRectangle(cornerRadius: 8).fill(Ink.surfaceAlt)
                    .overlay { Image(systemName: "book.closed").font(.largeTitle).foregroundStyle(Ink.secondary) }
                    .aspectRatio(2 / 3, contentMode: .fit)
            }
        }
        // Narrow enough to sit beside the camera rather than under it.
        .frame(maxWidth: 290, maxHeight: 440)
    }
}
