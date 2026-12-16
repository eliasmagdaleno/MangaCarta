# EPUB import verification

Scope: slice 2 of [the EPUB and folder plan](../plans/2026-12-09-epub-folders.md).
No folder implementation is included.

## Compatibility deviation

The coordinator approved preserving `LocalImportResult.imported(LocalItemRecord)` and both existing
`importArchive` entry points. `importArchiveOutcome` returns `LocalImportOutcome`, containing the
existing result plus a one-time skipped-page count. The view model consumes that outcome. Neither the
record nor its JSON carries the count. This keeps the required existing import tests unedited.

The slice-3 banner already renders notices in ordinary text, names formats from import progress, and
announces batch results once. Slice 2 supplies EPUB progress and notices through that existing path.
The two UI tests use the existing inline-base64 launch-fixture pattern with generated, content-free
stored EPUBs; their imports run production code.

## Evidence

- Test-first run: seven of eight initial EPUB tests failed on the missing EPUB path and directory
  refusal. The invalid-page test already passed because the old selector found no pages.
- First green focused run: 73 passed, zero failures or skips, including the unedited
  `LocalRARImportTests`, `LocalImportSlice2Tests`, and `LocalLibraryStoreTests` suites.
- Initial full unit run: 2,251 passed, six skipped, one failed. The unrelated
  `MALHubResolutionTests/testDeadlineCutsOffSlowSearchWithoutChallenge()` exceeded its two-second
  wall-clock assertion (3.283 seconds). Simulator launch errors were also logged during this run.
- Expanded focused run: 77 passed, one failed. The new grouping fixture lacked a CBZ volume while
  expecting volume order; giving its CBZ volume 1 corrected that fixture without changing sorting.

Final focused, full unit, UI, and mutation results are pending.

## Delivery notes

The owner must review the App Store wording changes. The proposed ADR-0025 amendment remains proposed.
The plan's physical-device checks remain for the owner's testing round, including Files/share-sheet
behavior with Books as the default EPUB reader and real publisher EPUBs.
