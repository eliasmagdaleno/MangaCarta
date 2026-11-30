# Task: MangaCarta local matching — slice 5, turn 1 (local chapter-number provenance)

Repository: MangaCarta (SwiftUI iOS app). Your fresh Orca worktree is based on `main` (slices 1–4 merged; slice 4 is
#443). Read `CLAUDE.md` first (build destination, synchronized groups, `xcp` for new test files, mutation testing).

## Setup (do first)
1. `cp /Users/eliasmagdaleno/Manga-Reader/Secrets.xcconfig ./Secrets.xcconfig`, then confirm
   `git check-ignore -v Secrets.xcconfig` reports it ignored. Never commit it.
2. **Use only your own simulator, `LM5 iPhone 17 Pro`, id `1C3F5468-70C7-4633-8DAE-80204A5FCE58`** (iOS 26.5), for every
   xcodebuild: `-destination 'platform=iOS Simulator,id=1C3F5468-70C7-4633-8DAE-80204A5FCE58'`. Never any other simulator
   id, and never the seeded one (`ADDAB2F8-…`): other sessions share it.
3. Commit on your branch; **do not push**, do not open a PR.

## The problem (found in review, owner decided 2026-11-30)

`LocalLibraryStore.chapters(forMangaID:)` labels local chapters with numbers that are often not chapter numbers: a
non-series item gets its folder index `"1"…"N"` (even when ComicInfo `Number` is 7); a series item (`seriesBase`) falls
back from ComicInfo `Number` to **`Volume`**, then to the **first digit run in the filename** (`"One Piece 2023 v01.cbz"`
→ `"2023"`), then to **position**; a multi-chapter record in a series gets `"<base>.<index>"`, and collisions get a
`".<n>"` suffix. These were display labels when local Works could not match anything. Now that a local Work can be
matched (slices 1–4), they are load-bearing: `HistoryStore.record` maps the label through `MALChapterProgress.map` and
emits a `ChapterCompletion` (MAL progress + analytics), and Work-wide read state (ADR-0027) unions `ChapterOrdinal`s
across a Work's Listings. A matched standalone `Berserk Vol 12.cbz` therefore sends MAL progress **1**, and after a
Combine a local "1" marks a remote chapter 1 read. Design §4 forbids this.

**Owner decision (option A):** only a numeric ComicInfo `Number` on a single-chapter record whose displayed label is
exactly that Number is an authoritative chapter number. Every other local label stays on screen unchanged but counts as
**unnumbered**: it emits no `ChapterCompletion` (so no MAL progress, deferred or ready, and no analytics completion), and
its read state matches by exact chapter id only — it neither contributes its ordinal to the Work-wide set nor is marked
read by another Listing's ordinal.

## What to build (this turn only)

1. **Append design Amendment 4** to `docs/superpowers/specs/2026-11-09-local-library-matching-design.md`, after
   Amendment 3, with this text (you may tighten wording; keep every rule):

   > ## Amendment 4 (2026-11-30)
   >
   > Local chapter labels are not all chapter numbers. `LocalLibraryStore` labels a chapter from a folder index, ComicInfo
   > `Volume`, the first digit run in the filename, or series position when no ComicInfo `Number` exists, and appends
   > `.<index>` or `.<n>` suffixes inside a series. The "Errors and edge cases" line that applies exact numeric
   > `ChapterOrdinal` behavior to such labels contradicts §4, which never sends a count derived from file count, volume
   > number, or a fractional suffix. The owner decided on 2026-11-30: a local chapter's number is **authoritative** only
   > when its record has one chapter, its ComicInfo `Number` is numeric, and the displayed label equals that `Number`.
   > Any other local label is displayed unchanged but treated as unnumbered: completing it emits no chapter-completion
   > event (no MAL progress, no deferred row, no analytics completion), and its read state matches by exact chapter id
   > only, in both directions. No stored data changes: labels, chapter ids and Listing-keyed history stay as they are,
   > and remote Sources are unaffected. This favours precision over recall (ADR-0008): a CBZ without ComicInfo `Number`
   > never syncs progress or shares read state.

2. **Implement the rule** at the narrowest seams. Constraints:
   - Do **not** change any displayed label, chapter id, `LocalChapter.number`, `ReadingEntry`/`ReadMark` storage, or the
     `MangaSource` protocol. No migration.
   - Remote (non-`local`) Listings behave exactly as today.
   - `LocalLibraryStore` is the owner of the provenance fact (it alone knows how a label was built). Expose it from there
     (for example, alongside the label in `chapters(forMangaID:)`, plus a lookup by chapter id `"<itemId>/<n>"` that
     `HistoryStore` can use for stored entries), and inject it into `HistoryStore` as a dependency from `AppComposition`
     (default: everything authoritative, so existing tests are unchanged). `HistoryStore` must not import or reach for a
     `LocalLibraryStore` singleton.
   - Gate in `HistoryStore`: (a) the `chapterCompleted` emission in `record`; (b) ordinal contribution in
     `readOrdinals(forListings:)` (and therefore `unreadCount(for:)`); (c) the ordinal fallbacks in `isRead(_:in:)`,
     `entry(for:in:)` and the `clearsOrdinal` path of `markUnread` — an unnumbered local chapter is matched by exact id
     only, and is never matched by another Listing's ordinal.

3. **Tests** (unit; XCTest or Swift Testing, matching the neighbouring files):
   - `LocalLibraryStore`: provenance for each label path — ComicInfo Number on a single-chapter series record
     (authoritative); Volume fallback, filename digits, position, `base.index`, collision suffix, and a non-series item
     whose index differs from its ComicInfo Number (all unnumbered); a non-series single-chapter item **without**
     ComicInfo (unnumbered).
   - `MALProgressCoordinatorTests` (or `HistoryStore` tests through a real `HistoryStore` + sink): the design's named
     test **`localChapterProgressUsesExistingMapper`** — an authoritative local `7` queues 7, `7.1` queues 7, `?` queues
     nothing — plus **an unnumbered local label `"1"` emits no completion** and leaves the outbox empty (ready and
     deferred).
   - `HistoryStore` tests: the named test **`matchedListingsShareNumericReadOrdinals`** — a Work with a local and a remote
     Listing (Combine path or `WorkStore` linking): an authoritative local `7` read marks remote `7` read and vice versa;
     an unparseable label matches exact id only; no storage migration. Plus: an **unnumbered** local `"1"` read does not
     mark remote `1` read, a remote `1` read does not mark the unnumbered local `"1"` read, it still reads as read by its
     own id, and `unreadCount` agrees.
   - New test files in `MangaCartaTests/` need `xcp add-file` (see `CLAUDE.md`).

## Done means
- Build, SwiftLint, and the full unit suite (`MangaCartaTests`) green on your simulator. UI suites are not required this
  turn.
- One commit (or a few), not pushed. Report: files changed, the seam you chose and why, test names, and the suite counts.
- **A red suite means report `failed`**, with the failing test names and output; don't paper over it.
- Do not start mutations, the AniList seam doc, or anything else; those are the next turns.
