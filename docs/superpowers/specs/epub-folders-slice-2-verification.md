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

Process deviation: the initial eight import tests preceded production changes and were run red.
Supplemental history, notice, format, and other edge cases were added during implementation rather
than each being observed red first. The mutation run separately checks the plan's specified guards.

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

- Final full unit run: **2,254 passed, six skipped, one failed** (2,261 total). The sole failure is
  again `MALHubResolutionTests/testDeadlineCutsOffSlowSearchWithoutChallenge()`, whose two-second
  wall-clock assertion took 4.957 seconds. Its cancellation assertion did not fail. No MAL production
  or test code was changed for this slice.
- `LocalImportUITests`: **seven passed**, zero failures or skips, including
  `testEPUBImportsAndOpens` and `testProtectedEPUBIsRefusedInPlainWords`.
- All 12 plan mutation definitions pass `scripts/mutate.py --check`.
- `swiftlint lint --quiet | grep error:` produced no output; `git diff --check` and
  `plutil -lint MangaCarta/Info.plist` passed. App Store promotional text is 165 of 170 characters.

- Final focused run: **95 passed**, zero failures or skips. It includes all new EPUB tests, both
  reading-mode tests, format/document tests, the three required unedited import suites, and the
  complete `MALHubResolutionTests` suite. The deadline test passed in 0.429 seconds in this run.

- Mutation baseline: **22 passed**, zero failures or skips. **12 killed, zero survived, zero
  equivalent, zero errors**; see [the mutation table](epub-folders-slice-2-mutations.md) and
  [manifest](epub-folders-slice-2-mutations.json). The retained `.xcresult` summaries were checked:
  every kill is a named test failure, with no zero-test runs or build failures counted as kills.
- Production/test code was committed at `653e69c`. All four mutation target files were confirmed
  restored with `git diff --exit-code` after the run.
- A final unmodified build and `DocumentTypeTests` run passed **three tests**, including the
  `Alternate` EPUB rank, so the last mutation's app bundle is no longer the tested build.
- The worktree's `.derivedData` was deleted after recording the native results.

Mutation command:

```sh
python3 -I scripts/mutate.py docs/superpowers/specs/epub-folders-slice-2-mutations.json \
  --report docs/superpowers/specs/epub-folders-slice-2-mutations.md \
  --derived-data .derivedData \
  --destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' --keep-logs
```

## Delivery notes

Review follow-up: the one-page notice now reads "imported without 1 page that has no picture."
The plural wording remains "imported without 2 pages that have no picture." The real-import notice
test is parameterized over one and two skipped pages, checking the notice, one announcement, and no
repeat on duplicate import. Before the production fix, the singular case failed and the plural case
passed; afterwards `EPUBImportTests` passed all **17 tests**, including both parameterized cases,
with zero failures or skips. SwiftLint reported no errors. This focused follow-up does not replace
the initial slice's full-suite and mutation evidence above.

The owner must review the App Store wording changes. The proposed ADR-0025 amendment remains proposed.
The plan's physical-device checks remain for the owner's testing round, including Files/share-sheet
behavior with Books as the default EPUB reader and real publisher EPUBs.
