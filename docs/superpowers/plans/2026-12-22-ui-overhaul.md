# UI overhaul plan (2026-12-22)

Status: **approved by the owner on 2026-12-22.** Volume covers are in version 1: the owner wants a
full feature set at launch, to stand out beside Aidoku and Paperback.

The design rules are in [`DESIGN.md`](../../../DESIGN.md). Each row is one PR, built and merged in
order, with the build, SwiftLint and unit tests from "Testing pace until launch" in `CLAUDE.md`.

| # | PR | What changes |
|---|---|---|
| 1 | Shared pieces | Dark button red, serif page titles, plain metadata, section headers without the tick or small label, plain chips. Removes the monospaced font from ordinary text. Touches every screen lightly. |
| 2 | Settings | Short grouped list, a Sources page, a page per Source and per repository, and pages for servers, watched folder, MyAnimeList and privacy. Two columns on iPad. Every existing setting stays. |
| 3 | Home | "Home" title, Continue reading card, tidier new-chapter rows, and the source choice and usage notice moved below the card. |
| 4 | Home carousel | The quiet carousel, with its VoiceOver, Reduce Motion and largest-text versions. |
| 5 | Library, History, Updates, Search | Counts under covers, plain rows and dates, iPad grid. |
| 6 | Title page | New header, buttons and chapter rows, with two columns on iPad. |
| 7 | Rotating cover | Tap the cover on the title page to open it. Works for every title, including imported files. |
| 8 | Reader and leftovers | Reader controls, sheets, notices, empty screens and widgets checked against the rules. |
| 9 | Volume covers | See below. |

After PR 8: one full UI-suite run on the batch. After PR 9: the full run on `main`, then the repo
handoff says the held work can start.

## Volume covers (PR 9)

Sources cannot list a title's covers today: they return one `coverURL` per title. This needs:

1. An ADR-0003 amendment and Host API 1.8 with an optional `covers` operation. A Source without it
   shows no "Choose cover" button.
2. Validation of every returned URL by the existing cover rules, including the opt-in Referer.
3. The reader's choice stored per Work and used by Library, Home, History, Updates and the widgets.
4. A new version of the MangaDex engine, published in the separate engines repository. That needs
   the owner's OK with its path and hash. App builds without 1.8 must keep a working engine, so
   settle the version rule before publishing.

It is last because it is the only item with work outside the app, so it cannot hold up the rest.

## Risks

- PRs 1 and 2 change labels and positions the UI suites look for. Keep accessibility identifiers
  and update the suites in the same PR.
- The carousel must run on iOS 17.5.
- Nothing here may change stored reading progress. PR 9 adds stored data, so it gets mutation tests
  if it touches the library file.
