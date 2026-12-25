# Etoki

A native iOS manga reader. Import your own files, connect to your own OPDS servers, or install Sources from repositories you add.

<p align="center">
  <img src="docs/screenshots/home-light.png" width="45%" alt="Home screen, light mode" />
  <img src="docs/screenshots/home-dark.png" width="45%" alt="Home screen, dark mode" />
</p>

## Features

- **Sources you install** — add a repository by URL in Settings to install the Sources it lists. Eligible Source updates from trusted signed repositories install automatically
- **Multi-source** — a title carried by several Sources is one entry with a chosen Source behind it: the app ranks them, and you can set a primary Source or pin one title to one Source
- **Local library** — import CBZ, ZIP, CBR, RAR, image-based EPUB and PDF files. Watch a folder in Files to import new files automatically. If you agree, Etoki looks up covers, authors and similar titles for them, and you can correct any of it
- **OPDS servers** — connect to your own OPDS servers and read from them
- **Adult content, gated** — installing a Source that carries adult titles asks you to confirm your age, and adult-rated titles stay hidden until you turn on **Show adult content**
- **Browse** popular titles, recently updated chapters, and newly added manga, with a personalized **"For You"** recommendation rail built on-device from your reading history
- **Search** — debounced, title search with infinite scroll, in one source or all of them at once
- **Read** chapters in three modes — left-to-right, right-to-left (manga order), and webtoon-style continuous vertical scroll — with pinch-to-zoom and double-tap-to-zoom on paged pages. Two pages side by side in landscape, border cropping, side taps, a page slider and a choice of background
- **Library** — save manga on-device and see unread chapter counts, with search, sorting, pinned titles and an unread filter. "NEW" badges flag newly discovered chapters. Background refresh can notify you when a saved title gets a new chapter
- **History** — a full chronological reading log; reopen any entry at the exact page you left off, with Netflix-style advance to the next chapter
- **MyAnimeList** — public metadata and "More Like This" recommendations are available without signing in. Sign in to sync completed chapters to your list. AniList works the same way in a build with an AniList client ID
- **Backup** — save the library, history and settings to one file, and restore it on another device
- **Privacy** — a private reading mode that records nothing, and a lock with Face ID, Touch ID or passcode
- **Home Screen widgets** — continue reading or see new chapters
- **Light / dark mode**, with a system, light, or dark override in Settings
- **"Ink & Seal"** design language — a print-inspired visual identity: warm paper / near-black ink surfaces, a single vermilion seal accent, serif display type, and monospaced metadata stamps

## Requirements

- Xcode 16 or later for development. CI builds with Xcode 16.4.
- Xcode 26 or later with the iOS 26 SDK or later for [App Store Connect uploads](https://developer.apple.com/support/upcoming-requirements/requirement-20260428a/).
- iOS 17.5 or later to run the app.

## Getting started

Open `Etoki.xcodeproj` in Xcode and run the `Etoki` scheme (⌘R).

Or build from the command line:

```sh
xcodebuild -scheme Etoki -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' build
```

Run the test suite:

```sh
xcodebuild -scheme Etoki -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' test
```

See [implementation and build notes](CLAUDE.md), [decision records](docs/adr/), and the [live handoff](docs/superpowers/handoff/).

## Acknowledgments

The screenshots above show manga metadata and cover art from the [MangaDex API](https://api.mangadex.org/docs/).
