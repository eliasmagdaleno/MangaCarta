# Slice 5, turn 3: launch staleness, two weak tests, the AniList seam doc, mutations (review of `4e8164a`)

Same worktree, same simulator (`1C3F5468-70C7-4633-8DAE-80204A5FCE58`, `LM5 iPhone 17 Pro`), same rules: every
xcodebuild uses `-destination 'platform=iOS Simulator,id=1C3F5468-70C7-4633-8DAE-80204A5FCE58'` and no other simulator
id; commit, don't push, no PR; a red suite means report `failed`. Turn 2's snapshot design stays (one lock-guarded
`LocalChapterNumberSnapshot` owned by the composition's `LocalLibraryStore`, built only from `chapters(forMangaID:)`'s
`authoritative` flag). Existing tests must pass **unmodified** except the two named in part 1 below. No
`swiftlint:disable`. No behaviour beyond what this brief asks.

## Part 1 — review findings on `4e8164a`

1. **Launch staleness.** The snapshot starts empty and `AppComposition` (~line 386) fills it from a detached
   `Task { await localLibraryStore.refreshAuthoritativeChapterSnapshot() }`. Nothing tells `HistoryStore`'s observers
   when that lands, so chapter rows and Library badges rendered before it treat every local chapter as unnumbered
   until something else redraws them. Fix it so the snapshot is **correct before any `HistoryStore` read can happen**:
   preferably fill it synchronously when `LocalLibraryStore` is constructed (one read of the records at init), and drop
   the async launch fill if it becomes redundant. If a synchronous fill isn't possible, explain why in the report and
   instead make `HistoryStore` publish (`objectWillChange`) when the snapshot changes. Keep the refresh hooks on import,
   PDF import, delete, `LocalSeriesMigration` and fixture seeding.
   **Test:** a store built over a root that already contains an authoritative item reports that chapter as
   authoritative immediately after construction, with no `await` of a refresh in between. Show it fails on `4e8164a`'s
   behaviour (say in the report how you checked).
2. **`testLocalChapterProgressUsesExistingMapper`** records `"7"` and `"7.1"` in one run; both map to 7 and the outbox
   coalesces them, so the test can't tell "7.1 → 7" from "7.1 dropped". Split it so each label is recorded **alone** in a
   fresh setup and asserts its own queued progress (7 in both cases).
3. **`testUnnumberedLocalOneLeavesReadyAndDeferredOutboxesEmpty`** has no positive control. In the same test, run the
   identical setup with `authoritativeLocalChapter: { _ in true }` and assert it **does** queue (ready row for the Work
   with a MAL id; deferred row for the one without). The negative assertions only count if the positive ones pass.

## Part 2 — the AniList write seam (document only; no code)

Design `docs/superpowers/specs/2026-11-09-local-library-matching-design.md`, §4 last paragraph and owner decision 3.
Add **Amendment 5 (2026-11-30)** at the end of the file. It must say, accurately against the code as it is now (read
`HistoryStore`, `ChapterCompletion`, `MALProgressCoordinator`, `MALChapterProgress` before writing):
- what `ChapterCompletion` carries today and that it is MAL-shaped: `HistoryStore` emits it only when
  `MALChapterProgress.map` succeeds, and only for an authoritative chapter (Amendment 4);
- where a provider-neutral completion event would sit (which type, emitted from which point in `HistoryStore`), and
  that the MAL coordinator would consume it unchanged in behaviour;
- that AniList needs its **own** outbox, authentication and conflict policy, and is not built by this work;
- that Amendment 4's provenance gate applies to that event exactly as it does to MAL: an unnumbered local chapter emits
  nothing for any provider.
Name file and type names, no line numbers. Keep it under ~30 lines. Do not edit §4 itself (amend, never correct).

## Part 3 — presentation coverage, only if missing

Turn 2 added `testMatchedListingsShareNumericReadOrdinals`. Check whether existing tests already cover, after a Combine
of a local Work into one with a remote Listing: (a) an authoritative local "3" read → remote chapter "3" row reads as
read, and a remote "4" read → local authoritative "4" reads as read; (b) an **unnumbered** local "1" read → remote "1"
stays unread, and remote "1" read → the unnumbered local "1" stays unread. Add tests only for whichever of these is not
already asserted; list in the report which test covers each of the four.

## Part 4 — mutations

Write `docs/superpowers/specs/local-matching-slice5-mutations.json` (format: `CLAUDE.md` "Mutation testing";
`"runner": "swift"`; each mutation names the tests that should kill it). At least these, each a single exact
`old` → `new` edit:
1–5. each `HistoryStore` gate removed in turn: the completion emission, `readOrdinals`, `isRead(_:in:)`,
   `entry(for:in:)`, `clearsOrdinal`;
6. the local-source check inverted (`sourceId != LocalSource.sourceID` → `==`);
7. the authoritative predicate inverted;
8. the single-chapter (`count == 1`) condition dropped;
9. the label-equals-`Number` condition dropped;
10. snapshot not refreshed after CBZ import;
11. snapshot not refreshed after delete;
12. the construction-time fill from part 1 removed.
Add any others you think a reviewer would try. Run
`python3 -I scripts/mutate.py docs/superpowers/specs/local-matching-slice5-mutations.json --report docs/superpowers/specs/local-matching-slice5-mutations.md --destination 'platform=iOS Simulator,id=1C3F5468-70C7-4633-8DAE-80204A5FCE58'`
(the `--destination` is required: the default looks up "iPhone 17 Pro" by name, which is the shared seeded device). For any survivor:
add or fix a test that kills it and rerun, or mark it `"equivalent"` with a concrete reason no input can reach it.
Report every survivor honestly; don't edit a mutation's `old`/`new` to make it die.

## Done means

Build, SwiftLint (no new violations, no disables), full `MangaCartaTests` green on your simulator, `mutate.py` report
written with every mutation KILLED or justified-equivalent. Commit as one or more commits (code + tests, amendment,
mutations). Report: files changed, how part 1's fix makes the snapshot ready before first read, the new/split test
names, the part 3 coverage table, the mutation table `mutate.py` printed, and both suite counts by name (XCTest and Swift
Testing).
